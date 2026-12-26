###
# Tests for $DEBUG output gating (#3), migrated to the Milestone 1
# DMUD::* keyword APIs (SE run #1697 Step 5 Unit 1B).
#
# Migration note (Legacy Test Migration Inventory, TC-1502-063/064):
# MobileObject#new now registers the object into location.contents
# silently (TC-1697-049), and Area#enter is idempotent (TC-1697-050);
# the (ID:...) describe suffixes themselves stay $DEBUG-gated, so the
# assertions below are unchanged.
###

require_relative 'test_helper'

class DebugTest < DMUDTestCase
	# TC-1502-061: MATCH/No match lines absent with $DEBUG off.
	# Derivation: #3 AC and #21 AC.
	def test_match_lines_absent_when_debug_off
		world = fixture_world
		original_debug = $DEBUG
		$DEBUG = false
		stdout = StringIO.new
		original_stdout = $stdout
		$stdout = stdout
		['move foyer', 'look', 'xyzzy'].each do |input|
			query_player(DMUD::Player.new(name: 'Leeroy Jenkins', location: world[:foyer]), input)
		end
		$stdout = original_stdout
		$DEBUG = original_debug
		output = stdout.string
		refute_match(/MATCH/, output)
		refute_match(/No match/, output)
	end

	# TC-1502-062: MATCH line present with $DEBUG on.
	# Derivation: #3/#21 AC positive direction.
	def test_match_lines_present_when_debug_on
		world = fixture_world
		original_debug = $DEBUG
		$DEBUG = true
		stdout = StringIO.new
		original_stdout = $stdout
		$stdout = stdout
		query_player(world[:player], 'move grand hall')
		$stdout = original_stdout
		$DEBUG = original_debug
		assert_match(/MATCH/, stdout.string)
	end

	# TC-1502-063: per-item (ID:...) suffix absent with $DEBUG off.
	# Derivation: #3 AC and #21 AC; construction registers the player into
	# contents but the suffixes remain $DEBUG-gated (TC-1697-049).
	def test_contents_id_suffix_absent_when_debug_off
		_realm, region = scaffold
		area = DMUD::Area.new(name: 'A', region: region)
		DMUD::Player.new(name: 'P', location: area)
		original_debug = $DEBUG
		$DEBUG = false
		desc = area.describe
		$DEBUG = original_debug
		refute_match(/\(ID:/, desc)
	end

	# TC-1502-064: per-item (ID:...) suffix present with $DEBUG on.
	# Derivation: #3/#21 AC positive direction; Area#enter is now idempotent
	# on the construction-registered player (TC-1697-050), so the suffix
	# appears exactly as before.
	def test_contents_id_suffix_present_when_debug_on
		_realm, region = scaffold
		area = DMUD::Area.new(name: 'A', region: region)
		player = DMUD::Player.new(name: 'P', location: area)
		area.enter(player)
		original_debug = $DEBUG
		$DEBUG = true
		desc = area.describe
		$DEBUG = original_debug
		assert_includes desc, " (ID:#{player.id})"
	end

	# TC-1502-065: Area's own (ID:...) line stays correctly $DEBUG-gated.
	# Derivation: ARCHITECTURE.md (already correct pre-#21).
	def test_area_id_gated
		_realm, region = scaffold
		area = DMUD::Area.new(name: 'X', region: region)
		[false, true].each do |debug|
			original_debug = $DEBUG
			$DEBUG = debug
			desc = area.describe
			$DEBUG = original_debug
			if debug
				assert_match(/Location: X \(ID:/, desc)
			else
				assert_match(/Location: X\n/, desc)
				refute_match(/Location: X \(ID:/, desc)
			end
		end
	end

	# TC-1502-066: Area#initialize's "Initialized" debug line stays gated.
	# Derivation: ARCHITECTURE.md (already correct pre-#21).
	def test_area_initialize_debug_gated
		_realm, region = scaffold
		original_debug = $DEBUG
		[false, true].each do |debug|
			$DEBUG = debug
			stdout = StringIO.new
			original_stdout = $stdout
			$stdout = stdout
			DMUD::Area.new(name: 'X', region: region)
			$stdout = original_stdout
			if debug
				assert_match(/Area 'X' \(ID:/, stdout.string)
			else
				assert_empty stdout.string
			end
		end
		$DEBUG = original_debug
	end
end