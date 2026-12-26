###
# Tests for traversal output order (#7), migrated to the Milestone 1
# stateless Gate contract (#12) and DMUD::* keyword APIs (SE run #1697
# Step 5 Unit 1B).
###

require_relative 'test_helper'

# Test subclass that emits identifiable gate_specific output.
#
# MILESTONE 1 MIGRATION (superseded by TC-1697-052/054): gate_specific now
# receives the traveling object and the traversal context as ARGUMENTS
# (issue #12 stateless Gates) instead of reading the removed per-traversal
# @object instance variable.
class TestGate < DMUD::Gate
	def gate_specific(object, source_area: nil, destination_area: nil)
		object.message('TOLL: a toll troll demands payment.')
	end
end

class TraversalTest < DMUDTestCase
	# TC-1502-082: full pinned ordering, $DEBUG off (4 elements).
	# Derivation: RULING #7 items 1, 3, 4, 6.
	def test_traversal_order_debug_off
		world = build_test_gate_world
		messages = query_player(world[:player], 'move other')
		assert_order(messages, [
			"\033[2J\033[H",
			'TOLL: a toll troll demands payment.',
			'You step through the Toll Gate.',
			'Location: Other'
		])
	end

	# TC-1502-083: full pinned ordering, $DEBUG on (6 elements).
	# Derivation: RULING #7 all six items.
	def test_traversal_order_debug_on
		world = build_test_gate_world
		original_debug = $DEBUG
		$DEBUG = true
		messages = query_player(world[:player], 'move other')
		$DEBUG = original_debug

		assert_order(messages, [
			"\033[2J\033[H",
			/You have entered the 'Toll Gate' Gate/,
			'TOLL: a toll troll demands payment.',
			'You step through the Toll Gate.',
			/You have exited the 'Toll Gate' Gate/,
			'Location: Other'
		])
	end

	# TC-1502-084: step-through line's literal content.
	# Derivation: #21 AC verbatim.
	def test_step_through_line_content
		world = build_test_gate_world
		messages = query_player(world[:player], 'move other')
		assert_includes messages, 'You step through the Toll Gate.'
	end

	# TC-1502-085: entered/exited lines gated by $DEBUG with pinned wording.
	# Derivation: #21 AC "entered/exited lines only under $DEBUG" + RULING #7.
	def test_entered_exited_debug_gated
		world = build_test_gate_world
		[false, true].each do |debug|
			original_debug = $DEBUG
			$DEBUG = debug
			messages = query_player(DMUD::Player.new(name: 'Leeroy Jenkins', location: world[:start]), 'move other')
			$DEBUG = original_debug
			if debug
				assert messages.any? { |m| m.include?("You have entered the 'Toll Gate' Gate") }
				assert messages.any? { |m| m.include?("You have exited the 'Toll Gate' Gate") }
			else
				refute messages.any? { |m| m.include?("You have entered the 'Toll Gate' Gate") }
				refute messages.any? { |m| m.include?("You have exited the 'Toll Gate' Gate") }
			end
		end
	end

	# TC-1502-086: one-area (loop) gate traversal: pinned order holds.
	# Derivation: ARCHITECTURE.md one-area case + RULING #7; the loop Gate's
	# only endpoint IS the source Area, so "move <source name>" resolves to
	# the loop traversal (TC-1697-081).
	def test_loop_gate_traversal
		_realm, region = scaffold
		start = DMUD::Area.new(name: 'Start', region: region)
		gate = TestGate.new(name: 'Spinning Door')
		start.add_gate(gate)
		player = DMUD::Player.new(name: 'Leeroy Jenkins', location: start)
		messages = query_player(player, 'move start')
		assert_order(messages, [
			"\033[2J\033[H",
			'You step through the Spinning Door.'
		])
	end

	# TC-1502-090: one-area loop gate ordering: loop text is between
	# gate_specific output and the step-through line.
	# Derivation: RULING #7 one-area case, gate_specific + loop text ordering.
	def test_loop_gate_ordering_debug_off
		_realm, region = scaffold
		start = DMUD::Area.new(name: 'Start', region: region)
		gate = TestGate.new(name: 'Spinning Door')
		start.add_gate(gate)
		player = DMUD::Player.new(name: 'Leeroy Jenkins', location: start)
		messages = query_player(player, 'move start')
		assert_order(messages, [
			'TOLL: a toll troll demands payment.',
			'This Gate seems to only return to the Area you\'re leaving...',
			'You step through the Spinning Door.'
		])
	end

	# TC-1502-091: one-area loop gate ordering with $DEBUG on: entered,
	# gate_specific, loop text, step-through, exited.
	# Derivation: RULING #7 one-area case with debug lines included.
	def test_loop_gate_ordering_debug_on
		_realm, region = scaffold
		start = DMUD::Area.new(name: 'Start', region: region)
		gate = TestGate.new(name: 'Spinning Door')
		start.add_gate(gate)
		player = DMUD::Player.new(name: 'Leeroy Jenkins', location: start)
		original_debug = $DEBUG
		$DEBUG = true
		messages = query_player(player, 'move start')
		$DEBUG = original_debug
		assert_order(messages, [
			/You have entered the 'Spinning Door' Gate/,
			'TOLL: a toll troll demands payment.',
			'This Gate seems to only return to the Area you\'re leaving...',
			'You step through the Spinning Door.',
			/You have exited the 'Spinning Door' Gate/
		])
	end

	# TC-1502-087: Secret Room hidden-side gate ordering on a real fixture.
	# Derivation: RULING #7 applied to a real gate; gate name read dynamically.
	def test_secret_room_gate_ordering
		world = fixture_world
		gate = world[:foyer].gate_lookup('Secret Room')
		messages = query_player(world[:player], 'move secret room')
		assert_order(messages, [
			"\033[2J\033[H",
			"You step through the #{gate.metadata[:name]}.",
			'Location: Secret Room'
		])
	end

	# TC-1502-088: ordinary two-sided gate with default no-op gate_specific.
	# Derivation: RULING #7 applied to base Gate#gate_specific (which now
	# returns nil and therefore allows the traversal, TC-1697-056).
	def test_two_sided_gate_default_gate_specific
		world = fixture_world
		gate = world[:foyer].gate_lookup('Grand Hall')
		messages = query_player(world[:player], 'move grand hall')
		assert_order(messages, [
			"\033[2J\033[H",
			"You step through the #{gate.metadata[:name]}.",
			'Location: Grand Hall'
		])
	end

	# TC-1502-089: $DEBUG traversal lines include connection info.
	# Derivation: #21 AC "the $DEBUG traversal lines include them".
	def test_debug_traversal_lines_include_connection_info
		world = fixture_world
		gate = world[:foyer].gate_lookup('Grand Hall')
		label = gate.connection_label
		original_debug = $DEBUG
		$DEBUG = true
		messages = query_player(DMUD::Player.new(name: 'Leeroy Jenkins', location: world[:foyer]), 'move grand hall')
		$DEBUG = original_debug
		entered = messages.find { |m| m.include?("You have entered the '#{gate.metadata[:name]}' Gate") }
		exited  = messages.find { |m| m.include?("You have exited the '#{gate.metadata[:name]}' Gate") }
		refute_nil entered
		refute_nil exited
		assert_includes entered, label
		assert_includes exited, label
	end

	# TC-1502-115 (MIGRATED per Legacy Test Migration Inventory):
	# OLD: "move game lobby" from the Foyer round-tripped back into the
	#      Foyer via the game_entrance location-fudging (#13 bug).
	# NEW (superseded by TC-1697-066): the Front Door's Game Lobby endpoint
	#      is visible: false, enterable: false, so the forward move into
	#      the house works but the reverse move refuses cleanly in place —
	#      no step-through, no re-entered Location line.
	# Derivation: #32 Q3 + AC-5 + Step 2 Design §3 step 5 (2-area Gate
	# picks the non-source endpoint, which must be enterable).
	def test_one_way_front_door_refuses_reverse
		world = fixture_world
		player = DMUD::Player.new(name: 'Leeroy Jenkins', location: world[:lobby])

		# Forward: Lobby -> Foyer through the one-way Front Door works.
		messages = query_player(player, 'move foyer')
		assert messages.any? { |m| m.include?('Location: Foyer') }
		assert_equal world[:foyer], player.location

		# Reverse: Foyer -> Game Lobby refuses cleanly in place.
		messages = query_player(player, 'move game lobby')
		refute messages.any? { |m| m.include?('You step through') }
		refute messages.any? { |m| m.include?('Location: Foyer') }
		refute messages.empty?, 'expected a non-empty refusal message'
		assert_equal world[:foyer], player.location
		assert world[:foyer].contents.include?(player)
		refute world[:lobby].contents.include?(player)
	end

	# TC-1502-116 (MIGRATED per Legacy Test Migration Inventory):
	# OLD: moving through a >2-area Gate crashed with NoMethodError because
	#      destination selection was unimplemented (#14 bug).
	# NEW (superseded by TC-1697-084): "move a" routes directly to the named
	#      endpoint Area with no menu prompt and no crash.
	# Derivation: #32 Q4 + Step 2 Design §3 step 5.
	def test_three_area_gate_direct_move
		_realm, region = scaffold
		start = DMUD::Area.new(name: 'Start', region: region)
		a = DMUD::Area.new(name: 'A', region: region)
		b = DMUD::Area.new(name: 'B', region: region)
		gate = DMUD::Gate.new(name: 'Three-Way Gate')
		start.add_gate(gate)
		a.add_gate(gate)
		b.add_gate(gate)
		player = DMUD::Player.new(name: 'Leeroy Jenkins', location: start)
		messages = query_player(player, 'move a')
		assert_equal a, player.location
		assert messages.any? { |m| m.include?('Location: A') }
	end

	private

	def build_test_gate_world
		_realm, region = scaffold
		start = DMUD::Area.new(name: 'Start', region: region)
		other = DMUD::Area.new(name: 'Other', region: region)
		gate = TestGate.new(name: 'Toll Gate')
		start.add_gate(gate)
		other.add_gate(gate)
		player = DMUD::Player.new(name: 'Leeroy Jenkins', location: start)
		{ start: start, other: other, gate: gate, player: player }
	end

	# Return the index of the first message matching pattern.
	def index_of(messages, pattern)
		messages.index { |m| pattern.is_a?(Regexp) ? m.match?(pattern) : m.include?(pattern) }
	end

	# Assert that the given patterns appear in the captured messages in exactly
	# the order supplied.  Each pattern must be present, and each must occur at
	# a strictly lower index than the next.
	def assert_order(messages, patterns)
		indices = patterns.map { |pattern| index_of(messages, pattern) }
		labels = patterns.map { |p| p.is_a?(Regexp) ? p.source : p }
		indices.each_with_index do |idx, i|
			refute_nil idx, "expected '#{labels[i]}' to appear in output"
		end
		(1...indices.size).each do |i|
			assert_operator indices[i - 1], :<, indices[i],
				"expected '#{labels[i - 1]}' (index #{indices[i - 1]}) before '#{labels[i]}' (index #{indices[i]})"
		end
	end
end