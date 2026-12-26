###
# Milestone 1 test cases — Section D: Stateless Gates.
#
# Covers TC-1697-051..057 from tests/TEST-CASES-ISSUE-32.md (issue #32,
# AC-4, #12): zero per-traversal instance variables before, during
# (via an in-hook probe), and after traversals; exact gate_specific
# arguments across all Gate arities; the explicit-false atomic abort;
# nil/truthy hook returns allowing traversal; and reentrant nested
# traversal through the same Gate instance.
###

require_relative 'test_helper'

# Probe Gate that captures self.instance_variables DURING gate_specific
# (TC-1697-052).  The capture line runs BEFORE @observed_ivars is
# assigned, so the probe's own bookkeeping never appears in the observed
# list.
class ProbeGate < DMUD::Gate
	def gate_specific(object, source_area: nil, destination_area: nil)
		@observed_ivars = self.instance_variables.dup
		return nil
	end

	def observed_ivars
		return @observed_ivars
	end
end

# Recording Gate that captures the full traversal argument triple on each
# gate_specific call (TC-1697-054).
class RecordingGate < DMUD::Gate
	def gate_specific(object, source_area: nil, destination_area: nil)
		@calls = [] unless @calls
		@calls << [object, source_area, destination_area]
		return nil
	end

	def calls
		return @calls || []
	end
end

# Toll gate whose gate_specific denies passage with an explicit false
# (TC-1697-055).
class TollDenyingGate < DMUD::Gate
	def gate_specific(object, source_area: nil, destination_area: nil)
		object.message('TOLL DENIED: no coin.')
		return false
	end
end

# Gate that permits traversal with an explicit truthy return
# (TC-1697-056).
class TruthyGate < DMUD::Gate
	def gate_specific(object, source_area: nil, destination_area: nil)
		return :ok
	end
end

# Reentrant Gate: while player_1 is inside the hook, player_2 traverses
# the SAME Gate instance in the opposite direction (TC-1697-057).  The
# trigger is guarded on player_1 so player_2's nested traversal does not
# recurse.
class ReentrantGate < DMUD::Gate
	def initialize(player_1:, player_2:, **keywords)
		super(**keywords)
		@player_1 = player_1
		@player_2 = player_2
	end

	def gate_specific(object, source_area: nil, destination_area: nil)
		@player_2.move(self) if object.equal?(@player_1)
		return true
	end
end

