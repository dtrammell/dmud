###
# Milestone 1 test cases — Section F: Pre-Flight Safety, Object/Gate Flags,
# & All Gate Arities.
#
# Covers TC-1697-071..095 from tests/TEST-CASES-ISSUE-32.md (issue #32,
# AC-6, #14, #17, Q4, RULING H2/H4): @proximity removal, locked/traversable
# gate flags with exact refusal messages, movable/carryable flags, the
# contents.delete zero-call spy across every pre-flight failure, 1-area
# loop / 2-area / 5-area Nexus Portal arities, the Player#prompt_input
# numbered menu (valid, 0-cancel, blank/invalid/out-of-range/EOF,
# empty-menu, non-Player refusals), and adversarial explicit destinations.
###

require_relative 'test_helper'

# Array subclass that counts delete calls, used by TC-1697-080 to prove
# that failed traversals never remove the traveler from the source Area.
class DeleteSpyArray < Array
	attr_reader :delete_calls

	def initialize(*args)
		super(*args)
		@delete_calls = 0
	end

	def delete(*args)
		@delete_calls += 1
		super(*args)
	end
end

# Gate whose gate_specific hook counts its own invocations, used by
# TC-1697-077 to prove a movable: false traveler never reaches the Gate.
class CountingGate < DMUD::Gate
	def initialize(name: 'Counting Gate', description: '', visible: true, traversable: true, locked: false)
		super(name: name, description: description, visible: visible, traversable: traversable, locked: locked)
		@hook_calls = 0
	end

	attr_reader :hook_calls

	def gate_specific(object, source_area: nil, destination_area: nil)
		@hook_calls += 1
		return nil
	end
end

# Gate whose hook emits identifiable output for output-order assertions.
class HookGate < DMUD::Gate
	def gate_specific(object, source_area: nil, destination_area: nil)
		object.message('HOOK: gate_specific output.')
		return nil
	end
end

# Gate whose hook denies passage with an explicit false (the step-6
# failure mode of TC-1697-080).
class DenyingGate < DMUD::Gate
	def gate_specific(object, source_area: nil, destination_area: nil)
		object.message('TOLL DENIED: no coin.')
		return false
	end
end

