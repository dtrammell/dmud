###
# Tests for object construction (#1 and unchanged construction behavior),
# migrated to the Milestone 1 DMUD::* namespace and strict keyword
# constructors (#11, Q1, Q5 — SE run #1697 Step 5 Unit 1B).
###

require_relative 'test_helper'

class ConstructionTest < DMUDTestCase
	# TC-1502-020: DMUDObject#id is a UUID-shaped string.
	# Derivation: ARCHITECTURE.md "sets @id to SecureRandom.uuid"; under
	# module DMUD the class is DMUD::DMUDObject (Q5, TC-1697-001).
	def test_dmud_object_id_is_uuid
		obj = DMUD::DMUDObject.new
		assert_match(/\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/, obj.id)
	end

	# TC-1502-021: DMUDObject#id is unique per instance.
	# Derivation: same as TC-020 (random UUID implies uniqueness).
	def test_dmud_object_ids_are_unique
		refute_equal DMUD::DMUDObject.new.id, DMUD::DMUDObject.new.id
	end

	# TC-1502-022 (MIGRATED per Legacy Test Migration Inventory):
	# OLD: Region.new() took zero arguments and add_area appended
	#      duplicates (count == 2 after a double add).
	# NEW (superseded by TC-1697-025/029): Region requires realm: (a
	#      DMUD::Realm, Q2) and add_area deduplicates idempotently
	#      (count == 1 after a double add).
	# Derivation: #32 Step 2 Design §2 ("add_area(area) rejects
	# non-DMUD::Area or mismatched-region areas and deduplicates
	# idempotently").
	def test_region_defaults_and_duplicate_add_area
		realm, _region = scaffold
		# Derivation: ARCHITECTURE.md Region section — the unchanged default
		# display name is 'New Region' when name: is omitted.
		assert_equal 'New Region', DMUD::Region.new(realm: realm).metadata[:name]
		r = DMUD::Region.new(name: 'Reg', realm: realm)
		assert_equal 'Reg', r.metadata[:name]

		a = DMUD::Area.new(name: 'A', region: r)
		assert r.add_area(a)
		assert r.add_area(a)
		assert_equal 1, r.instance_variable_get(:@areas).count
	end

	# TC-1502-023: Area#gate_lookup stays case-insensitive.
	# Derivation: ARCHITECTURE.md "case-insensitively searches ... for a
	# name match." — unchanged under module DMUD (Q5, TC-1697-002).
	def test_gate_lookup_case_insensitive
		world = fixture_world
		assert_same world[:foyer].gate_lookup('GRAND HALL'), world[:foyer].gate_lookup('grand hall')
	end

	# TC-1502-024: Area#gate_lookup ignores the hidden/visible flag.
	# Derivation: ARCHITECTURE.md "ignores the gate/area's visible flag
	# entirely." — a hidden endpoint stays reachable by name (#13, Q3).
	def test_gate_lookup_ignores_visibility
		world = fixture_world
		assert_equal world[:hidden_gate], world[:foyer].gate_lookup('Secret Room')
	end

	# TC-1502-025: MobileObject.new with both required keywords.
	# Derivation: #11 strict keyword constructors (name:, location:);
	# unchanged default empty description (TC-1697-036).
	def test_mobile_object_with_required_args
		_realm, region = scaffold
		area = DMUD::Area.new(name: 'A', region: region)
		obj = DMUD::MobileObject.new(name: 'Thing', location: area)
		assert_equal 'Thing', obj.metadata[:name]
		assert_equal area, obj.location
		assert_equal '', obj.metadata[:description]
	end

	# TC-1502-026: MobileObject.new missing location raises.
	# Derivation: location: is a required keyword with no default
	# (Q1/AC-3); a missing keyword raises ArgumentError.
	def test_mobile_object_missing_location_raises
		assert_raises(ArgumentError) { DMUD::MobileObject.new(name: 'Thing') }
	end

	# TC-1502-027: MobileObject.new with zero args raises.
	# Derivation: same signature, boundary of required-keyword count (Q1).
	def test_mobile_object_zero_args_raises
		assert_raises(ArgumentError) { DMUD::MobileObject.new }
	end

	# TC-1502-028: Item.new(name:, location:) succeeds.
	# Derivation: #21 AC "Item, NPC and MOB forward their constructor
	# arguments, so they can be created" — now via keywords (#11).
	def test_item_new_with_name_and_location
		_realm, region = scaffold
		area = DMUD::Area.new(name: 'A', region: region)
		item = DMUD::Item.new(name: 'Sword', location: area)
		assert_equal 'Sword', item.metadata[:name]
		assert_equal area, item.location
	end

	# TC-1502-029: NPC.new(name:, location:) succeeds, @carryable false.
	# Derivation: #21 AC + #17 subclass default carryable: false
	# (TC-1697-076).
	def test_npc_new_with_name_and_location
		_realm, region = scaffold
		area = DMUD::Area.new(name: 'A', region: region)
		npc = DMUD::NPC.new(name: 'Bob', location: area)
		assert_equal 'Bob', npc.metadata[:name]
		assert_equal false, npc.instance_variable_get(:@carryable)
	end

	# TC-1502-030: MOB.new(name:, location:) succeeds, @carryable false.
	# Derivation: same as TC-029, mirrored for MOB (#17, TC-1697-076).
	def test_mob_new_with_name_and_location
		_realm, region = scaffold
		area = DMUD::Area.new(name: 'A', region: region)
		mob = DMUD::MOB.new(name: 'Rat', location: area)
		assert_equal 'Rat', mob.metadata[:name]
		assert_equal false, mob.instance_variable_get(:@carryable)
	end

	# TC-1502-031: Item.new @carryable true.
	# Derivation: #17 Item default carryable: true (TC-1697-076).
	def test_item_carryable_true
		_realm, region = scaffold
		area = DMUD::Area.new(name: 'A', region: region)
		item = DMUD::Item.new(name: 'Sword', location: area)
		assert_equal true, item.instance_variable_get(:@carryable)
	end

	# TC-1502-032: Item.new with description forwards all keywords.
	# Derivation: #21 AC "forward their constructor arguments" (all
	# arguments, now keywords per #11).
	def test_item_new_forwards_description
		_realm, region = scaffold
		area = DMUD::Area.new(name: 'A', region: region)
		item = DMUD::Item.new(name: 'Sword', location: area, description: 'A sharp blade')
		assert_equal 'A sharp blade', item.metadata[:description]
	end

	# TC-1502-033: Item.new missing location still raises.
	# Derivation: requiredness propagates through the keyword forwarding
	# (Q1).
	def test_item_missing_location_raises
		assert_raises(ArgumentError) { DMUD::Item.new(name: 'Sword') }
	end

	# TC-1502-034: Item.new with zero args still raises.
	# Derivation: same reasoning as TC-033 (Q1).
	def test_item_zero_args_raises
		assert_raises(ArgumentError) { DMUD::Item.new }
	end

	# TC-1502-035 (MIGRATED per Legacy Test Migration Inventory):
	# OLD: carryable was NOT constructor-settable — a 4th positional
	#      argument raised, pinning the pre-#17 limitation.
	# NEW (superseded by TC-1697-036/076): carryable: and movable: ARE
	#      strict keyword constructor options with attr_accessors (#17);
	#      legacy positional arguments still raise ArgumentError (Q1).
	# Derivation: #32 Step 2 Design §2 ("exposes attr_accessor :movable,
	# :carryable" with keyword constructor defaults).
	def test_item_carryable_keyword_and_positional_rejection
		_realm, region = scaffold
		area = DMUD::Area.new(name: 'A', region: region)
		item = DMUD::Item.new(name: 'Sword', location: area, description: 'desc', carryable: true)
		assert_equal true, item.carryable
		assert_raises(ArgumentError) { DMUD::Item.new('Sword', area, 'desc', true) }
	end

	# TC-1502-036: Player.new construction stays unchanged (modulo keywords).
	# Derivation: ARCHITECTURE.md Player section; regression guard; the
	# Player default carryable: false is now a keyword default (#17).
	def test_player_new_unchanged
		_realm, region = scaffold
		area = DMUD::Area.new(name: 'A', region: region)
		player = DMUD::Player.new(name: 'Leeroy Jenkins', location: area)
		assert_equal 'Leeroy Jenkins', player.metadata[:name]
		assert_equal false, player.instance_variable_get(:@carryable)
	end
end