class StatelessGateTest < DMUDTestCase
	# The three per-traversal instance variables that must NEVER exist on a
	# Gate (AC-4 verbatim).
	TRAVERSAL_IVARS = [:@object, :@source_area, :@destination_area].freeze

	# TC-1697-051: Gate has no per-traversal instance variables before
	# traversal.  Derivation: AC-4 verbatim.
	def test_051_no_traversal_ivars_before
		gate, _area_a, _area_b = two_area_gate
		TRAVERSAL_IVARS.each do |ivar|
			refute_includes gate.instance_variables, ivar, "#{ivar} must not exist before traversal"
		end
	end

	# TC-1697-052: Gate has no per-traversal instance variables DURING
	# traversal (in-hook probe).  Derivation: AC-4 — "absent before,
	# during, and after traversal".
	def test_052_no_traversal_ivars_during_hook
		_realm, region = scaffold
		area_a = DMUD::Area.new(name: 'A', region: region)
		area_b = DMUD::Area.new(name: 'B', region: region)
		gate = ProbeGate.new(name: 'Probe')
		area_a.add_gate(gate)
		area_b.add_gate(gate)
		player = DMUD::Player.new(name: 'Probe Runner', location: area_a)
		assert player.move(gate)
		observed = gate.observed_ivars
		refute_nil observed, 'probe must capture instance_variables during the hook'
		TRAVERSAL_IVARS.each do |ivar|
			refute_includes observed, ivar, "#{ivar} must not exist during traversal"
		end
	end

	# TC-1697-053: Gate has no per-traversal instance variables AFTER
	# succeeding or failing traversals.  Derivation: AC-4 & #12.  Each
	# failure part builds a fresh world AND a fresh player linked to that
	# world's source Area, and asserts the exact branch refusal message, so
	# every part provably exercises its own pre-flight branch (a stale
	# player from another world would refuse earlier at the unlinked-source
	# check and silently skip the branch under test).
	def test_053_no_traversal_ivars_after_success_and_failures
		# (a) successful traversal
		gate, _a, _b = two_area_gate
		player = DMUD::Player.new(name: 'Traveler', location: gate.areas[0][:object])
		assert player.move(gate)
		TRAVERSAL_IVARS.each { |ivar| refute_includes gate.instance_variables, ivar }

		# (b) locked-gate failure — fresh player in the linked source Area.
		_realm, region = scaffold
		area_a = DMUD::Area.new(name: 'A', region: region)
		area_b = DMUD::Area.new(name: 'B', region: region)
		locked = DMUD::Gate.new(name: 'Vault', locked: true)
		area_a.add_gate(locked)
		area_b.add_gate(locked)
		locked_player = DMUD::Player.new(name: 'Locked', location: area_a)
		locked_messages = listen(locked_player)
		refute locked_player.move(locked)
		# Derivation: RULING H2 pinned literal "The <gate name> is locked."
		assert locked_messages.any? { |m| m.include?('The Vault is locked.') }
		TRAVERSAL_IVARS.each { |ivar| refute_includes locked.instance_variables, ivar }

		# (c) traversable: false failure — fresh player in the linked source.
		blocked = DMUD::Gate.new(name: 'Sealed', traversable: false)
		area_a.add_gate(blocked)
		area_b.add_gate(blocked)
		blocked_player = DMUD::Player.new(name: 'Blocked', location: area_a)
		blocked_messages = listen(blocked_player)
		refute blocked_player.move(blocked)
		# Derivation: RULING H2 — traversable: false emits the source Realm's
		# blocked_gate_message, here the default literal.
		assert blocked_messages.any? { |m| m.include?('A mysterious barrier prevents you from passing.') }
		TRAVERSAL_IVARS.each { |ivar| refute_includes blocked.instance_variables, ivar }

		# (d) unenterable-endpoint failure — fresh player in the linked source.
		one_way = DMUD::Gate.new(name: 'One Way')
		area_a.add_gate(one_way)
		area_b.add_gate(one_way, enterable: false)
		refused_player = DMUD::Player.new(name: 'Refused', location: area_a)
		refused_messages = listen(refused_player)
		refute refused_player.move(one_way)
		# Derivation: RULING H2 — unenterable endpoints are behavioral; the
		# branch message is the "cannot be entered" refusal.
		assert refused_messages.any? { |m| m.include?('cannot be entered') }
		TRAVERSAL_IVARS.each { |ivar| refute_includes one_way.instance_variables, ivar }
	end

	# TC-1697-054: gate_specific receives the exact traversal arguments
	# across all Gate arities.  Derivation: Step 2 Design §2 & §3 —
	# [player, source, destination] per arity:
	#   1-area loop: [player, start, start]
	#   2-area:      [player, start, other]
	#   3-area with explicit destination: [player, hub, chosen]
	def test_054_gate_specific_arguments_all_arities
		_realm, region = scaffold

		# 1-area loop gate: source == destination == the loop's only Area.
		maze = DMUD::Area.new(name: 'Twisty Maze', region: region)
		loop_gate = RecordingGate.new(name: 'Loop')
		maze.add_gate(loop_gate)
		loop_player = DMUD::Player.new(name: 'Looper', location: maze)
		assert loop_player.move(loop_gate)
		assert_equal 1, loop_gate.calls.count
		assert loop_gate.calls[0][0].equal?(loop_player)
		assert loop_gate.calls[0][1].equal?(maze)
		assert loop_gate.calls[0][2].equal?(maze)

		# 2-area gate: destination is the non-source endpoint.
		start_area = DMUD::Area.new(name: 'Start', region: region)
		other_area = DMUD::Area.new(name: 'Other', region: region)
		two_gate = RecordingGate.new(name: 'Toll Gate')
		start_area.add_gate(two_gate)
		other_area.add_gate(two_gate)
		two_player = DMUD::Player.new(name: 'Pair', location: start_area)
		assert two_player.move(two_gate)
		assert_equal 1, two_gate.calls.count
		assert two_gate.calls[0][0].equal?(two_player)
		assert two_gate.calls[0][1].equal?(start_area)
		assert two_gate.calls[0][2].equal?(other_area)

		# 3-area gate with an explicit destination: [player, hub, chosen].
		hub = DMUD::Area.new(name: 'Hub', region: region)
		north = DMUD::Area.new(name: 'North', region: region)
		east = DMUD::Area.new(name: 'East', region: region)
		three_gate = RecordingGate.new(name: 'Triple')
		hub.add_gate(three_gate)
		north.add_gate(three_gate)
		east.add_gate(three_gate)
		hub_player = DMUD::Player.new(name: 'Chooser', location: hub)
		assert hub_player.move(three_gate, destination: north)
		assert_equal 1, three_gate.calls.count
		assert three_gate.calls[0][0].equal?(hub_player)
		assert three_gate.calls[0][1].equal?(hub)
		assert three_gate.calls[0][2].equal?(north)
	end

	# TC-1697-055: gate_specific returning false aborts the traversal
	# atomically before leaving the source Area.  Derivation: Step 2
	# Design §2 & §3 step 6 — no commit, no step-through, no re-entry.
	def test_055_gate_specific_false_aborts_atomically
		_realm, region = scaffold
		area_a = DMUD::Area.new(name: 'A', region: region)
		area_b = DMUD::Area.new(name: 'B', region: region)
		toll_gate = TollDenyingGate.new(name: 'Toll Gate')
		area_a.add_gate(toll_gate)
		area_b.add_gate(toll_gate)
		player = DMUD::Player.new(name: 'Pauper', location: area_a)
		messages = listen(player)
		result = player.move(toll_gate)
		assert_equal false, result
		assert player.location.equal?(area_a)
		assert area_a.contents.include?(player)
		refute area_b.contents.include?(player)
		assert messages.any? { |m| m.include?('TOLL DENIED: no coin.') }
		refute messages.any? { |m| m.include?('You step through') }
		refute messages.any? { |m| m.include?('Location: ') }
	end

	# TC-1697-056: gate_specific returning nil (the default) or truthy
	# allows the traversal to commit.  Derivation: Step 2 Design §2 —
	# only an explicit false aborts.
	def test_056_gate_specific_nil_and_truthy_commit
		_realm, region = scaffold
		area_a = DMUD::Area.new(name: 'A', region: region)
		area_b = DMUD::Area.new(name: 'B', region: region)

		# (a) base Gate#gate_specific returns nil.
		base_gate = DMUD::Gate.new(name: 'Plain')
		area_a.add_gate(base_gate)
		area_b.add_gate(base_gate)
		player = DMUD::Player.new(name: 'Base', location: area_a)
		assert player.move(base_gate)
		assert_equal area_b, player.location
		refute area_a.contents.include?(player)
		assert area_b.contents.include?(player)

		# (b) a subclass returning :ok (truthy) commits too.
		truthy = TruthyGate.new(name: 'Blessed')
		area_a.add_gate(truthy)
		area_b.add_gate(truthy)
		player2 = DMUD::Player.new(name: 'Blessed', location: area_a)
		assert player2.move(truthy)
		assert_equal area_b, player2.location
		refute area_a.contents.include?(player2)
		assert area_b.contents.include?(player2)
	end

	# TC-1697-057: reentrant / nested traversal through the same Gate
	# instance has zero cross-contamination.  Derivation: #12 — the old
	# per-traversal ivars "isn't reentrant: two players going through the
	# same gate at the same time".
	def test_057_reentrant_traversal_no_cross_contamination
		_realm, region = scaffold
		area_a = DMUD::Area.new(name: 'A', region: region)
		area_b = DMUD::Area.new(name: 'B', region: region)
		player_1 = DMUD::Player.new(name: 'One', location: area_a)
		player_2 = DMUD::Player.new(name: 'Two', location: area_b)
		reentrant_gate = ReentrantGate.new(name: 'Revolving Door', player_1: player_1, player_2: player_2)
		area_a.add_gate(reentrant_gate)
		area_b.add_gate(reentrant_gate)

		assert player_1.move(reentrant_gate)

		# player_2 was moved b -> a by the hook; player_1 committed a -> b.
		assert player_2.location.equal?(area_a)
		assert area_a.contents.include?(player_2)
		assert player_1.location.equal?(area_b)
		assert area_b.contents.include?(player_1)
		refute area_a.contents.include?(player_1)
		refute area_b.contents.include?(player_2)
		TRAVERSAL_IVARS.each do |ivar|
			refute_includes reentrant_gate.instance_variables, ivar
		end
	end

	private

	# Build a plain two-area Gate world.  Returns [gate, area_a, area_b].
	def two_area_gate
		_realm, region = scaffold
		area_a = DMUD::Area.new(name: 'A', region: region)
		area_b = DMUD::Area.new(name: 'B', region: region)
		gate = DMUD::Gate.new(name: 'Door')
		area_a.add_gate(gate)
		area_b.add_gate(gate)
		[gate, area_a, area_b]
	end

	# Capture every message delivered to Player#message.  Returns the
	# captured message array.
	def listen(player)
		messages = []
		player.define_singleton_method(:message) { |m| messages << m }
		return messages
	end
end