class PreflightAndMultiGateTest < DMUDTestCase
	# TC-1697-071: obsolete Area@proximity is completely removed.
	# Derivation: AC-6 & Step 2 Design §2 ("Removes obsolete @proximity").
	def test_071_proximity_removed
		_realm, region = scaffold
		area = DMUD::Area.new(name: 'Hall', region: region)
		refute_includes area.instance_variables, :@proximity
		refute area.respond_to?(:proximity)
		refute area.respond_to?(:proximity=)
	end

	# TC-1697-072: Gate exposes locked, traversable, and visible accessors
	# with the specified constructor defaults.  Derivation: AC-6, #17,
	# Step 2 Design §2.
	def test_072_gate_flag_accessors_and_defaults
		g_default = DMUD::Gate.new(name: 'Plain')
		assert_equal true, g_default.visible
		assert_equal true, g_default.traversable
		assert_equal false, g_default.locked
		g_custom = DMUD::Gate.new(name: 'Vault', visible: false, traversable: false, locked: true)
		assert_equal false, g_custom.visible
		assert_equal false, g_custom.traversable
		assert_equal true, g_custom.locked
		# Runtime setters persist.
		g_default.locked = true
		g_default.traversable = false
		g_default.visible = false
		assert_equal true, g_default.locked
		assert_equal false, g_default.traversable
		assert_equal false, g_default.visible
	end

	# TC-1697-073: a locked Gate refuses traversal with the exact locked
	# message; unlocking restores traversal.  Derivation: Step 2 Design §3
	# step 4 verbatim — "The <gate name> is locked."
	def test_073_locked_gate_message_and_unlock
		_realm, region = scaffold
		area_a = DMUD::Area.new(name: 'A', region: region)
		area_b = DMUD::Area.new(name: 'B', region: region)
		vault = DMUD::Gate.new(name: 'Iron Door', locked: true)
		area_a.add_gate(vault)
		area_b.add_gate(vault)
		player = DMUD::Player.new(name: 'Sneak', location: area_a)
		messages = listen(player)

		refute player.move(vault)
		assert messages.any? { |m| m.include?('The Iron Door is locked.') }
		assert_equal area_a, player.location
		assert area_a.contents.include?(player)
		refute area_b.contents.include?(player)

		# Same refusal through the query seam.
		messages = query_player(player, 'move b')
		assert messages.any? { |m| m.include?('The Iron Door is locked.') }
		assert_equal area_a, player.location

		vault.locked = false
		messages = listen(player)
		assert player.move(vault)
		assert_equal area_b, player.location
		assert area_b.contents.include?(player)
		refute area_a.contents.include?(player)
	end

	# TC-1697-074: traversable: false emits source_area.realm's
	# blocked_gate_message, default AND custom.  Derivation: AC-6, #14,
	# #17, Step 2 Design §2 default literal + §3 step 4.
	def test_074_blocked_gate_message_default_and_custom
		# World 1: default Realm message.
		_realm1, region1 = scaffold
		a1 = DMUD::Area.new(name: 'A', region: region1)
		b1 = DMUD::Area.new(name: 'B', region: region1)
		g1 = DMUD::Gate.new(name: 'Sealed')
		a1.add_gate(g1)
		b1.add_gate(g1)
		g1.traversable = false
		player = DMUD::Player.new(name: 'Blocked', location: a1)
		messages = listen(player)
		refute player.move(g1)
		# Derivation: Realm default flavor literal (Step 2 Design §2).
		assert messages.any? { |m| m.include?('A mysterious barrier prevents you from passing.') }
		assert_equal a1, player.location
		assert a1.contents.include?(player)

		# World 2: custom non-default flavor.
		realm2 = DMUD::Realm.new(name: 'Orbital', blocked_gate_message: 'Emergency bulkheads seal the corridor.')
		region2 = DMUD::Region.new(name: 'Deck', realm: realm2)
		a2 = DMUD::Area.new(name: 'Airlock', region: region2)
		b2 = DMUD::Area.new(name: 'Hold', region: region2)
		g2 = DMUD::Gate.new(name: 'Hatch')
		a2.add_gate(g2)
		b2.add_gate(g2)
		g2.traversable = false
		player2 = DMUD::Player.new(name: 'Spacer', location: a2)
		messages2 = listen(player2)
		refute player2.move(g2)
		assert messages2.any? { |m| m.include?('Emergency bulkheads seal the corridor.') }
		assert_equal a2, player2.location
		assert a2.contents.include?(player2)
	end

	# TC-1697-075: pre-flight precedence — traversable is checked before
	# locked.  Derivation: Step 2 Design §3 step 4 sequence — the blocked
	# flavor belongs to the blocked passage itself, so it wins when both
	# flags are set.
	def test_075_traversable_precedes_locked
		realm = DMUD::Realm.new(name: 'Orbital', blocked_gate_message: 'Emergency bulkheads seal the corridor.')
		region = DMUD::Region.new(name: 'Deck', realm: realm)
		area_a = DMUD::Area.new(name: 'A', region: region)
		area_b = DMUD::Area.new(name: 'B', region: region)
		gate = DMUD::Gate.new(name: 'Sealed Vault', traversable: false, locked: true)
		area_a.add_gate(gate)
		area_b.add_gate(gate)
		player = DMUD::Player.new(name: 'Sealed', location: area_a)
		messages = listen(player)
		refute player.move(gate)
		assert messages.any? { |m| m.include?('Emergency bulkheads seal the corridor.') }
		refute messages.any? { |m| m.include?('is locked') }
		assert_equal area_a, player.location
	end

	# TC-1697-076: MobileObject movable/carryable accessors, subclass
	# defaults, and keyword overrides.  Derivation: AC-6, #17, Step 2
	# Design §2 & §4 (replaces legacy TC-1502-035).
	def test_076_movable_and_carryable_flags
		_realm, region = scaffold
		area = DMUD::Area.new(name: 'A', region: region)
		mobile = DMUD::MobileObject.new(name: 'M', location: area)
		item = DMUD::Item.new(name: 'Sword', location: area)
		player = DMUD::Player.new(name: 'P', location: area)
		npc = DMUD::NPC.new(name: 'N', location: area)
		mob = DMUD::MOB.new(name: 'B', location: area)
		# Defaults: movable true for every class; carryable true only for
		# MobileObject and Item (#17).
		[mobile, item, player, npc, mob].each { |o| assert o.movable }
		assert_equal true, mobile.carryable
		assert_equal true, item.carryable
		assert_equal false, player.carryable
		assert_equal false, npc.carryable
		assert_equal false, mob.carryable
		# Keyword overrides persist.
		anvil = DMUD::Item.new(name: 'Anvil', location: area, carryable: false, movable: false)
		refute anvil.carryable
		refute anvil.movable
		sprite = DMUD::NPC.new(name: 'Sprite', location: area, carryable: true)
		assert sprite.carryable
		frozen_hero = DMUD::Player.new(name: 'Frozen Hero', location: area, movable: false)
		refute frozen_hero.movable
		# Runtime setters persist.
		item.carryable = false
		refute item.carryable
		mob.movable = false
		refute mob.movable
	end

	# TC-1697-077: movable = false blocks movement cleanly before touching
	# the Gate.  Derivation: Step 2 Design §2 & §3 step 1 — the subclass
	# hook must never fire for a rooted traveler.
	def test_077_movable_false_blocks_before_gate
		_realm, region = scaffold
		area_a = DMUD::Area.new(name: 'A', region: region)
		area_b = DMUD::Area.new(name: 'B', region: region)
		counting_gate = CountingGate.new(name: 'Counted')
		area_a.add_gate(counting_gate)
		area_b.add_gate(counting_gate)
		player = DMUD::Player.new(name: 'Rooted', location: area_a, movable: false)
		messages = listen(player)
		refute player.move(counting_gate)
		refute messages.empty?, 'expected a refusal message'
		assert_equal area_a, player.location
		assert area_a.contents.include?(player)
		refute area_b.contents.include?(player)
		assert_equal 0, counting_gate.hook_calls

		messages = query_player(player, 'move b')
		refute messages.empty?
		assert_equal area_a, player.location
		assert_equal 0, counting_gate.hook_calls
	end

	# TC-1697-078: atomic pre-flight — a 0-area Gate refuses cleanly.
	# Derivation: AC-6 & Step 2 Design §3 steps 2–3.
	def test_078_zero_area_gate_refuses_cleanly
		_realm, region = scaffold
		area_a = DMUD::Area.new(name: 'A', region: region)
		orphan_gate = DMUD::Gate.new(name: 'Void Door')
		player = DMUD::Player.new(name: 'Wanderer', location: area_a)
		messages = listen(player)
		refute player.move(orphan_gate)
		refute messages.empty?, 'expected a refusal message'
		assert_equal area_a, player.location
		assert area_a.contents.include?(player)
	end

	# TC-1697-079: atomic pre-flight — an unlinked source Area refuses
	# cleanly without exception.  Derivation: Step 2 Design §3 step 2.
	def test_079_unlinked_source_refuses_cleanly
		_realm, region = scaffold
		area_a = DMUD::Area.new(name: 'A', region: region)
		area_b = DMUD::Area.new(name: 'B', region: region)
		area_c = DMUD::Area.new(name: 'C', region: region)
		gate = DMUD::Gate.new(name: 'Door')
		area_b.add_gate(gate)
		area_c.add_gate(gate)
		player = DMUD::Player.new(name: 'Lost', location: area_a)
		messages = listen(player)
		refute player.move(gate)
		refute messages.empty?, 'expected a refusal message'
		assert_equal area_a, player.location
		assert area_a.contents.include?(player)
		assert_equal [], area_b.contents
		assert_equal [], area_c.contents
	end

	# TC-1697-080: failed traversals never clear the screen, never emit
	# $DEBUG gate lines or step-through, and never delete from
	# source_area.contents.  Derivation: Step 2 Design §3 — "All checks
	# run before removing object from source_area.contents" (anti-regression
	# for the old premature-delete bug).  For the gate_specific => false
	# case (step 6) the hook runs after the clear-screen, so only move
	# atomicity is asserted.
	def test_080_failed_traversal_atomicity
		%w[
			movable_false
			unlinked_source
			zero_area_gate
			traversable_false
			locked_true
			unenterable_endpoint
		].each do |mode|
			player, gate, spy, source = build_preflight_failure(mode.to_sym)
			messages = listen(player)
			original_debug = $DEBUG
			$DEBUG = true
			result = player.move(gate)
			$DEBUG = original_debug
			refute result, "#{mode}: expected refusal"
			assert_equal 0, spy.delete_calls, "#{mode}: contents.delete must never run on pre-flight failure"
			refute messages.any? { |m| m.to_s.include?("\033[2J\033[H") }, "#{mode}: no clear-screen on pre-flight failure"
			refute messages.any? { |m| m.to_s.include?('You have entered the') }, "#{mode}: no $DEBUG entered line on pre-flight failure"
			refute messages.any? { |m| m.to_s.include?('You have exited the') }, "#{mode}: no $DEBUG exited line on pre-flight failure"
			refute messages.any? { |m| m.to_s.include?('You step through') }, "#{mode}: no step-through on pre-flight failure"
			assert player.location.equal?(source), "#{mode}: traveler stays in the source Area"
			assert_equal 1, source.contents.count(player), "#{mode}: source contents unchanged"
		end

		# gate_specific => false (step 6): abort before any movement and
		# before the step-through line.
		_realm, region = scaffold
		source = DMUD::Area.new(name: 'Source', region: region)
		other = DMUD::Area.new(name: 'Other', region: region)
		spy = DeleteSpyArray.new
		source.contents = spy
		denying = DenyingGate.new(name: 'Toll Gate')
		source.add_gate(denying)
		other.add_gate(denying)
		player = DMUD::Player.new(name: 'Pauper', location: source)
		messages = listen(player)
		refute player.move(denying)
		assert_equal 0, spy.delete_calls
		refute messages.any? { |m| m.to_s.include?('You step through') }
		assert messages.any? { |m| m.to_s.include?('TOLL DENIED: no coin.') }
		assert player.location.equal?(source)
	end

	# TC-1697-081: 1-area loop Gate traverses cleanly via gate name, area
	# name, and direct move.  Derivation: Step 2 Design §3 steps 5–7 & the
	# loop exemption in resolve_move_target (TC-1697-068 note).
	def test_081_one_area_loop_gate_all_entry_points
		_realm, region = scaffold
		maze = DMUD::Area.new(name: 'Twisty Maze', region: region)
		spin = HookGate.new(name: 'Spinning Door')
		maze.add_gate(spin)
		player = DMUD::Player.new(name: 'Leeroy Jenkins', location: maze)

		# 1) move <gate name>, $DEBUG off.
		original_debug = $DEBUG
		$DEBUG = false
		messages = query_player(player, 'move spinning door')
		$DEBUG = original_debug
		assert player.location.equal?(maze)
		assert_equal 1, maze.contents.count(player)
		assert_order(messages, [
			"\033[2J\033[H",
			'HOOK: gate_specific output.',
			"This Gate seems to only return to the Area you're leaving...",
			'You step through the Spinning Door.',
			'Location: Twisty Maze'
		])

		# 2) move <area name> — the loop Gate's only endpoint IS the source
		# Area, so this is the loop traversal — $DEBUG on.
		original_debug = $DEBUG
		$DEBUG = true
		messages = query_player(player, 'move twisty maze')
		$DEBUG = original_debug
		assert player.location.equal?(maze)
		assert_equal 1, maze.contents.count(player)
		assert_order(messages, [
			"\033[2J\033[H",
			/You have entered the 'Spinning Door' Gate/,
			'HOOK: gate_specific output.',
			"This Gate seems to only return to the Area you're leaving...",
			'You step through the Spinning Door.',
			/You have exited the 'Spinning Door' Gate/,
			'Location: Twisty Maze'
		])

		# 3) direct move.
		assert player.move(spin)
		assert player.location.equal?(maze)
		assert_equal 1, maze.contents.count(player)
	end

	# TC-1697-082: a 1-area loop Gate with enterable: false refuses cleanly
	# in place.  Derivation: Step 2 Design §3 step 5 ("requires endpoint
	# enterable: true").
	def test_082_loop_gate_enterable_false_refuses
		_realm, region = scaffold
		maze = DMUD::Area.new(name: 'Twisty Maze', region: region)
		spin = DMUD::Gate.new(name: 'Spinning Door')
		maze.add_gate(spin, visible: true, enterable: false)
		player = DMUD::Player.new(name: 'Leeroy Jenkins', location: maze)
		messages = listen(player)
		refute player.move(spin)
		refute messages.empty?, 'expected a refusal message'
		assert player.location.equal?(maze)
		assert_equal 1, maze.contents.count(player)
		refute messages.any? { |m| m.include?('You step through') }
	end

	# TC-1697-083: 2-area Gate full traversal, contents transfer, and the
	# pinned output orders with $DEBUG off and on.  Derivation: Step 2
	# Design §3 & Unchanged TC-1502-082/083/089 (connection label
	# 'Start <> Other').
	def test_083_two_area_gate_traversal_and_order
		_realm, region = scaffold
		start_area = DMUD::Area.new(name: 'Start', region: region)
		other = DMUD::Area.new(name: 'Other', region: region)
		gate = HookGate.new(name: 'Toll Gate')
		start_area.add_gate(gate)
		other.add_gate(gate)
		player = DMUD::Player.new(name: 'Leeroy Jenkins', location: start_area)

		# $DEBUG off: 4-element pinned order.
		original_debug = $DEBUG
		$DEBUG = false
		messages = query_player(player, 'move other')
		$DEBUG = original_debug
		assert_equal other, player.location
		refute start_area.contents.include?(player)
		assert other.contents.include?(player)
		assert_order(messages, [
			"\033[2J\033[H",
			'HOOK: gate_specific output.',
			'You step through the Toll Gate.',
			'Location: Other'
		])

		# Reverse traversal with $DEBUG on: 6-element pinned order with the
		# connection label included.
		original_debug = $DEBUG
		$DEBUG = true
		messages = listen(player)
		assert player.move(gate)
		$DEBUG = original_debug
		assert_equal start_area, player.location
		refute other.contents.include?(player)
		assert start_area.contents.include?(player)
		assert_order(messages, [
			"\033[2J\033[H",
			"You have entered the 'Toll Gate' Gate [Start <> Other]",
			'HOOK: gate_specific output.',
			'You step through the Toll Gate.',
			"You have exited the 'Toll Gate' Gate [Start <> Other]",
			'Location: Start'
		])
	end

	# TC-1697-084: >2-area Gate — direct `move <target_area>` routes
	# directly with NO menu prompt (replaces the legacy #14 crash).
	# Derivation: Q4 & Step 2 Design §3 step 5 & §4.
	def test_084_direct_area_name_routes_without_menu
		world = nexus_world
		player = DMUD::Player.new(name: 'Chooser', location: world[:hub])
		# WHY a one-shot stub rather than a blanket forbid: the command prompt
		# itself legitimately reads once through prompt_input (RULING H4); a
		# SECOND invocation would be the >2-area menu, which must never appear
		# for a direct area-name route ("fail if the menu input reader is
		# invoked again").
		prompt_inputs = ['move north']
		player.define_singleton_method(:prompt_input) do |prompt, add_history: false|
			raise 'menu prompt must not be invoked for a direct area-name move' if prompt_inputs.empty?
			prompt_inputs.shift
		end
		messages = query_player(player, 'move north')
		assert prompt_inputs.empty?, 'only the single command read may consume input'
		assert_equal world[:north], player.location
		refute world[:hub].contents.include?(player)
		assert world[:north].contents.include?(player)
		assert messages.any? { |m| m.include?('You step through the Nexus Portal.') }
		assert messages.any? { |m| m.include?('Location: North') }
	end

	# TC-1697-085: >2-area Gate — direct `move <hidden_area>` routes to a
	# visible: false, enterable: true endpoint without a menu.
	# Derivation: Q3 & Q4 — hidden-but-enterable endpoints are reachable
	# by name.
	def test_085_direct_move_to_hidden_area
		world = nexus_world
		player = DMUD::Player.new(name: 'Chooser', location: world[:hub])
		# Same one-shot seam as TC-1697-084: the command read only, never a menu.
		prompt_inputs = ['move hidden vault']
		player.define_singleton_method(:prompt_input) do |prompt, add_history: false|
			raise 'menu prompt must not be invoked for a direct area-name move' if prompt_inputs.empty?
			prompt_inputs.shift
		end
		messages = query_player(player, 'move hidden vault')
		assert prompt_inputs.empty?
		assert_equal world[:hidden_vault], player.location
		refute world[:hub].contents.include?(player)
		assert world[:hidden_vault].contents.include?(player)
		assert messages.any? { |m| m.include?('You step through the Nexus Portal.') }
	end

	# TC-1697-086: >2-area Gate — direct `move <unenterable_area>` refuses
	# cleanly in place without a menu.  Derivation: Step 2 Design §3
	# step 5 — an enterable: false destination is refused.
	def test_086_direct_move_to_unenterable_refuses
		world = nexus_world
		player = DMUD::Player.new(name: 'Chooser', location: world[:hub])
		# Same one-shot seam: the refusal must come from pre-flight, never a menu.
		prompt_inputs = ['move sealed pit']
		player.define_singleton_method(:prompt_input) do |prompt, add_history: false|
			raise 'menu prompt must not be invoked for a direct area-name move' if prompt_inputs.empty?
			prompt_inputs.shift
		end
		messages = query_player(player, 'move sealed pit')
		assert prompt_inputs.empty?
		refute messages.empty?, 'expected a refusal message'
		assert_equal world[:hub], player.location
		assert world[:hub].contents.include?(player)
		refute world[:sealed_pit].contents.include?(player)
		refute messages.any? { |m| m.include?('You step through') }
	end

	# TC-1697-087: >2-area Gate — `move <gate_name>` and player.move(gate)
	# prompt a numbered menu via Player#prompt_input(prompt,
	# add_history: false) listing ONLY visible && enterable non-source
	# endpoints.  Derivation: Q4, Step 2 Design §3 step 5, RULING H3/H4.
	def test_087_menu_lists_only_visible_and_enterable
		world = nexus_world

		# Via the query seam (`move nexus portal`).
		player = DMUD::Player.new(name: 'Chooser', location: world[:hub])
		prompt_flags = []
		# WHY a response queue: the first prompt_input read is the COMMAND
		# itself (add_history: true per RULING H4); only a menu would read a
		# second time, and that second read must use add_history: false.
		responses = ['move nexus portal', '1']
		player.define_singleton_method(:prompt_input) do |prompt, add_history: false|
			prompt_flags << add_history
			responses.shift
		end
		messages = query_player(player, 'move nexus portal')
		assert responses.empty?, 'exactly two reads: command then menu choice'
		# RULING H4: query reads with history, the menu reads without.
		assert_equal [true, false], prompt_flags
		menu_text = messages.find { |m| m.to_s.include?('Choose a destination:') }
		refute_nil menu_text, 'expected the numbered destination menu'
		menu_lines = menu_text.to_s.lines.map(&:strip)
		# Only North (1) and East (2) qualify: Hub is the source, Hidden
		# Vault is visible: false, Sealed Pit is enterable: false.
		assert_equal ['Choose a destination:', '1) North', '2) East'], menu_lines
		assert_equal world[:north], player.location

		# Via direct player.move(portal).
		player2 = DMUD::Player.new(name: 'Chooser 2', location: world[:hub])
		prompt_flags2 = []
		player2.define_singleton_method(:prompt_input) do |prompt, add_history: false|
			prompt_flags2 << add_history
			'2'
		end
		messages2 = listen(player2)
		assert player2.move(world[:portal])
		assert_equal [false], prompt_flags2
		menu_text2 = messages2.find { |m| m.to_s.include?('Choose a destination:') }
		refute_nil menu_text2
		assert_equal ['Choose a destination:', '1) North', '2) East'], menu_text2.to_s.lines.map(&:strip)
		assert_equal world[:east], player2.location
	end

	# TC-1697-088: valid menu selections move to the chosen Area.
	# Derivation: Q4, Step 2 Design §3 steps 5–7, RULING H4.
	def test_088_menu_valid_selection_moves
		world = nexus_world
		player = DMUD::Player.new(name: 'Chooser', location: world[:hub])
		player.define_singleton_method(:prompt_input) { |prompt, add_history: false| '2' }
		messages = listen(player)
		assert player.move(world[:portal])
		assert_equal world[:east], player.location
		refute world[:hub].contents.include?(player)
		assert world[:east].contents.include?(player)
		assert messages.any? { |m| m.include?('You step through the Nexus Portal.') }
		assert messages.any? { |m| m.include?('Location: East') }
	end

	# TC-1697-089: menu input "0" cancels cleanly in place.
	# Derivation: Step 2 Design §3 step 5, RULING H2/H4.
	def test_089_menu_zero_cancels
		world = nexus_world
		player = DMUD::Player.new(name: 'Chooser', location: world[:hub])
		player.define_singleton_method(:prompt_input) { |prompt, add_history: false| '0' }
		messages = listen(player)
		refute player.move(world[:portal])
		# Derivation: RULING H2/H4 — the menu text AND the cancellation
		# message are both delivered (menu first), so at least two
		# player-facing messages with a non-empty final cancellation line.
		assert_operator messages.size, :>=, 2, 'expected the menu plus a cancellation message'
		refute messages.last.to_s.strip.empty?, 'expected a non-empty cancellation message'
		assert_equal world[:hub], player.location
		assert world[:hub].contents.include?(player)
		refute messages.any? { |m| m.to_s.include?("\033[2J\033[H") }
		refute messages.any? { |m| m.include?('You step through') }
	end

	# TC-1697-090: blank, whitespace, non-numeric, negative, and
	# out-of-range menu inputs all cancel cleanly in place.
	# Derivation: Q4, BVA, RULING H2/H4 — "0"/blank/invalid/EOF cancels.
	def test_090_menu_invalid_inputs_cancel
		['', '   ', 'abc', '-1', '3', '99', '1.5'].each do |input|
			world = nexus_world
			player = DMUD::Player.new(name: 'Chooser', location: world[:hub])
			player.define_singleton_method(:prompt_input) { |prompt, add_history: false| input }
			messages = listen(player)
			result = player.move(world[:portal])
			refute result, "input #{input.inspect} should cancel"
			# Derivation: RULING H2/H4 — menu text plus a non-empty final
			# cancellation/invalid message for every cancelling input.
			assert_operator messages.size, :>=, 2, "input #{input.inspect}: expected the menu plus a cancel/invalid message"
			refute messages.last.to_s.strip.empty?, "input #{input.inspect}: expected a non-empty cancel/invalid message"
			assert_equal world[:hub], player.location, "input #{input.inspect}: stays in Hub"
			assert world[:hub].contents.include?(player)
			refute messages.any? { |m| m.to_s.include?("\033[2J\033[H") }, "input #{input.inspect}: no clear-screen"
			refute messages.any? { |m| m.include?('You step through') }, "input #{input.inspect}: no step-through"
		end
	end

	# TC-1697-091: menu EOF (nil) cancels cleanly without crashing.
	# Derivation: Q4, Step 2 Design §3 step 5, RULING H2/H4 — zero
	# NoMethodError.
	def test_091_menu_eof_cancels
		world = nexus_world
		player = DMUD::Player.new(name: 'Chooser', location: world[:hub])
		player.define_singleton_method(:prompt_input) { |prompt, add_history: false| nil }
		messages = listen(player)
		refute player.move(world[:portal])
		# Derivation: RULING H2/H4 — EOF cancels via the same non-empty
		# post-menu cancellation message as an explicit "0" (zero
		# NoMethodError on the nil input).
		assert_operator messages.size, :>=, 2, 'expected the menu plus a cancellation message'
		refute messages.last.to_s.strip.empty?, 'expected a non-empty cancellation message'
		assert_equal world[:hub], player.location
		assert world[:hub].contents.include?(player)
	end

	# TC-1697-092: a >2-area Gate with zero eligible (visible &&
	# enterable) non-source endpoints refuses cleanly WITHOUT prompting
	# stdin.  Derivation: Q4 & Step 2 Design §3 step 5 (adversarial
	# empty-menu edge).
	def test_092_empty_menu_refuses_without_prompting
		_realm, region = scaffold
		hub = DMUD::Area.new(name: 'Hub', region: region)
		hidden_room = DMUD::Area.new(name: 'Hidden Room', region: region)
		sealed_room = DMUD::Area.new(name: 'Sealed Room', region: region)
		portal = DMUD::Gate.new(name: 'Dead Portal')
		hub.add_gate(portal)
		hidden_room.add_gate(portal, visible: false, enterable: true)
		sealed_room.add_gate(portal, visible: true, enterable: false)
		player = DMUD::Player.new(name: 'Chooser', location: hub)
		forbid_prompt_input(player)
		messages = listen(player)
		refute player.move(portal)
		refute messages.empty?, 'expected a refusal message'
		assert_equal hub, player.location
		assert hub.contents.include?(player)
	end

	# TC-1697-093: non-Player MobileObjects (NPC, MOB, Item) on a >2-area
	# Gate WITHOUT a destination: refuse cleanly without reading stdin.
	# Derivation: Q4 verbatim — "refuse cleanly in place rather than
	# prompting $stdin or crashing".
	def test_093_non_players_refuse_without_destination
		world = nexus_world
		npc = DMUD::NPC.new(name: 'Bob', location: world[:hub])
		mob = DMUD::MOB.new(name: 'Rat', location: world[:hub])
		item = DMUD::Item.new(name: 'Sword', location: world[:hub])
		# Guard stdin: any read fails the test outright.
		guard = Object.new
		def guard.gets
			raise '$stdin must not be read by a non-Player traversal'
		end
		original_stdin = $stdin
		$stdin = guard
		begin
			[npc, mob, item].each do |traveler|
				refute traveler.move(world[:portal]), "#{traveler.class} should refuse without a destination"
				assert_equal world[:hub], traveler.location
				assert world[:hub].contents.include?(traveler)
			end
		ensure
			$stdin = original_stdin
		end
	end

	# TC-1697-094: non-Player MobileObjects WITH a valid destination:
	# keyword move cleanly.  Derivation: Q4 & Step 2 Design §3 step 5.
	def test_094_non_players_move_with_destination
		world = nexus_world
		npc = DMUD::NPC.new(name: 'Bob', location: world[:hub])
		mob = DMUD::MOB.new(name: 'Rat', location: world[:hub])
		item = DMUD::Item.new(name: 'Sword', location: world[:hub])
		[npc, mob, item].each do |traveler|
			assert traveler.move(world[:portal], destination: world[:north])
			assert_equal world[:north], traveler.location
			refute world[:hub].contents.include?(traveler)
			assert world[:north].contents.include?(traveler)
		end
	end

	# TC-1697-095: invalid / source / unlinked / unenterable explicit
	# destinations refuse cleanly in place.  Derivation: Step 2 Design §3
	# step 5 (adversarial explicit destination).
	def test_095_adversarial_explicit_destinations_refuse
		world = nexus_world
		elsewhere_region_area = DMUD::Area.new(name: 'Elsewhere', region: world[:region])
		mob = DMUD::MOB.new(name: 'Rat', location: world[:hub])
		player = DMUD::Player.new(name: 'Chooser', location: world[:hub])
		[
			world[:hub],        # the source Area itself
			elsewhere_region_area, # an unlinked Area (same Region)
			world[:sealed_pit]  # linked but enterable: false
		].each do |destination|
			[mob, player].each do |traveler|
				messages = listen(traveler)
				refute traveler.move(world[:portal], destination: destination),
					"#{traveler.class} -> #{destination.metadata[:name]} should refuse"
				assert_equal world[:hub], traveler.location
				assert world[:hub].contents.include?(traveler)
				refute messages.any? { |m| m.include?('You step through') }
			end
		end
	end

	private

	# Build the 5-area Nexus Portal fixture from TC-1697-084: Hub, North,
	# East, Hidden Vault (visible: false, enterable: true), and Sealed Pit
	# (visible: true, enterable: false), all linked in that order so the
	# interactive menu numbers North as 1 and East as 2.
	def nexus_world
		realm, region = scaffold
		hub = DMUD::Area.new(name: 'Hub', region: region)
		north = DMUD::Area.new(name: 'North', region: region)
		east = DMUD::Area.new(name: 'East', region: region)
		hidden_vault = DMUD::Area.new(name: 'Hidden Vault', region: region)
		sealed_pit = DMUD::Area.new(name: 'Sealed Pit', region: region)
		portal = DMUD::Gate.new(name: 'Nexus Portal')
		hub.add_gate(portal)
		north.add_gate(portal)
		east.add_gate(portal)
		hidden_vault.add_gate(portal, visible: false, enterable: true)
		sealed_pit.add_gate(portal, visible: true, enterable: false)
		{
			realm: realm, region: region, hub: hub, north: north, east: east,
			hidden_vault: hidden_vault, sealed_pit: sealed_pit, portal: portal
		}
	end

	# Build one pre-flight failure world per TC-1697-080 mode.  The source
	# Area's contents are a DeleteSpyArray so any contents.delete call is
	# counted.  Returns [player, gate, spy, source].
	def build_preflight_failure(mode)
		_realm, region = scaffold
		source = DMUD::Area.new(name: 'Source', region: region)
		other = DMUD::Area.new(name: 'Other', region: region)
		spy = DeleteSpyArray.new
		# WHY swap contents before constructing the traveler: the Player
		# constructor registers into location.contents, so the spy must be
		# in place first for the registration to land in it.
		source.contents = spy
		gate = case mode
		when :movable_false
			g = DMUD::Gate.new(name: 'Door')
			source.add_gate(g)
			other.add_gate(g)
			g
		when :unlinked_source
			g = DMUD::Gate.new(name: 'Door')
			third = DMUD::Area.new(name: 'Third', region: region)
			other.add_gate(g)
			third.add_gate(g)
			g
		when :zero_area_gate
			DMUD::Gate.new(name: 'Void Door')
		when :traversable_false
			g = DMUD::Gate.new(name: 'Sealed', traversable: false)
			source.add_gate(g)
			other.add_gate(g)
			g
		when :locked_true
			g = DMUD::Gate.new(name: 'Vault', locked: true)
			source.add_gate(g)
			other.add_gate(g)
			g
		when :unenterable_endpoint
			g = DMUD::Gate.new(name: 'One Way')
			source.add_gate(g)
			other.add_gate(g, enterable: false)
			g
		else
			flunk("unknown pre-flight failure mode: #{mode}")
		end
		player = DMUD::Player.new(name: 'Traveler', location: source, movable: mode != :movable_false)
		[player, gate, spy, source]
	end

	# Stub the shared input seam so any invocation fails the test — used
	# by the direct-routing tests where NO menu prompt may appear.
	def forbid_prompt_input(player)
		player.define_singleton_method(:prompt_input) do |*_args|
			raise 'prompt_input must not be called: no menu prompt is allowed here'
		end
	end

	# Capture every message delivered to Player#message.  Returns the
	# captured message array.
	def listen(player)
		messages = []
		player.define_singleton_method(:message) { |m| messages << m }
		return messages
	end

	# Return the index of the first message matching pattern.
	def index_of(messages, pattern)
		messages.index { |m| pattern.is_a?(Regexp) ? m.match?(pattern) : m.include?(pattern) }
	end

	# Assert that the given patterns appear in the captured messages in
	# exactly the order supplied.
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