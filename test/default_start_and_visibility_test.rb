###
# Milestone 1 test cases — Section E: Default Starting Area & per-endpoint
# visible:/enterable: flags, plus TC-1697-106 (Session#start Exits:
# listing, RULING H3).
#
# Covers TC-1697-058..070 and TC-1697-106 from
# tests/TEST-CASES-ISSUE-32.md (issue #32, AC-5, #13, Q3, RULING H3).
###

require_relative 'test_helper'

class DefaultStartAndVisibilityTest < DMUDTestCase
	# TC-1697-058: Gate@game_entrance is completely removed.
	# Derivation: AC-5 & Q3 — the location-fudging flag is gone.
	def test_058_game_entrance_removed
		gate = DMUD::Gate.new(name: 'Front Door')
		refute gate.respond_to?(:game_entrance)
		refute gate.respond_to?(:game_entrance=)
		refute_includes gate.instance_variables, :@game_entrance
		assert_raises(ArgumentError) { DMUD::Gate.new(name: 'X', game_entrance: true) }
	end

	# TC-1697-059: default_start: defaults to false and default_start: true
	# registers Realm#default_start_area.  Derivation: Step 2 Design §2.
	def test_059_default_start_flag_and_registration
		realm, region = scaffold
		regular = DMUD::Area.new(name: 'Hall', region: region)
		refute regular.default_start?
		refute regular.default_start
		spawn_area = DMUD::Area.new(name: 'Lobby', region: region, default_start: true)
		assert spawn_area.default_start?
		assert spawn_area.default_start
		assert realm.default_start_area.equal?(spawn_area)
	end

	# TC-1697-060: a second default_start: true Area in the same Realm
	# raises ArgumentError cleanly.  Derivation: Q3 — "at most one
	# default_start: true Area per Realm"; the rejection leaves the
	# existing registration intact and attaches the rejected Area nowhere.
	def test_060_second_default_start_rejected
		realm = DMUD::Realm.new(name: 'R')
		region_1 = DMUD::Region.new(name: 'One', realm: realm)
		region_2 = DMUD::Region.new(name: 'Two', realm: realm)
		spawn_1 = DMUD::Area.new(name: 'Lobby', region: region_1, default_start: true)
		assert_raises(ArgumentError) do
			DMUD::Area.new(name: 'Alt Spawn', region: region_2, default_start: true)
		end
		assert_raises(ArgumentError) do
			DMUD::Area.new(name: 'Alt Spawn', region: region_1, default_start: true)
		end
		assert realm.default_start_area.equal?(spawn_1)
		refute_includes region_2.areas.map { |a| a.metadata[:name] }, 'Alt Spawn'
		refute_includes region_1.areas.map { |a| a.metadata[:name] }, 'Alt Spawn'
	end

	# TC-1697-061: distinct Realms can each register their own
	# default_start: true Area.  Derivation: Q3 & AC-5 — uniqueness is
	# per-Realm.
	def test_061_distinct_realms_own_their_own_default_start
		realm_a = DMUD::Realm.new(name: 'A')
		reg_a = DMUD::Region.new(name: 'RA', realm: realm_a)
		spawn_a = DMUD::Area.new(name: 'Spawn A', region: reg_a, default_start: true)
		realm_b = DMUD::Realm.new(name: 'B')
		reg_b = DMUD::Region.new(name: 'RB', realm: realm_b)
		spawn_b = DMUD::Area.new(name: 'Spawn B', region: reg_b, default_start: true)
		assert realm_a.default_start_area.equal?(spawn_a)
		assert realm_b.default_start_area.equal?(spawn_b)
	end

	# TC-1697-062: Session.new(player:, realm:, autostart: false) places a
	# new player into realm.default_start_area via Area#enter.
	# Derivation: AC-5 & Step 2 Design §2 — the initial Area describe is
	# delivered exactly once and no stale registration survives the move.
	def test_062_session_places_player_at_realm_default_start
		realm = DMUD::Realm.new(name: 'Spawn Realm')
		region = DMUD::Region.new(name: 'R', realm: realm)
		lobby = DMUD::Area.new(name: 'Game Lobby', region: region, default_start: true)
		other = DMUD::Area.new(name: 'Other', region: region)
		player = DMUD::Player.new(name: 'Leeroy Jenkins', location: other)
		messages = listen(player)
		DMUD::Session.new(player: player, realm: realm, autostart: false)
		assert player.location.equal?(lobby)
		assert lobby.contents.include?(player)
		assert_equal 1, lobby.contents.count(player)
		assert messages.any? { |m| m.include?('Location: Game Lobby') }
		# The previous Area holds no stale duplicate registration.
		refute other.contents.include?(player)
	end

	# TC-1697-063: explicit start_location: is honored over
	# realm.default_start_area.  Derivation: Step 2 Design §2 resolution
	# order (start_location: first).
	def test_063_session_honors_explicit_start_location
		realm = DMUD::Realm.new(name: 'Spawn Realm')
		region = DMUD::Region.new(name: 'R', realm: realm)
		lobby = DMUD::Area.new(name: 'Game Lobby', region: region, default_start: true)
		foyer = DMUD::Area.new(name: 'Foyer', region: region)
		player = DMUD::Player.new(name: 'Leeroy Jenkins', location: lobby)
		messages = listen(player)
		DMUD::Session.new(player: player, start_location: foyer, realm: realm, autostart: false)
		assert player.location.equal?(foyer)
		assert foyer.contents.include?(player)
		assert messages.any? { |m| m.include?('Location: Foyer') }
		refute lobby.contents.include?(player)
	end

	# TC-1697-064: with no start_location: and no realm.default_start_area,
	# the Session falls back to player.location.  Derivation: Step 2
	# Design §2 ("resolves starting Area from start_location: (or
	# realm.default_start_area / player.location)").
	def test_064_session_falls_back_to_player_location
		realm_no_default = DMUD::Realm.new(name: 'No Default')
		region = DMUD::Region.new(name: 'R', realm: realm_no_default)
		foyer = DMUD::Area.new(name: 'Foyer', region: region)
		assert_nil realm_no_default.default_start_area

		player = DMUD::Player.new(name: 'Leeroy Jenkins', location: foyer)
		messages = listen(player)
		DMUD::Session.new(player: player, realm: realm_no_default, autostart: false)
		assert player.location.equal?(foyer)
		assert_equal 1, foyer.contents.count(player)
		assert messages.any? { |m| m.include?('Location: Foyer') }

		player2 = DMUD::Player.new(name: 'Second', location: foyer)
		messages2 = listen(player2)
		DMUD::Session.new(player: player2, autostart: false)
		assert player2.location.equal?(foyer)
		assert_equal 1, foyer.contents.count(player2)
		assert messages2.any? { |m| m.include?('Location: Foyer') }
	end

	# TC-1697-065: hidden-but-enterable endpoint (visible: false,
	# enterable: true) is omitted from Exits: but reachable by name.
	# Derivation: AC-5 & Q3.
	def test_065_hidden_but_enterable_reachable
		world = fixture_world
		foyer_visible_exits = world[:foyer].gates.flat_map do |gate|
			gate.areas.select { |e| e[:visible] }.map { |e| e[:object].metadata[:name] }
		end - ['Foyer']
		# Derivation: fixture wiring — Foyer's visible exits are exactly
		# Grand Hall (Archway) and Stairs (Spiral Staircase); the Secret
		# Room side of the Hidden Passage is visible: false.
		refute_includes foyer_visible_exits, 'Secret Room'
		assert_includes foyer_visible_exits, 'Grand Hall'
		assert_includes foyer_visible_exits, 'Stairs'

		messages = query_player(world[:player], 'move secret room')
		assert_equal world[:secret_room], world[:player].location
		refute world[:foyer].contents.include?(world[:player])
		assert world[:secret_room].contents.include?(world[:player])
		assert messages.any? { |m| m.include?('You step through the Hidden Passage.') }
		assert messages.any? { |m| m.include?('Location: Secret Room') }
	end

	# TC-1697-066: one-way hidden endpoint (Front Door Lobby side
	# visible: false, enterable: false): forward Lobby -> Foyer works;
	# reverse Foyer -> Game Lobby refuses cleanly in place with no
	# round-trip.  Derivation: AC-5, Q3, Issue #13.
	def test_066_one_way_front_door
		world = fixture_world
		player = DMUD::Player.new(name: 'Leeroy Jenkins', location: world[:lobby])

		messages = query_player(player, 'move foyer')
		assert_equal world[:foyer], player.location
		assert world[:foyer].contents.include?(player)
		refute world[:lobby].contents.include?(player)
		assert messages.any? { |m| m.include?('Location: Foyer') }

		messages = query_player(player, 'move game lobby')
		refute messages.empty?, 'expected a non-empty refusal message'
		refute messages.any? { |m| m.include?('You step through') }
		# Zero round-trip re-entry: no new Location line is delivered.
		refute messages.any? { |m| m.include?('Location: Foyer') }
		assert_equal world[:foyer], player.location
		assert world[:foyer].contents.include?(player)
		refute world[:lobby].contents.include?(player)
	end

	# TC-1697-067: one-way VISIBLE endpoint (visible: true,
	# enterable: false): outgoing traversal into the enterable side works;
	# the reverse attempt refuses cleanly in place.  Derivation: AC-5,
	# AC-6, Q3, RULING H2/H3 (see also TC-1697-106).
	def test_067_visible_but_unenterable_refuses_reverse
		_realm, region = scaffold
		ledge = DMUD::Area.new(name: 'Ledge', region: region)
		pit = DMUD::Area.new(name: 'Pit', region: region)
		chute = DMUD::Gate.new(name: 'Drop Chute')
		ledge.add_gate(chute, visible: true, enterable: false)
		pit.add_gate(chute, visible: true, enterable: true)
		player = DMUD::Player.new(name: 'Dropper', location: ledge)

		assert player.move(chute)
		assert_equal pit, player.location
		refute ledge.contents.include?(player)
		assert pit.contents.include?(player)

		messages = listen(player)
		refute player.move(chute)
		refute messages.empty?, 'expected a non-empty refusal message'
		refute messages.any? { |m| m.include?('You step through') }
		assert_equal pit, player.location
		assert pit.contents.include?(player)
		assert_equal [], ledge.contents

		# Same reverse refusal through the query seam (`move ledge`): the
		# visible Ledge endpoint resolves as a move target but refuses because
		# it is enterable: false (TC-1697-067 step 2).
		messages = query_player(player, 'move ledge')
		refute messages.empty?, 'expected a non-empty refusal message'
		refute messages.any? { |m| m.include?('You step through') }
		assert_equal pit, player.location
		assert pit.contents.include?(player)
	end

	# TC-1697-068: "move foyer" while already in Foyer refuses cleanly
	# without a round-trip.  Derivation: Step 2 Design §2 — move targets
	# resolve connected NON-SOURCE Areas unless a 1-area loop Gate is
	# present (Foyer has none).
	def test_068_move_current_area_refuses
		world = fixture_world
		messages = query_player(world[:player], 'move foyer')
		assert_equal ["Area 'foyer' not accessible from here."], messages
		assert_equal world[:foyer], world[:player].location
		assert world[:foyer].contents.include?(world[:player])
		# The typed target is echoed verbatim (RULING H2), so it is
		# lowercase 'foyer' as typed.
	end

	# TC-1697-069: Gate#connection_label, #to_s, and #inspect formats.
	# Derivation: Step 2 Design §2 verbatim — the class prefix is
	# namespaced (Q5) and the label formats are unchanged (issue #21
	# RULING #4/#5).
	def test_069_label_to_s_and_inspect_formats
		_realm, region = scaffold
		empty = DMUD::Gate.new(name: 'Test Gate')
		assert_equal '(no areas)', empty.connection_label

		foyer = DMUD::Area.new(name: 'Foyer', region: region)
		loop_gate = DMUD::Gate.new(name: 'Loop Gate')
		foyer.add_gate(loop_gate)
		assert_equal 'Foyer (loop)', loop_gate.connection_label

		hall = DMUD::Area.new(name: 'Grand Hall', region: region)
		two = DMUD::Gate.new(name: 'Test Gate')
		foyer.add_gate(two)
		hall.add_gate(two)
		assert_equal 'Foyer <> Grand Hall', two.connection_label
		assert_equal 'Test Gate [Foyer <> Grand Hall]', two.to_s
		assert_equal "#<DMUD::Gate id=#{two.id} name=Test Gate connections=Foyer <> Grand Hall>", two.inspect

		secret = DMUD::Area.new(name: 'Secret Room', region: region)
		hidden = DMUD::Gate.new(name: 'Hidden Gate')
		foyer.add_gate(hidden)
		secret.add_gate(hidden, visible: false, enterable: true)
		assert_equal 'Foyer <> Secret Room (hidden)', hidden.connection_label

		hub = DMUD::Area.new(name: 'Hub', region: region)
		north = DMUD::Area.new(name: 'North', region: region)
		east = DMUD::Area.new(name: 'East', region: region)
		three = DMUD::Gate.new(name: 'Triple Gate')
		hub.add_gate(three)
		north.add_gate(three)
		east.add_gate(three)
		assert_equal 'Hub <> North <> East', three.connection_label
	end

	# TC-1697-070: Gate#add_area records default and explicit visible: /
	# enterable: flags in gate.areas.  Derivation: Step 2 Design §2
	# verbatim entry shape { object:, visible:, enterable: }.
	def test_070_add_area_records_flags
		_realm, region = scaffold
		area_a = DMUD::Area.new(name: 'A', region: region)
		area_b = DMUD::Area.new(name: 'B', region: region)
		gate = DMUD::Gate.new(name: 'Door')
		assert gate.add_area(area_a)
		assert gate.add_area(area_b, visible: false, enterable: false)
		assert_equal({ object: area_a, visible: true, enterable: true }, gate.areas[0])
		assert_equal({ object: area_b, visible: false, enterable: false }, gate.areas[1])
	end

	# TC-1697-106: Session#start's Exits: listing includes
	# visible: true, enterable: false endpoints and excludes visible: false
	# ones (RULING H3).  Derivation: RULING H3 verbatim — visible: is
	# honored literally in Exits:, while the >2-area menu (TC-1697-087)
	# keeps filtering to visible && enterable.
	def test_106_exits_listing_honors_visible_literally
		world = exits_world

		# In-process: moving into the visible-but-unenterable endpoint
		# refuses cleanly in place (per TC-1697-067).
		player = DMUD::Player.new(name: 'Leeroy Jenkins', location: world[:pit])
		messages = query_player(player, 'move high ledge')
		refute messages.empty?, 'expected a non-empty refusal message'
		refute messages.any? { |m| m.include?('You step through') }
		assert_equal world[:pit], player.location
		assert world[:pit].contents.include?(player)

		# Subprocess: one Session#start turn with immediate EOF, capturing
		# the Exits: listing delivered for the Pit.
		script = <<~'RUBY'
			require 'dmud'
			include DMUD
			realm = Realm.new(name: 'Exits Realm')
			region = Region.new(name: 'Pits', realm: realm)
			pit = Area.new(name: 'Pit', region: region)
			high_ledge = Area.new(name: 'High Ledge', region: region)
			game_lobby = Area.new(name: 'Game Lobby', region: region)
			secret_room = Area.new(name: 'Secret Room', region: region)
			corridor = Area.new(name: 'Corridor', region: region)
			chute = Gate.new(name: 'Drop Chute')
			high_ledge.add_gate(chute, visible: true, enterable: false)
			pit.add_gate(chute, visible: true, enterable: true)
			front_door = Gate.new(name: 'Front Door')
			game_lobby.add_gate(front_door, visible: false, enterable: false)
			pit.add_gate(front_door, visible: true, enterable: true)
			hidden_passage = Gate.new(name: 'Hidden Passage')
			secret_room.add_gate(hidden_passage, visible: false, enterable: true)
			pit.add_gate(hidden_passage, visible: true, enterable: true)
			archway = Gate.new(name: 'Archway')
			pit.add_gate(archway, visible: true, enterable: true)
			corridor.add_gate(archway, visible: true, enterable: true)
			player = Player.new(name: 'Leeroy Jenkins', location: pit)
			Session.new(player: player, realm: realm)
		RUBY
		stdout, _stderr, status = Open3.capture3('ruby', '-Ilib', '-e', script, stdin_data: '')
		assert status.success?, 'expected the exits world subprocess to exit 0'
		exit_lines = stdout.lines.map(&:chomp).select { |l| l.match?(/^\s+> /) }
		# Derivation: RULING H3 — High Ledge (visible: true, enterable:
		# false) IS listed; Game Lobby (visible: false, enterable: false)
		# and Secret Room (visible: false, enterable: true) are NOT.
		assert_equal ['  > High Ledge', '  > Corridor'], exit_lines
	end

	private

	# Build the TC-1697-106 exits fixture: a Pit connected to four
	# endpoints exercising every visible/enterable combination.
	def exits_world
		realm = DMUD::Realm.new(name: 'Exits Realm')
		region = DMUD::Region.new(name: 'Pits', realm: realm)
		pit = DMUD::Area.new(name: 'Pit', region: region)
		high_ledge = DMUD::Area.new(name: 'High Ledge', region: region)
		game_lobby = DMUD::Area.new(name: 'Game Lobby', region: region)
		secret_room = DMUD::Area.new(name: 'Secret Room', region: region)
		corridor = DMUD::Area.new(name: 'Corridor', region: region)

		chute = DMUD::Gate.new(name: 'Drop Chute')
		high_ledge.add_gate(chute, visible: true, enterable: false)
		pit.add_gate(chute, visible: true, enterable: true)

		front_door = DMUD::Gate.new(name: 'Front Door')
		game_lobby.add_gate(front_door, visible: false, enterable: false)
		pit.add_gate(front_door, visible: true, enterable: true)

		hidden_passage = DMUD::Gate.new(name: 'Hidden Passage')
		secret_room.add_gate(hidden_passage, visible: false, enterable: true)
		pit.add_gate(hidden_passage, visible: true, enterable: true)

		archway = DMUD::Gate.new(name: 'Archway')
		pit.add_gate(archway, visible: true, enterable: true)
		corridor.add_gate(archway, visible: true, enterable: true)

		{
			realm: realm, region: region, pit: pit, high_ledge: high_ledge,
			game_lobby: game_lobby, secret_room: secret_room, corridor: corridor
		}
	end

	# Capture every message delivered to Player#message.  Returns the
	# captured message array.
	def listen(player)
		messages = []
		player.define_singleton_method(:message) { |m| messages << m }
		return messages
	end
end