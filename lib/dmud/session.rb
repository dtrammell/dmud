###
# Class: Session
#
# This is the game session object.  The Session object interacts with the game for a single
# Player object.
#
# Milestone 1 (issue #32): Session resolves its starting Area from
# start_location: -> realm.default_start_area -> player.location, places the
# player cleanly via Area#enter (no stale registrations), and only runs the
# blocking start loop when autostart: true.
###

module DMUD

	class Session < DMUDObject
		attr_reader   :id, :player
		attr_accessor :metadata

		# Initialization
		#
		# Inputs:
		#   player         => DMUD::Player (REQUIRED keyword)
		#   start_location => optional DMUD::Area that overrides every other
		#                     start resolution
		#   realm          => optional DMUD::Realm whose default_start_area
		#                     is used when start_location is not given
		#   name           => String session display name
		#   autostart      => whether to run the blocking #start loop now
		#                     (default true)
		#
		# Output: returns a new Session.
		# Side effects: resolves the starting Area (explicit start_location,
		# else the Realm's default-start Area, else the player's current
		# location), removes any stale registration from a previous Area,
		# and enters the player into the starting Area — which delivers the
		# initial Area description exactly once (TC-1697-062..064).
		# Raises: ArgumentError when player is not a DMUD::Player (Q1,
		# TC-1697-047).
		def initialize(player:, start_location: nil, realm: nil, name: 'My Session', autostart: true)
			super()

			raise ArgumentError, 'Session requires a DMUD::Player (player:)' unless player.is_a?(DMUD::Player)

			# Instance Variables
			@metadata = {
				:name    => name,
				:updated => Time.now,
				:saved   => nil
			}
			@player = player

			# Resolve the starting Area: explicit start_location wins, then
			# the Realm's default-start Area, then wherever the player
			# already is (Step 2 Design §2).
			start_area = start_location
			start_area ||= realm.default_start_area if realm
			start_area ||= player.location

			if start_area
				# WHY remove the stale registration first: relocating the
				# player must not leave a duplicate behind in the previous
				# Area's contents (TC-1697-062).
				previous = player.location
				if previous && !previous.equal?(start_area)
					previous.contents.delete(player)
				end
				# Area#enter is idempotent on membership, so re-entering the
				# Area the player already stands in is safe (TC-1697-064).
				start_area.enter(player)
			end

			self.start if autostart
		end

		# Main game loop.  Prints the current area's visible exits, prompts
		# the player for a command, and repeats.  EOF (Ctrl-D) and Interrupt
		# (Ctrl-C) both exit cleanly with status 0 after printing a goodbye.
		#
		# Output: returns nil after a clean EOF exit.
		# Side effects: loops reading player input until EOF or SIGINT.
		def start
			loop do
				# List Known Gates.  RULING H3: visible: is honored literally —
				# a visible-but-unenterable endpoint (e.g. a drop chute) is
				# still listed even though moving into it will refuse, while
				# visible: false endpoints (like the one-way Game Lobby side
				# of the Front Door) are omitted entirely.
				#
				# WHY String.new: the message is mutated with << below, and under
				# Ruby's chilled-string literals a bare literal would emit
				# "literal string will be frozen in the future" warnings under -w.
				message = String.new("Exits:\n")
				@player.location.gates.each do | gate |
					gate.areas.each do | area |
						if area[:visible]
							message << "  > %s\n" % area[:object].metadata[:name] if area[:object] != @player.location
						end
					end
				end
				@player.message( message )

				# If stdin is a NON-TTY pipe that has reached EOF, do not draw
				# another prompt; exit cleanly before the read.
				#
				# WHY the !$stdin.tty? guard (issue #33, SE #1697 Step 5 fix loop 3):
				# IO#eof? on a real terminal device BLOCKS waiting for a byte
				# before reporting anything, which hung the interactive game at
				# the top of every turn — the prompt never drew.  Buffered pipes
				# report EOF immediately, so the EOF check only belongs there;
				# on a TTY the prompt must draw first, and interactive Ctrl-D is
				# handled through the :eof result of #query below.
				if !$stdin.tty? && $stdin.eof?
					exit_cleanly( reason: "EOF (end of input)" )
					return
				end

				# Get Player Input and Process it.  On a TTY the prompt draws
				# immediately inside query; an interactive Ctrl-D inside
				# Reline.readline makes it return nil, which query reports as
				# :eof — exit cleanly with status 0 (issue #33).
				query_result = @player.query
				if query_result == :eof
					exit_cleanly( reason: "EOF (end of input)" )
					return
				end

				sleep 1
			end
		rescue Interrupt => e
			exit_cleanly( exception: e )
		end

		private

		# Print a goodbye and exit with status 0.  When $DEBUG is on, also print
		# the exit reason, a backtrace, and the current session/player state.
		#
		# Inputs:
		#   reason    => optional String describing why the session is ending
		#                (used for EOF, which has no exception object)
		#   exception => optional Exception object (used for Interrupt/Ctrl-C)
		# Side effects: ends the process with exit status 0.
		def exit_cleanly( reason: nil, exception: nil )
			if $DEBUG
				if reason
					puts reason
					puts caller
				end

				if exception
					puts "%s: %s" % [ exception.class, exception.message ]
					puts exception.backtrace
				end

				puts "Session: %s" % @metadata[:name]
				puts "Player:  %s" % @player.metadata[:name]
				puts "Location: %s" % @player.location.metadata[:name]
			end

			puts "Farewell, %s." % @player.metadata[:name]
			exit 0
		end
	end
end