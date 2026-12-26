require 'reline'

###
# Class: Player
#
# The Player object represents a player in the game.  Players are able to move around and
# interact with Areas and Objects via their available command index.  Players are queried
# for input via the 'query' method which then processes the command index for a match and
# executes the 'command' method if a valid command is matched.
#
# Milestone 1 (issue #32): Player#prompt_input is the single shared
# interactive input seam (RULING H4) used by both Player#query (with
# history) and the >2-area Gate destination menu (without history).
###

module DMUD

	class Player < MobileObject
		# Command table.
		#
		# Each entry maps a command symbol to a hash with:
		#   :type  => :extended or :generic
		#   :match => Regexp that must match the stripped input line
		#
		# Regexes use word boundaries (\b) and case-insensitive matching so that
		# bare keywords such as "look" or "i" match, while prefix collisions such
		# as "lookout" or "items" do not.
		COMMAND_PATTERNS = {
			:move => {
				:type  => :extended,
				:match => /^(m|move|go|walk|run)\b/i,
			},
			:say => {
				:type  => :extended,
				:match => /^(s|say|talk|yell)\b/i,
			},
			:look => {
				:type  => :extended,
				:match => /^(l|look|inspect)\b/i,
			},
			:inventory => {
				:type  => :extended,
				:match => /^(i|inventory)\b/i,
			},
		}.freeze

		# Initialization
		#
		# Inputs:
		#   name        => String display name (REQUIRED keyword)
		#   location    => DMUD::Area the player starts in (REQUIRED keyword)
		#   description => String (default '')
		#   movable     => whether the player can move (default true, #17)
		#   carryable   => players are never carryable (default false, #17)
		#
		# Output: returns a new Player.
		# Side effects: registers into location.contents (via MobileObject)
		# and sets up Reline tab-completion for the command list.
		# Raises: ArgumentError for positional or unknown arguments (Q1) or a
		# non-Area location (TC-1697-046).
		def initialize(
			name:,
			location:,
			description: '',
			movable: true,
			carryable: false
		)
			super(name: name, location: location, description: description, movable: movable, carryable: carryable)

			@commands = COMMAND_PATTERNS.dup

			# Create a separate list of just the commands for Reline auto-completion
			@commandlist = @commands.keys.map(&:to_s)

			# Set up Reline auto-completion
			Reline.completion_append_character = ' '
			Reline.completion_proc = proc { |s| @commandlist.grep(/^#{Regexp.escape(s)}/) }
		end

		# Incoming message processor for messages received by the MobileObject.
		# Player is the only MobileObject subclass that actually renders messages
		# to the player's console today.
		#
		# Inputs: message => String to render.
		# Output: nil.
		# Side effects: writes to $stdout.
		def message(message)
			puts message
		end

		# Read one line of interactive input from the player.
		#
		# Single shared input seam (RULING H4): used by both #query (with
		# history) and the >2-area Gate destination menu (without history).
		#
		# Inputs:
		#   prompt      => String shown to the player
		#   add_history => whether the line enters Reline history
		# Output: the entered line WITHOUT its line terminator in BOTH
		# branches — Reline.readline already strips the terminator, and the
		# non-TTY branch chomps it — or nil at EOF.
		# Side effects: prints the prompt and reads a line from $stdin.
		#
		# WHY branch on $stdout.tty?: Reline needs a real terminal; on a
		# pipe it emits ENOTTY noise, so the plain gets path is used instead.
		#
		# WHY chomp in the non-TTY branch: $stdin.gets keeps its trailing
		# newline, which would otherwise leak into the $DEBUG "Input: '%s'"
		# line and into command matching downstream; chomping makes both
		# branches return the same shape.
		def prompt_input(prompt, add_history: false)
			if $stdout.tty?
				return Reline.readline(prompt, add_history)
			end
			print prompt
			line = $stdin.gets
			# End the prompt line now that input has been read.
			puts
			return line.nil? ? nil : line.chomp
		end

		# Query the player for a command, match it against the command index,
		# and dispatch the first matching command.
		#
		# Output: :eof when input reached EOF, otherwise the dispatched
		# command's return value (or nil when nothing matched).
		# Side effects: reads a line via prompt_input (RULING H4), prints a
		# blank line before the prompt, and may print "Invalid Command" or
		# dispatch a command that produces its own output.
		def query
			# Print the blank line separately from the prompt so the prompt stays
			# a single line and no literal "\n" characters appear in the output.
			puts

			# Read Player input.  On interactive TTYs, prompt_input returning nil
			# (reported as :eof to Session#start) is the primary Ctrl-D EOF path
			# (#33); non-TTY pipes pre-check $stdin.eof? before calling query.
			input = self.prompt_input("%s: Command> " % @metadata[:name], add_history: true)
			return :eof if input.nil?

			puts "Input: '%s'" % input if $DEBUG

			# Strip leading/trailing whitespace before matching.
			input = input.strip

			# Match input against command index, stopping at the first match.
			matched = false
			@commands.each do | key, hash |
				puts "Processing command '%s'..." % key.to_s if $DEBUG
				if input.match( hash[:match] )
					puts "  MATCH!!! (%s vs %s)" % [ input, hash[:match].to_s ] if $DEBUG
					self.command( key, hash, input )
					matched = true
					break
				else
					puts "  No match (%s vs %s)" % [ input, hash[:match].to_s ] if $DEBUG
				end
			end

			self.message "Invalid Command" unless matched
		end

		# Process a matched Player command.
		#
		# Inputs:
		#   command => the command symbol that matched
		#   hash    => the command table entry for that symbol
		#   input   => the full, stripped input line
		# Output: the dispatched command's return value.
		def command( command, hash, input )

			case hash[:type]
			# Process Extended Commands
			when :extended
				case command
				# Move Command
				when :move
					# Remove the matched keyword, leaving the target name.
					target = input.sub(hash[:match], '').strip

					if target.empty?
						self.message "Move where?"
						return false
					end

					puts "Moving to Area '%s'" % target if $DEBUG

					# Resolve the target: a connected non-source Area name
					# routes directly with no menu (Q4), while a connected
					# Gate name traverses the Gate itself (destination nil,
					# which prompts the >2-area menu when needed).
					resolved = self.location.resolve_move_target( target )

					if resolved
						gate, destination = resolved
						return self.move( gate, destination: destination )
					else
						self.message "Area '%s' not accessible from here." % target
						return false
					end
				# :say, :look, and :inventory are intentionally no-ops today (#15
				# is out of scope).  Matching them and doing nothing is the
				# unchanged behavior, now reachable because of the word-boundary
				# regex fix.
				when :say, :look, :inventory
					return true
				end
			# Process Custom Commands
			when :custom
				# TODO: Design and build custom command (macros) system for Players to register their own
			end
		end

		# TODO: Player command to register/delete custom commands from index

	end
end