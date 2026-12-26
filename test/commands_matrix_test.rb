###
# Milestone 1 test cases — Section G: command parsing & lookup regression
# matrix.
#
# Covers TC-1697-099 from tests/TEST-CASES-ISSUE-32.md (issue #32, AC-5,
# AC-6, Unchanged CommandsTest semantics #2/#4/#15 out of scope):
# word boundaries, case-insensitivity, gate-name traversal, not-accessible
# messages, "Move where?", and silent no-ops.
###

require_relative 'test_helper'

class CommandsMatrixTest < DMUDTestCase
	# TC-1697-099: the full command parsing & lookup regression matrix.
	# Derivation: Step 2 Design §2 (resolve_move_target: area names route
	# directly; connected GATE names traverse the Gate) + Unchanged
	# CommandsTest expectations; refusal literals are RULING H2 (the typed
	# target is echoed verbatim).
	def test_099_command_matrix
		world = fixture_world
		player = world[:player]

		# Invalid Command rows — no pattern may match these inputs.
		['', '   ', 'lookout', 'items', 'moved', 'xyzzy', '你好', '🎮'].each do |input|
			messages = query_player(player, input)
			assert_equal ['Invalid Command'], messages, "input #{input.inspect} should be an Invalid Command"
		end

		# Bare move aliases ask where.
		['move', 'm'].each do |input|
			messages = query_player(player, input)
			assert_equal ['Move where?'], messages, "input #{input.inspect} should ask Move where?"
		end

		# Unknown targets refuse with the pinned not-accessible literal.
		messages = query_player(player, 'move Dungeon')
		assert_equal ["Area 'Dungeon' not accessible from here."], messages
		messages = query_player(player, 'move Café')
		assert_equal ["Area 'Café' not accessible from here."], messages

		# Padded and case-insensitive moves still resolve.
		query_player(player, '  move GRAND HALL  ')
		assert_equal world[:grand_hall], player.location
		player.location = world[:grand_hall]
		query_player(player, 'MOVE Foyer')
		assert_equal world[:foyer], player.location

		# A connected GATE name traverses the Gate itself (Q4): the Grand
		# Archway links Foyer <-> Grand Hall.
		messages = query_player(player, 'move grand archway')
		assert_equal world[:grand_hall], player.location
		assert messages.any? { |m| m.include?('You step through the Grand Archway.') }

		# Silent no-ops: matched but intentionally do nothing (#15 out of
		# scope).
		['say', 'say  ', 'look', 'i', 'inventory'].each do |input|
			messages = query_player(player, input)
			assert_empty messages, "input #{input.inspect} should be a silent no-op"
		end
	end
end