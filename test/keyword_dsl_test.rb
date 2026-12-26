###
# Milestone 1 test cases — Section C: Strict Keyword-Only DSL.
#
# Covers TC-1697-035..050 from tests/TEST-CASES-ISSUE-32.md (issue #32,
# AC-3, #11, Q1, RULING H1): arbitrary keyword order on every
# constructor, positional/unknown-keyword/missing-keyword/wrong-type
# rejections across the whole API surface, helper keyword contracts, and
# silent single-contents registration with idempotent Area#enter.
###

require_relative 'test_helper'

class KeywordDslTest < DMUDTestCase
	# TC-1697-035: keyword construction happy paths in arbitrary order for
	# Realm, Region, Area, Gate.  Derivation: #11 ("Order no longer
	# matters") & Step 2 Design §2.
	def test_035_keyword_order_realm_region_area_gate
		realm = DMUD::Realm.new(
			blocked_gate_message: 'Wall.',
			description: 'Desc',
			name: 'R',
			rules: { tone: :gritty },
			setting_schema: {}
		)
		assert_equal 'R', realm.metadata[:name]
		assert_equal 'Desc', realm.metadata[:description]
		assert_equal 'Wall.', realm.blocked_gate_message
		assert_equal({ tone: :gritty }, realm.rules)
		assert_equal({}, realm.setting_schema)

		region = DMUD::Region.new(description: 'RegDesc', realm: realm, name: 'Reg', settings: {})
		assert_equal 'Reg', region.metadata[:name]
		assert_equal 'RegDesc', region.metadata[:description]

		area = DMUD::Area.new(default_start: true, description: 'ADesc', region: region, name: 'Start', settings: {})
		assert_equal 'Start', area.metadata[:name]
		assert_equal 'ADesc', area.metadata[:description]
		assert area.default_start?

		gate = DMUD::Gate.new(locked: true, traversable: false, visible: false, description: 'GDesc', name: 'Door')
		assert_equal 'Door', gate.metadata[:name]
		assert_equal 'GDesc', gate.metadata[:description]
		refute gate.visible
		refute gate.traversable
		assert gate.locked
	end

	# TC-1697-036: keyword construction happy paths for MobileObject, NPC,
	# MOB, Item, Player with defaults and overrides.  Derivation: AC-3,
	# AC-6, Step 2 Design §2 — subclass carryable defaults are #17
	# (MobileObject/Item true; Player/NPC/MOB false).
	def test_036_keyword_order_mobile_object_family
		_realm, region = scaffold
		area = DMUD::Area.new(name: 'A', region: region)
		[
			[DMUD::MobileObject, true],
			[DMUD::Item, true],
			[DMUD::Player, false],
			[DMUD::NPC, false],
			[DMUD::MOB, false]
		].each do |klass, carryable|
			obj = klass.new(
				carryable: carryable,
				description: 'D',
				location: area,
				movable: true,
				name: "Thing #{klass}"
			)
			assert_equal "Thing #{klass}", obj.metadata[:name]
			assert_equal 'D', obj.metadata[:description]
			assert_equal area, obj.location
			assert obj.movable
			assert_equal carryable, obj.carryable
		end
		# Defaults-only construction per class: name/location only.
		{
			DMUD::MobileObject => true,
			DMUD::Item => true,
			DMUD::Player => false,
			DMUD::NPC => false,
			DMUD::MOB => false
		}.each do |klass, carryable|
			obj = klass.new(name: 'N', location: area)
			assert_equal 'N', obj.metadata[:name]
			assert_equal '', obj.metadata[:description]
			assert obj.movable
			assert_equal carryable, obj.carryable
		end
	end

	# TC-1697-037: Session.new keyword happy path (arbitrary order,
	# autostart: false so the blocking loop never runs).
	# Derivation: Step 2 Design §2.
	def test_037_session_keyword_happy_path
		realm = DMUD::Realm.new(name: 'Sess Realm')
		region = DMUD::Region.new(name: 'Sess Region', realm: realm)
		lobby = DMUD::Area.new(name: 'Lobby', region: region, default_start: true)
		foyer = DMUD::Area.new(name: 'Foyer', region: region)
		player = DMUD::Player.new(name: 'P', location: lobby)
		session = DMUD::Session.new(
			autostart: false,
			name: 'Test Sess',
			realm: realm,
			start_location: foyer,
			player: player
		)
		assert_instance_of DMUD::Session, session
		assert_equal 'Test Sess', session.metadata[:name]
		assert session.player.equal?(player)
		assert player.location.equal?(foyer)
	end

	# TC-1697-038: helper keyword happy paths — Area#add_gate, Gate#add_area,
	# MobileObject#move (primary object positional, options strict keywords).
	# Derivation: Step 2 Design §2 & RULING H1.
	def test_038_helper_keyword_happy_paths
		_realm, region = scaffold
		area_a = DMUD::Area.new(name: 'A', region: region)
		area_b = DMUD::Area.new(name: 'B', region: region)
		area_c = DMUD::Area.new(name: 'C', region: region)
		gate = DMUD::Gate.new(name: 'Door')
		portal = DMUD::Gate.new(name: 'Portal')
		mob = DMUD::MOB.new(name: 'Mob', location: area_a)

		assert area_a.add_gate(gate, enterable: false, visible: false)
		assert gate.add_area(area_b, enterable: true, visible: false)
		# gate.areas entries record the exact :visible and :enterable flags.
		assert_equal({ object: area_a, visible: false, enterable: false }, gate.areas[0])
		assert_equal({ object: area_b, visible: false, enterable: true }, gate.areas[1])

		area_a.add_gate(portal)
		area_c.add_gate(portal)
		assert mob.move(portal, destination: area_c)
		assert_equal area_c, mob.location
	end

	# TC-1697-039: adversarial positional arguments rejected on Realm,
	# Region, Area, Gate.  Derivation: Q1 & AC-3 — class constructors take
	# zero positional arguments.
	def test_039_positional_rejected_realm_region_area_gate
		realm = DMUD::Realm.new(name: 'R')
		region = DMUD::Region.new(name: 'Reg', realm: realm)
		assert_raises(ArgumentError) { DMUD::Realm.new('Aethelgard') }
		assert_raises(ArgumentError) { DMUD::Region.new('House', realm) }
		assert_raises(ArgumentError) { DMUD::Region.new('House') }
		assert_raises(ArgumentError) { DMUD::Area.new('Foyer', region, 'Desc') }
		assert_raises(ArgumentError) { DMUD::Area.new('Foyer') }
		assert_raises(ArgumentError) { DMUD::Gate.new('Front Door') }
	end

	# TC-1697-040: adversarial positional arguments rejected on
	# MobileObject, NPC, MOB, Item, Player.  Derivation: Q1 & AC-3.
	def test_040_positional_rejected_mobile_object_family
		_realm, region = scaffold
		area = DMUD::Area.new(name: 'A', region: region)
		assert_raises(ArgumentError) { DMUD::MobileObject.new('Thing', area) }
		assert_raises(ArgumentError) { DMUD::NPC.new('Bob', area) }
		assert_raises(ArgumentError) { DMUD::MOB.new('Rat', area) }
		assert_raises(ArgumentError) { DMUD::Item.new('Sword', area, 'Sharp') }
		assert_raises(ArgumentError) { DMUD::Player.new('Leeroy Jenkins', area) }
	end

	# TC-1697-041: adversarial positional arguments rejected on Session.new.
	# Derivation: Q1 & AC-3.
	def test_041_positional_rejected_session
		_realm, region = scaffold
		area = DMUD::Area.new(name: 'A', region: region)
		player = DMUD::Player.new(name: 'P', location: area)
		assert_raises(ArgumentError) { DMUD::Session.new(player, area) }
		assert_raises(ArgumentError) { DMUD::Session.new(player) }
	end

	# TC-1697-042: adversarial positional OPTION arguments rejected on
	# add_gate, add_area, move.  Derivation: Q1, AC-3, Step 2 Design §2,
	# and RULING H1 — the primary target is positional; every option is a
	# strict keyword.
	def test_042_positional_options_rejected_on_helpers
		_realm, region = scaffold
		area_a = DMUD::Area.new(name: 'A', region: region)
		area_b = DMUD::Area.new(name: 'B', region: region)
		gate = DMUD::Gate.new(name: 'Door')
		mob = DMUD::MOB.new(name: 'Mob', location: area_a)
		area_a.add_gate(gate)
		area_b.add_gate(gate)
		assert_raises(ArgumentError) { area_a.add_gate(gate, false) }
		assert_raises(ArgumentError) { area_a.add_gate(gate, false, false) }
		assert_raises(ArgumentError) { gate.add_area(area_a, false) }
		assert_raises(ArgumentError) { mob.move(gate, area_b) }
	end

	# TC-1697-043: adversarial unknown keywords rejected across every
	# public constructor.  Derivation: #11 & AC-3 — unknown keywords raise
	# ArgumentError with no legacy positional shim.
	def test_043_unknown_keywords_rejected_constructors
		realm = DMUD::Realm.new(name: 'R')
		region = DMUD::Region.new(name: 'Reg', realm: realm)
		area = DMUD::Area.new(name: 'A', region: region)
		player = DMUD::Player.new(name: 'P', location: area)
		assert_raises(ArgumentError) { DMUD::Realm.new(name: 'R', bogus: 1) }
		assert_raises(ArgumentError) { DMUD::Region.new(name: 'Reg', realm: realm, desciption: 'typo') }
		assert_raises(ArgumentError) { DMUD::Area.new(name: 'A', region: region, proximity: :local) }
		assert_raises(ArgumentError) { DMUD::Gate.new(name: 'G', game_entrance: true) }
		assert_raises(ArgumentError) { DMUD::MobileObject.new(name: 'M', location: area, weight: 5) }
		assert_raises(ArgumentError) { DMUD::NPC.new(name: 'N', location: area, hostile: false) }
		assert_raises(ArgumentError) { DMUD::MOB.new(name: 'B', location: area, hp: 10) }
		assert_raises(ArgumentError) { DMUD::Item.new(name: 'I', location: area, stackable: true) }
		assert_raises(ArgumentError) { DMUD::Player.new(name: 'P', location: area, level: 1) }
		assert_raises(ArgumentError) { DMUD::Session.new(player: player, autostart: false, timeout: 5) }
	end

	# TC-1697-044: adversarial unknown keywords rejected on add_gate,
	# add_area, move.  Derivation: #11, AC-3, RULING H1.
	def test_044_unknown_keywords_rejected_on_helpers
		_realm, region = scaffold
		area_a = DMUD::Area.new(name: 'A', region: region)
		area_b = DMUD::Area.new(name: 'B', region: region)
		gate = DMUD::Gate.new(name: 'Door')
		mob = DMUD::MOB.new(name: 'Mob', location: area_a)
		assert_raises(ArgumentError) { area_a.add_gate(gate, visable: false) }
		assert_raises(ArgumentError) { gate.add_area(area_b, enterble: false) }
		assert_raises(ArgumentError) { mob.move(gate, target: area_b) }
	end

	# TC-1697-045: missing required keywords on MobileObject and subclasses
	# raise ArgumentError.  Derivation: Step 2 Design §2 — name: and
	# location: are required on all five classes (5 x 3 = 15 calls).
	def test_045_missing_required_keywords_mobile_object_family
		_realm, region = scaffold
		area = DMUD::Area.new(name: 'A', region: region)
		[DMUD::MobileObject, DMUD::NPC, DMUD::MOB, DMUD::Item, DMUD::Player].each do |klass|
			assert_raises(ArgumentError, "#{klass} with no keywords") { klass.new }
			assert_raises(ArgumentError, "#{klass} without name:") { klass.new(location: area) }
			assert_raises(ArgumentError, "#{klass} without location:") { klass.new(name: 'X') }
		end
	end

	# TC-1697-046: invalid location: types raise ArgumentError.
	# Derivation: Step 2 Design §2 — "requires name: and location:
	# (DMUD::Area)".
	def test_046_invalid_location_types_rejected
		_realm, region = scaffold
		assert_raises(ArgumentError) { DMUD::MobileObject.new(name: 'X', location: nil) }
		assert_raises(ArgumentError) { DMUD::Player.new(name: 'P', location: 'Foyer') }
		assert_raises(ArgumentError) { DMUD::Item.new(name: 'Sword', location: region) }
	end

	# TC-1697-047: Session.new requires a DMUD::Player for player:.
	# Derivation: Step 2 Design §2.
	def test_047_session_requires_player
		_realm, region = scaffold
		area = DMUD::Area.new(name: 'A', region: region)
		npc = DMUD::NPC.new(name: 'Bob', location: area)
		assert_raises(ArgumentError) { DMUD::Session.new(autostart: false) }
		assert_raises(ArgumentError) { DMUD::Session.new(player: nil, autostart: false) }
		assert_raises(ArgumentError) { DMUD::Session.new(player: npc, autostart: false) }
	end

	# TC-1697-048: DMUD::DMUDObject.new generates unique UUIDs and rejects
	# stray arguments.  Derivation: AC-3 + Unchanged TC-1502-020/021.
	def test_048_dmud_object_uuid_and_stray_args
		uuid_pattern = /\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/
		a = DMUD::DMUDObject.new
		b = DMUD::DMUDObject.new
		assert_match(uuid_pattern, a.id)
		assert_match(uuid_pattern, b.id)
		refute_equal a.id, b.id
		assert_raises(ArgumentError) { DMUD::DMUDObject.new('extra') }
		assert_raises(ArgumentError) { DMUD::DMUDObject.new(name: 'extra') }
	end

	# TC-1697-049: MobileObject.new registers the object in
	# location.contents cleanly and silently.  Derivation: Step 2 Design §2
	# — constructors must not print room-description spam; Area#enter (not
	# construction) owns display.
	def test_049_constructor_registers_silently
		_realm, region = scaffold
		area = DMUD::Area.new(name: 'A', region: region)
		stdout = StringIO.new
		original_stdout = $stdout
		$stdout = stdout
		item = DMUD::Item.new(name: 'Lantern', location: area)
		player = DMUD::Player.new(name: 'Leeroy Jenkins', location: area)
		$stdout = original_stdout
		assert_includes area.contents, item
		assert_includes area.contents, player
		assert_equal 1, area.contents.count(item)
		assert_equal 1, area.contents.count(player)
		refute_includes stdout.string, 'Location:'
	end

	# TC-1697-050: Area#enter is idempotent on @contents membership.
	# Derivation: Step 2 Design §2 ("without duplicate entries") — the seam
	# between MobileObject#new placement and Session#initialize calling
	# Area#enter.
	def test_050_area_enter_idempotent
		_realm, region = scaffold
		area = DMUD::Area.new(name: 'A', region: region)
		player = DMUD::Player.new(name: 'Leeroy Jenkins', location: area)
		messages = listen(player)
		assert area.enter(player)
		assert area.enter(player)
		assert_equal 1, area.contents.count(player)
		assert player.location.equal?(area)
		# Each enter delivers the Area description to the object.
		assert_equal 2, messages.count
		assert messages.all? { |m| m.include?('Location: A') }
	end

	private

	# Capture every message delivered to Player#message for the given block
	# of assertions.  Returns the captured message array.
	def listen(player)
		messages = []
		player.define_singleton_method(:message) { |m| messages << m }
		return messages
	end
end