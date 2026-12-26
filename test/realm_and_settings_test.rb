###
# Milestone 1 test cases — Section B: DMUD::Realm, Hierarchy,
# Cross-Realm Rejection, & Schema-Bounded Tier Settings.
#
# Covers TC-1697-009..034 from tests/TEST-CASES-ISSUE-32.md (issue #32,
# AC-2, Q2, Q6, DESIGN.md §1).
###

require_relative 'test_helper'

class RealmAndSettingsTest < DMUDTestCase
	# Build the fixture gravity schema entry used by the BVA/tier tests.
	#
	# WHY non-identity Rationals: a default of 1.0r (or any value where
	# fallback and default coincide) would let default-fallthrough bugs
	# pass silently (Conventions section, TC-1697-014).
	GRAVITY_SCHEMA = {
		gravity: { type: Numeric, default: 1.25r, range: 0.25r..3.75r, area_override: true }
	}.freeze

	# TC-1697-009: Realm default attribute values.
	# Derivation: Step 2 Design §2 constructor defaults, verbatim.
	def test_009_realm_default_attributes
		realm = DMUD::Realm.new
		# Derivation: DMUDObject sets @id to SecureRandom.uuid.
		assert_match(/\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/, realm.id)
		assert_equal 'New Realm', realm.metadata[:name]
		assert_equal '', realm.metadata[:description]
		assert_equal({}, realm.rules)
		assert_equal({}, realm.setting_schema)
		# Derivation: Step 2 Design §2 default blocked-gate flavor literal.
		assert_equal 'A mysterious barrier prevents you from passing.', realm.blocked_gate_message
		assert_equal [], realm.regions
		assert_nil realm.default_start_area
	end

	# TC-1697-010: rules and setting_schema are deep-frozen on construction.
	# Derivation: Q6 & Step 2 Design §2 — every nested Hash/Array and each
	# :in collection must raise FrozenError on mutation.
	def test_010_rules_and_schema_deep_frozen
		realm = DMUD::Realm.new(
			name: 'Deep',
			rules: { combat: { dice: [1, 6] } },
			setting_schema: {
				lighting: { type: Symbol, default: :dim, in: [:dark, :dim, :bright], area_override: true }
			}
		)
		assert_raises(FrozenError) { realm.rules[:new_rule] = true }
		assert_raises(FrozenError) { realm.rules[:combat][:dice] << 20 }
		assert_raises(FrozenError) { realm.setting_schema[:extra] = {} }
		assert_raises(FrozenError) { realm.setting_schema[:lighting][:default] = :bright }
		assert_raises(FrozenError) { realm.setting_schema[:lighting][:in] << :blinding }
		assert realm.rules.frozen?
		assert realm.rules[:combat].frozen?
		assert realm.rules[:combat][:dice].frozen?
		assert realm.setting_schema.frozen?
		assert realm.setting_schema[:lighting].frozen?
		assert realm.setting_schema[:lighting][:in].frozen?
	end

	# TC-1697-011: mutating the caller's input hashes after Realm.new
	# cannot alter frozen Realm state (adversarial aliasing).
	# Derivation: AC-2 immutability invariant — the implementation freezes
	# the caller's hashes IN PLACE (the strongest branch of the spec's
	# either/or), so caller mutations raise FrozenError and Realm state
	# stays untouched either way.
	def test_011_caller_aliasing_cannot_mutate_realm
		rules_input = { mode: { strict: true } }
		schema_input = { lighting: { type: Symbol, default: :dim, in: [:dark, :dim], area_override: false } }
		DMUD::Realm.new(name: 'Iso', rules: rules_input, setting_schema: schema_input)
		assert_raises(FrozenError) { rules_input[:mode][:strict] = false }
		assert_raises(FrozenError) { schema_input[:lighting][:in] << :neon }
		assert_equal true, rules_input[:mode][:strict]
		assert_equal [:dark, :dim], schema_input[:lighting][:in]
	end

	# TC-1697-012: invalid setting_schema definitions are rejected at
	# Realm.new.  Derivation: Step 2 Design §2 ("Invalid schema definitions
	# at Realm.new raise ArgumentError") — all eleven malformed forms.
	def test_012_invalid_schema_definitions_rejected
		cases = {
			'string key'                => { 'gravity' => { type: Numeric, default: 1.0r } },
			'non-Hash entry'            => { gravity: 1.0r },
			'missing :type'             => { gravity: { default: 1.0r } },
			'missing :default'          => { gravity: { type: Numeric } },
			'invalid :type'             => { gravity: { type: :bogus, default: 1 } },
			'default fails :type'       => { gravity: { type: Integer, default: 'high' } },
			'default fails :boolean'    => { flag: { type: :boolean, default: 1 } },
			'default outside :range'    => { gravity: { type: Numeric, default: 5.0r, range: 0.25r..3.75r } },
			'default outside :in'       => { lighting: { type: Symbol, default: :neon, in: [:dark, :dim] } },
			':range not a Range'        => { gravity: { type: Numeric, default: 1, range: [0, 2] } },
			':in not an Enumerable'     => { lighting: { type: Symbol, default: :dim, in: :dim } },
			':area_override not boolean' => { gravity: { type: Numeric, default: 1, area_override: 'yes' } }
		}
		cases.each do |label, schema|
			assert_raises(ArgumentError, label) { DMUD::Realm.new(name: 'Bad', setting_schema: schema) }
		end
	end

	# TC-1697-012 (companion): explicit nil bounds are accepted and a
	# non-Enumerable :in is rejected.  Derivation: Step 2 Design §2 —
	# `range: nil` / `in: nil` mean "no bound" and must construct cleanly;
	# :in must be an Enumerable set, so a String like 'abc' (which answers
	# include? with substring semantics without being Enumerable) is an
	# invalid definition, per TC-1697-012 #10's non-Enumerable rule.
	def test_012b_explicit_nil_bounds_and_string_in_rejected
		realm = DMUD::Realm.new(name: 'NilBounds', setting_schema: {
			gravity: { type: Numeric, default: 1.25r, range: nil, in: nil, area_override: true }
		})
		region = DMUD::Region.new(name: 'R', realm: realm)
		area = DMUD::Area.new(name: 'A', region: region)
		# With nil bounds, any type-conforming value passes (no range/in
		# checks to fail) — the schema literal declares them absent.
		assert area.set_setting(:gravity, 9.9r)
		assert_equal 9.9r, area.effective_setting(:gravity)

		assert_raises(ArgumentError) do
			# WHY default: 'a' (a substring of 'abc') and not an outsider like
			# 'x': String answers include? with substring semantics, so if the
			# guard were weakened back to respond_to?(:include?) the membership
			# check `'abc'.include?('a')` would pass and the definition would be
			# ACCEPTED.  A substring default isolates the is_a?(Enumerable)
			# guard as the only rejection path, so this kill-check dies if the
			# guard is ever regressed (TC-1697-012 #10 rule).
			DMUD::Realm.new(name: 'Bad', setting_schema: {
				lighting: { type: String, default: 'a', in: 'abc' }
			})
		end
	end

	# TC-1697-013: all five schema types accept valid values and reject type
	# mismatches.  Derivation: Step 2 Design §2 — :boolean accepts only
	# true/false; Class/Module types use is_a?.
	def test_013_all_schema_types_valid_and_invalid
		realm = DMUD::Realm.new(name: 'Types', setting_schema: {
			gravity:  { type: Numeric, default: 1.25r, area_override: true },
			count:    { type: Integer, default: 1, area_override: true },
			lighting: { type: Symbol, default: :dim, area_override: true },
			biome:    { type: String, default: 'temperate', area_override: true },
			pvp:      { type: :boolean, default: false, area_override: true }
		})
		region = DMUD::Region.new(name: 'R', realm: realm)
		area = DMUD::Area.new(name: 'A', region: region)
		# Valid sets: Numeric takes Rational/Integer/Float; Integer 42;
		# Symbol :bright; String 'alpine'; :boolean true AND false.
		[
			[:gravity, 1.5r], [:gravity, 2], [:gravity, 1.5],
			[:count, 42],
			[:lighting, :bright],
			[:biome, 'alpine'],
			[:pvp, true], [:pvp, false]
		].each do |key, value|
			assert area.set_setting(key, value), "#{key} = #{value.inspect} should be accepted"
		end
		# Invalid sets: Numeric rejects String; Integer rejects Rational and
		# Float; Symbol rejects String; String rejects Symbol; :boolean
		# rejects nil/0/1/'true'/'false'.
		[
			[:gravity, '1.5'],
			[:count, 1.5r], [:count, 1.5],
			[:lighting, 'bright'],
			[:biome, :alpine],
			[:pvp, nil], [:pvp, 0], [:pvp, 1], [:pvp, 'true'], [:pvp, 'false']
		].each do |key, value|
			assert_raises(ArgumentError, "#{key} = #{value.inspect} should be rejected") do
				area.set_setting(key, value)
			end
		end
	end

	# TC-1697-014: non-identity Rational range: BVA at exact bounds.
	# Derivation: Step 2 Design §2 (`range.cover?(val)`) + BVA — exact min
	# and max are INCLUSIVE and return the exact Rational; min-epsilon and
	# max+epsilon reject.
	def test_014_rational_range_bva
		realm = DMUD::Realm.new(name: 'BVA', setting_schema: GRAVITY_SCHEMA)
		region = DMUD::Region.new(name: 'R', realm: realm)
		area = DMUD::Area.new(name: 'A', region: region, settings: { gravity: 0.75r })
		assert area.set_setting(:gravity, 0.25r)
		assert_equal 0.25r, area.effective_setting(:gravity)
		assert area.set_setting(:gravity, 3.75r)
		assert_equal 3.75r, area.effective_setting(:gravity)
		assert_raises(ArgumentError) { area.set_setting(:gravity, 0.24r) }
		assert_raises(ArgumentError) { area.set_setting(:gravity, 3.76r) }
		# A rejected set leaves the prior value untouched (atomicity).
		assert_equal 3.75r, area.effective_setting(:gravity)
	end

	# TC-1697-015: exclusive Range (0.25r...3.75r) enforces cover?'s upper
	# bound.  Derivation: Step 2 Design §2 — `range.cover?(val)` honors
	# exclusive ends, so 3.75r itself is out of bounds.
	def test_015_exclusive_range_cover
		realm = DMUD::Realm.new(name: 'Exclusive', setting_schema: {
			gravity: { type: Numeric, default: 1.25r, range: 0.25r...3.75r, area_override: true }
		})
		region = DMUD::Region.new(name: 'R', realm: realm)
		assert region.set_setting(:gravity, 3.74r)
		assert_raises(ArgumentError) { region.set_setting(:gravity, 3.75r) }
		assert_equal 3.74r, region.effective_setting(:gravity)
	end

	# TC-1697-016: in: enum accepts declared members and rejects outsiders.
	# Derivation: Q6 & Step 2 Design §2 (fixture lighting enum).
	def test_016_in_enum_membership
		world = fixture_world
		assert world[:foyer].set_setting(:lighting, :dark)
		assert world[:foyer].set_setting(:lighting, :bright)
		assert_raises(ArgumentError) { world[:foyer].set_setting(:lighting, :blinding) }
		assert_raises(ArgumentError) { world[:foyer].set_setting(:lighting, 'dark') }
		assert_equal :bright, world[:foyer].effective_setting(:lighting)
	end

	# TC-1697-017: area_override: false (and omitted) blocks Area overrides
	# while allowing Region overrides.  Derivation: Step 2 Design §2 —
	# Option A tier rules; a schema entry omitting :area_override defaults
	# to false.
	def test_017_area_override_gate
		world = fixture_world
		# Region override of a non-area-overridable setting succeeds.
		assert world[:house].set_setting(:ambient_temp, 55)
		# Area constructor settings are rejected...
		assert_raises(ArgumentError) do
			DMUD::Area.new(name: 'Freezer', region: world[:house], settings: { ambient_temp: 10 })
		end
		# ...and so are runtime Area overrides.
		assert_raises(ArgumentError) { world[:foyer].set_setting(:ambient_temp, 10) }
		# A schema entry that omits :area_override entirely defaults to
		# false and also blocks Area overrides.
		realm = DMUD::Realm.new(name: 'Omit', setting_schema: {
			noise_level: { type: Integer, default: 3 }
		})
		region = DMUD::Region.new(name: 'Quiet', realm: realm)
		area = DMUD::Area.new(name: 'Study', region: region)
		assert_raises(ArgumentError) { area.set_setting(:noise_level, 5) }
	end

	# TC-1697-018: 3-tier effective_setting resolution with non-identity
	# Rationals.  Derivation: AC-2 & Q6 — Area -> Region -> Realm default.
	def test_018_three_tier_resolution
		realm = DMUD::Realm.new(name: 'Tiers', setting_schema: GRAVITY_SCHEMA)
		region_default = DMUD::Region.new(name: 'Default', realm: realm)
		area_r1 = DMUD::Area.new(name: 'R1', region: region_default)
		region_heavy = DMUD::Region.new(name: 'Heavy', realm: realm, settings: { gravity: 2.5r })
		area_r2_inherit = DMUD::Area.new(name: 'Inherit', region: region_heavy)
		area_r2_light = DMUD::Area.new(name: 'Light', region: region_heavy, settings: { gravity: 0.75r })
		# Derivation: exact Rational equality per the non-identity fixture.
		assert_equal 1.25r, region_default.effective_setting(:gravity)
		assert_equal 1.25r, area_r1.effective_setting(:gravity)
		assert_equal 2.5r, region_heavy.effective_setting(:gravity)
		assert_equal 2.5r, area_r2_inherit.effective_setting(:gravity)
		assert_equal 0.75r, area_r2_light.effective_setting(:gravity)
	end

	# TC-1697-019: falsy :boolean false override is NOT shadowed by a
	# truthy parent/default.  Derivation: AC-2 + Hash#key? semantics — a
	# stored false must resolve as present, not fall through.
	def test_019_falsy_boolean_override
		realm = DMUD::Realm.new(name: 'PvP', setting_schema: {
			pvp_enabled: { type: :boolean, default: true, area_override: true }
		})
		region_safe = DMUD::Region.new(name: 'Safe', realm: realm, settings: { pvp_enabled: false })
		area_inherit = DMUD::Area.new(name: 'Inherit', region: region_safe)
		area_arena = DMUD::Area.new(name: 'Arena', region: region_safe, settings: { pvp_enabled: true })
		region_pvp = DMUD::Region.new(name: 'Wild', realm: realm)
		area_sanctuary = DMUD::Area.new(name: 'Sanctuary', region: region_pvp, settings: { pvp_enabled: false })
		assert_equal false, region_safe.effective_setting(:pvp_enabled)
		assert_equal false, area_inherit.effective_setting(:pvp_enabled)
		assert_equal true, area_arena.effective_setting(:pvp_enabled)
		assert_equal true, region_pvp.effective_setting(:pvp_enabled)
		assert_equal false, area_sanctuary.effective_setting(:pvp_enabled)
	end

	# TC-1697-020: runtime Region#set_setting propagates to inheriting
	# child Areas without clobbering overridden Areas.  Derivation: Q6 —
	# the Area tier consults the Region at read time.
	def test_020_region_set_setting_propagation
		realm = DMUD::Realm.new(name: 'Prop', setting_schema: GRAVITY_SCHEMA)
		region_heavy = DMUD::Region.new(name: 'Heavy', realm: realm, settings: { gravity: 2.5r })
		area_inherit = DMUD::Area.new(name: 'Inherit', region: region_heavy)
		area_override = DMUD::Area.new(name: 'Own', region: region_heavy, settings: { gravity: 0.75r })
		assert region_heavy.set_setting(:gravity, 3.0r)
		assert_equal 3.0r, region_heavy.effective_setting(:gravity)
		assert_equal 3.0r, area_inherit.effective_setting(:gravity)
		assert_equal 0.75r, area_override.effective_setting(:gravity)
	end

	# TC-1697-021: runtime Area#set_setting updates only that Area.
	# Derivation: Q6 — tier overrides are per-Area, siblings and the parent
	# Region are untouched.
	def test_021_area_set_setting_isolation
		realm = DMUD::Realm.new(name: 'Iso', setting_schema: GRAVITY_SCHEMA)
		region_heavy = DMUD::Region.new(name: 'Heavy', realm: realm, settings: { gravity: 2.5r })
		area_a = DMUD::Area.new(name: 'A', region: region_heavy)
		area_b = DMUD::Area.new(name: 'B', region: region_heavy)
		assert area_a.set_setting(:gravity, 0.5r)
		assert_equal 0.5r, area_a.effective_setting(:gravity)
		assert_equal 2.5r, area_b.effective_setting(:gravity)
		assert_equal 2.5r, region_heavy.effective_setting(:gravity)
	end

	# TC-1697-022: failed set_setting leaves prior setting state completely
	# unmutated.  Derivation: AC-2 & Q6 — validation must be atomic.
	def test_022_failed_set_setting_atomic
		world = fixture_world
		area = world[:foyer]
		region = world[:house]
		assert_raises(ArgumentError) { area.set_setting(:gravity, 9.0r) }
		assert_raises(ArgumentError) { area.set_setting(:ambient_temp, 50) }
		assert_raises(ArgumentError) { area.set_setting(:nonexistent, 1) }
		assert_raises(ArgumentError) { region.set_setting(:ambient_temp, 'cold') }
		# Derivation: fixture baseline values (foyer 0.75r, region 72).
		assert_equal 0.75r, area.effective_setting(:gravity)
		assert_equal 72, region.effective_setting(:ambient_temp)
	end

	# TC-1697-023: effective_setting raises ArgumentError on unknown keys.
	# Derivation: Step 2 Design §2 for both tiers.
	def test_023_effective_setting_unknown_key
		world = fixture_world
		assert_raises(ArgumentError) { world[:house].effective_setting(:mana_density) }
		assert_raises(ArgumentError) { world[:foyer].effective_setting(:mana_density) }
	end

	# TC-1697-024: settings readers cannot bypass validation via direct
	# hash mutation.  Derivation: Step 2 Design §2 — "frozen copy/reader".
	def test_024_settings_reader_frozen
		world = fixture_world
		assert_raises(FrozenError) { world[:house].settings[:gravity] = 999r }
		assert_raises(FrozenError) { world[:foyer].settings[:ambient_temp] = -999 }
		# The effective values are unchanged by the blocked mutations.
		assert_equal 2.5r, world[:house].effective_setting(:gravity)
		assert_equal 0.75r, world[:foyer].effective_setting(:gravity)
	end

	# TC-1697-025: Region.new requires a non-nil DMUD::Realm.
	# Derivation: Q2 & Step 2 Design §2.
	def test_025_region_requires_realm
		assert_raises(ArgumentError) { DMUD::Region.new(name: 'Orphan') }
		assert_raises(ArgumentError) { DMUD::Region.new(name: 'Orphan', realm: nil) }
		assert_raises(ArgumentError) { DMUD::Region.new(name: 'Orphan', realm: 'not a realm') }
	end

	# TC-1697-026: Area.new requires a non-nil DMUD::Region (not a Realm!).
	# Derivation: Q2 & Step 2 Design §2 — a Realm is not a Region.
	def test_026_area_requires_region
		realm = DMUD::Realm.new(name: 'R')
		assert_raises(ArgumentError) { DMUD::Area.new(name: 'Orphan') }
		assert_raises(ArgumentError) { DMUD::Area.new(name: 'Orphan', region: nil) }
		assert_raises(ArgumentError) { DMUD::Area.new(name: 'Orphan', region: realm) }
		assert_raises(ArgumentError) { DMUD::Area.new(name: 'Orphan', region: 'House') }
	end

	# TC-1697-027: valid Realm -> Region -> Area construction auto-registers
	# and exposes region/realm readers.  Derivation: Q2 & Step 2 Design §2.
	def test_027_hierarchy_auto_registration
		realm = DMUD::Realm.new(name: 'R')
		region = DMUD::Region.new(name: 'Reg', realm: realm)
		area = DMUD::Area.new(name: 'Room', region: region)
		assert_equal [region], realm.regions
		assert region.realm.equal?(realm)
		assert_equal [area], region.areas
		assert area.region.equal?(region)
		assert area.realm.equal?(realm)
	end

	# TC-1697-028: Realm#add_region is idempotent and rejects wrong types or
	# foreign-Realm regions.  Derivation: Step 2 Design §2; registration
	# from Region.new must not double up, and foreign Regions are refused
	# with zero mutation.
	def test_028_add_region_idempotent_and_validating
		realm_a = DMUD::Realm.new(name: 'A')
		realm_b = DMUD::Realm.new(name: 'B')
		region_a = DMUD::Region.new(name: 'RA', realm: realm_a)
		region_b = DMUD::Region.new(name: 'RB', realm: realm_b)
		assert realm_a.add_region(region_a)
		assert_equal 1, realm_a.regions.count
		assert_raises(ArgumentError) { realm_a.add_region('not a region') }
		assert_raises(ArgumentError) { realm_a.add_region(region_b) }
		assert_equal [region_a], realm_a.regions
	end

	# TC-1697-029: Region#add_area is idempotent and rejects wrong types or
	# foreign-Region areas.  Derivation: Step 2 Design §2 (supersedes the
	# legacy duplicate-append pinned by TC-1502-022).
	def test_029_add_area_idempotent_and_validating
		realm = DMUD::Realm.new(name: 'R')
		region_1 = DMUD::Region.new(name: 'One', realm: realm)
		region_2 = DMUD::Region.new(name: 'Two', realm: realm)
		area_1 = DMUD::Area.new(name: 'A1', region: region_1)
		area_2 = DMUD::Area.new(name: 'A2', region: region_2)
		assert region_1.add_area(area_1)
		assert_equal 1, region_1.areas.count
		assert_raises(ArgumentError) { region_1.add_area('not an area') }
		assert_raises(ArgumentError) { region_1.add_area(area_2) }
		assert_equal [area_1], region_1.areas
	end

	# TC-1697-030: intra-Realm cross-Region Gate links traverse cleanly.
	# Derivation: DESIGN.md §1 "Gate boundary law" — Gates may cross
	# Regions within a Realm, never Realms.
	def test_030_cross_region_same_realm_gate
		realm = DMUD::Realm.new(name: 'One Realm')
		surface = DMUD::Region.new(name: 'Surface', realm: realm)
		caverns = DMUD::Region.new(name: 'Caverns', realm: realm)
		courtyard = DMUD::Area.new(name: 'Courtyard', region: surface)
		well_shaft = DMUD::Area.new(name: 'Well Shaft', region: caverns)
		gate = DMUD::Gate.new(name: 'Well Rope')
		assert courtyard.add_gate(gate)
		assert well_shaft.add_gate(gate)
		player = DMUD::Player.new(name: 'Spelunker', location: courtyard)
		assert player.move(gate)
		assert_equal well_shaft, player.location
		assert_equal caverns, player.location.region
		assert_equal realm, player.location.realm
		assert_equal courtyard.realm, player.location.realm
	end

	# TC-1697-031: cross-Realm Gate rejected via Area#add_gate with zero
	# mutation on either side.  Derivation: Q2 & Step 2 Design §2 —
	# "without mutating either @gates or gate.areas".
	def test_031_cross_realm_rejected_via_add_gate
		realm_a = DMUD::Realm.new(name: 'A')
		realm_b = DMUD::Realm.new(name: 'B')
		region_a = DMUD::Region.new(name: 'RA', realm: realm_a)
		region_b = DMUD::Region.new(name: 'RB', realm: realm_b)
		area_a = DMUD::Area.new(name: 'AA', region: region_a)
		area_b = DMUD::Area.new(name: 'AB', region: region_b)
		gate = DMUD::Gate.new(name: 'Rift')
		assert area_a.add_gate(gate)
		assert_raises(ArgumentError) { area_b.add_gate(gate) }
		assert_equal [], area_b.gates
		assert_equal [area_a], gate.areas.map { |entry| entry[:object] }
		assert_equal [gate], area_a.gates
	end

	# TC-1697-032: cross-Realm Gate rejected via Gate#add_area with zero
	# mutation.  Derivation: Step 2 Design §2 — same invariant from the
	# Gate side.
	def test_032_cross_realm_rejected_via_add_area
		realm_a = DMUD::Realm.new(name: 'A')
		realm_b = DMUD::Realm.new(name: 'B')
		region_a = DMUD::Region.new(name: 'RA', realm: realm_a)
		region_b = DMUD::Region.new(name: 'RB', realm: realm_b)
		area_a = DMUD::Area.new(name: 'AA', region: region_a)
		area_b = DMUD::Area.new(name: 'AB', region: region_b)
		gate = DMUD::Gate.new(name: 'Rift')
		assert gate.add_area(area_a)
		assert_raises(ArgumentError) { gate.add_area(area_b) }
		assert_equal [area_a], gate.areas.map { |entry| entry[:object] }
	end

	# TC-1697-033: a 3-way cross-Realm Gate rejects the foreign third Area
	# without disturbing the two existing links.  Derivation: Q2 & Step 2
	# Design §2 — the cross-Realm check covers every already-linked Area.
	def test_033_three_way_cross_realm_rejection
		realm_a = DMUD::Realm.new(name: 'A')
		realm_b = DMUD::Realm.new(name: 'B')
		region_a = DMUD::Region.new(name: 'RA', realm: realm_a)
		area_a1 = DMUD::Area.new(name: 'A1', region: region_a)
		area_a2 = DMUD::Area.new(name: 'A2', region: region_a)
		portal = DMUD::Gate.new(name: 'Portal')
		area_a1.add_gate(portal)
		area_a2.add_gate(portal)
		region_b = DMUD::Region.new(name: 'RB', realm: realm_b)
		area_b1 = DMUD::Area.new(name: 'B1', region: region_b)
		assert_raises(ArgumentError) { area_b1.add_gate(portal) }
		assert_equal 2, portal.areas.size
		assert_equal [], area_b1.gates
	end

	# TC-1697-034: Realm#blocked_gate_message accepts a custom non-default
	# flavor string.  Derivation: Step 2 Design §2 & DESIGN.md §3.
	def test_034_custom_blocked_gate_message
		realm = DMUD::Realm.new(name: 'Orbital', blocked_gate_message: 'Emergency bulkheads seal the corridor.')
		assert_equal 'Emergency bulkheads seal the corridor.', realm.blocked_gate_message
	end
end