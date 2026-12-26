###
# Shared test helpers for the DMUD minitest suite.
#
# MILESTONE 1 MIGRATION (issue #32, SE run #1697, Step 5 Unit 1B): the
# fixture world now uses the DMUD::* namespace and strict keyword
# constructors per tests/TEST-CASES-ISSUE-32.md (Conventions section), and
# query_player stubs the single shared input seam Player#prompt_input
# (RULING H4) via the same Reline.readline stub as before.
###

require 'minitest/autorun'
require 'open3'
require 'timeout'

# Load the engine via require_relative so the tests work regardless of the
# current working directory.
require_relative '../lib/dmud'

# Minimal TTY stand-in used by query_player so that Player#prompt_input
# follows its interactive Reline.readline path while tests run with a
# stubbed Reline.readline method.  Delegates output to the real stdout
# captured at construction to avoid delegating back to itself.
class FakeTTY
	def initialize(real_stdout)
		@real_stdout = real_stdout
	end

	def tty?
		return true
	end

	def write(*args)
		@real_stdout.write(*args)
	end

	def puts(*args)
		@real_stdout.puts(*args)
	end

	def print(*args)
		@real_stdout.print(*args)
	end
end

class DMUDTestCase < Minitest::Test
	# Build the Milestone 1 fixture world described in
	# tests/TEST-CASES-ISSUE-32.md (Conventions section):
	#   - DMUD::Realm "Aethelgard" with rules, a 5-entry setting_schema
	#     (non-identity Rational gravity, Integer ambient_temp, Symbol
	#     lighting enum, :boolean pvp_enabled, String biome_tag), and the
	#     custom blocked_gate_message 'A shimmering ward bars the passage.'
	#   - DMUD::Region "House" (gravity 2.5r, ambient_temp 72)
	#   - Areas "Game Lobby" (default_start: true), "Foyer"
	#     (gravity 0.75r), "Grand Hall", "Stairs", "Secret Room"
	#   - Gates: Front Door (Lobby side visible: false AND enterable: false;
	#     Foyer side visible/enterable), Grand Archway and Spiral Staircase
	#     (both sides visible/enterable), Hidden Passage (Foyer side
	#     visible/enterable; Secret Room side visible: false, enterable: true)
	#   - DMUD::Player "Leeroy Jenkins" placed in the Foyer
	#
	# Returns a Hash with the created objects.
	def fixture_world
		realm = DMUD::Realm.new(
			name: 'Aethelgard',
			description: 'A small realm used as a test fixture.',
			rules: { combat: :turn_based, max_inventory_depth: 4 },
			setting_schema: {
				gravity:      { type: Numeric, default: 1.25r, range: 0.25r..3.75r, area_override: true },
				ambient_temp: { type: Integer, default: 68, range: -40..120, area_override: false },
				lighting:     { type: Symbol, default: :dim, in: [:dark, :dim, :bright], area_override: true },
				pvp_enabled:  { type: :boolean, default: true, area_override: true },
				biome_tag:    { type: String, default: 'temperate', area_override: true }
			},
			blocked_gate_message: 'A shimmering ward bars the passage.'
		)
		house = DMUD::Region.new(
			name: 'House',
			realm: realm,
			settings: { gravity: 2.5r, ambient_temp: 72 }
		)
		lobby      = DMUD::Area.new(name: 'Game Lobby', region: house, default_start: true)
		foyer      = DMUD::Area.new(name: 'Foyer', region: house, settings: { gravity: 0.75r })
		grand_hall = DMUD::Area.new(name: 'Grand Hall', region: house)
		stairs     = DMUD::Area.new(name: 'Stairs', region: house)
		secret_room = DMUD::Area.new(name: 'Secret Room', region: house)

		front_door = DMUD::Gate.new(name: 'Front Door')
		lobby.add_gate(front_door, visible: false, enterable: false)
		foyer.add_gate(front_door, visible: true, enterable: true)

		arch_gate = DMUD::Gate.new(name: 'Grand Archway')
		foyer.add_gate(arch_gate)
		grand_hall.add_gate(arch_gate)

		stairs_gate = DMUD::Gate.new(name: 'Spiral Staircase')
		foyer.add_gate(stairs_gate)
		stairs.add_gate(stairs_gate)

		hidden_gate = DMUD::Gate.new(name: 'Hidden Passage')
		foyer.add_gate(hidden_gate)
		secret_room.add_gate(hidden_gate, visible: false, enterable: true)

		player = DMUD::Player.new(name: 'Leeroy Jenkins', location: foyer)

		return {
			realm:       realm,
			house:       house,
			lobby:       lobby,
			foyer:       foyer,
			grand_hall:  grand_hall,
			stairs:      stairs,
			secret_room: secret_room,
			front_door:  front_door,
			arch_gate:   arch_gate,
			stairs_gate: stairs_gate,
			hidden_gate: hidden_gate,
			player:      player
		}
	end

	# Build a minimal empty Realm/Region pair for ad-hoc Area construction in
	# tests that do not need the full fixture world.  Every DMUD::Area now
	# requires a DMUD::Region (and transitively a DMUD::Realm) per issue #32
	# Q2, so tests construct their scaffolding through this helper.
	#
	# Returns [realm, region].
	def scaffold
		realm = DMUD::Realm.new(name: 'Test Realm')
		region = DMUD::Region.new(name: 'Test Region', realm: realm)
		return [realm, region]
	end

	# Feed the given input string to the example world subprocess and return
	# [stdout, stderr, exit_status].  Uses a generous 30-second timeout to
	# absorb Session's per-turn sleep 1 (#16, out of scope).
	#
	# $DEBUG is enabled by setting it in a leading -e snippet rather than
	# with the -d flag.  This lets the game's own $DEBUG-gated output print
	# while avoiding Ruby's built-in exception printer, which would otherwise
	# emit Reline internal ENOTTY noise on a pipe.
	def run_example_world(input, debug: false)
		cmd = if debug
			['ruby', '-Ilib', '-e', '$DEBUG=true; load ARGV[0]', example_world_path]
		else
			['ruby', '-Ilib', example_world_path]
		end

		stdout, stderr, status = nil
		Timeout.timeout(30) do
			stdout, stderr, status = Open3.capture3(*cmd, stdin_data: input)
		end
		[stdout, stderr, status]
	end

	# Return the single example-world script path under examples/.
	def example_world_path
		candidates = Dir.glob('examples/*.rb')
		flunk('Expected exactly one example world under examples/') unless candidates.size == 1
		candidates.first
	end

	# Send one line of input to the player's query method and return an array
	# of every message that was delivered to Player#message.
	def query_player(player, input_line)
		messages = []
		player.define_singleton_method(:message) { |msg| messages << msg }

		# Temporarily replace Reline.readline so tests can drive Player#query
		# (via the shared Player#prompt_input seam, RULING H4) without a real
		# TTY.  Minitest's Object#stub is not available on the Reline module,
		# so we save and restore the original method manually.
		original_readline = Reline.method(:readline)
		Reline.define_singleton_method(:readline) { |*_args| input_line }

		# Player#prompt_input branches on $stdout.tty?.  Swap in a fake TTY so
		# the interactive Reline.readline branch runs and uses our stub.
		original_stdout = $stdout
		$stdout = FakeTTY.new(original_stdout)
		begin
			player.query
		ensure
			$stdout = original_stdout
			Reline.singleton_class.send(:define_method, :readline, original_readline)
		end

		messages
	end
end