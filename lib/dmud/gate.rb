###
# Class: Gate
#
# A Gate is an entrance, exit, or both, to an Area.  A Gate allows players or other objects
# to enter or exit an Area by interacting with it.  Gates can be locked or unlocked, or have
# other prerequisites to being able to use them.  A Gate will link one or more Areas, and
# Areas that share a Gate must all belong to the same Realm (issue #32, Q2).
#
# Milestone 1 (issue #32): Gates are STATELESS during traversal (#12) — no
# @object, @source_area, or @destination_area instance variables are ever
# set — so overlapping or reentrant traversals cannot cross-contaminate.
# Every traversal is a full atomic pre-flight followed by a single commit
# (#14), and each endpoint carries its own visible/enterable flags (#13).
###

module DMUD

	class Gate < DMUDObject
		attr_reader   :metadata, :areas
		# WHY accessors rather than constructor-only state: visible,
		# traversable, and locked are runtime-mutable gameplay flags (#17).
		attr_accessor :visible, :traversable, :locked

		# Initialization
		#
		# Inputs:
		#   name        => String display name (default 'New Gate')
		#   description => String (default '')
		#   visible     => endpoint listing default (default true)
		#   traversable => whether the Gate may be traversed at all
		#   locked      => whether the Gate is locked (default false)
		#
		# Output: returns a new Gate.
		# Raises: ArgumentError for unknown keywords (Q1; the legacy
		# game_entrance keyword is gone, #13/TC-1697-058).
		def initialize(
			name: 'New Gate',
			description: '',
			visible: true,
			traversable: true,
			locked: false
		)
			super()

			# Instance Variables
			@metadata = {
				:name        => name,
				:description => description
			}
			@visible     = visible
			@traversable = traversable
			@locked      = locked
			@areas       = []
		end

		# Link an Area to this Gate with per-endpoint flags.
		#
		# Inputs:
		#   area      => DMUD::Area (required positional)
		#   visible   => whether this endpoint appears in Exits: listings
		#   enterable => whether travelers may move INTO this endpoint
		# Output: true.
		# Raises: ArgumentError when area is not a DMUD::Area or belongs to a
		# different Realm than an already-linked Area.
		#
		# WHY check every existing endpoint's Realm first: a cross-Realm link
		# must be rejected with zero mutation on either side (Q2,
		# TC-1697-032/033).
		def add_area(area, visible: true, enterable: true)
			raise ArgumentError, 'add_area requires a DMUD::Area' unless area.is_a?(DMUD::Area)
			@areas.each do | entry |
				unless entry[:object].realm.equal?(area.realm)
					raise ArgumentError, 'Gates may not link Areas from different Realms'
				end
			end
			@areas << {
				:object    => area,
				:visible    => visible,
				:enterable  => enterable
			}
			return true
		end

		# Traverse this Gate from the traveling object's current Area.
		#
		# STATELESS (#12): every bit of traversal state below is a method
		# local; no per-traversal instance variable is ever set before,
		# during, or after the call, so concurrent travelers through the
		# same Gate cannot interfere.
		#
		# Inputs:
		#   object      => the traveling DMUD::MobileObject (required positional)
		#   destination => optional explicit target DMUD::Area (e.g. the
		#                 player typed `move <area name>`)
		# Output: true on a committed traversal, false on any refusal.
		# Side effects: on success removes the object from the source Area's
		# contents, enters it into the destination Area (which delivers the
		# destination description), and emits the traversal lines.
		#
		# WHY the entire pre-flight runs before source_area.contents.delete:
		# a failed move must leave the traveler exactly where it was, with
		# no clear-screen and no step-through output (#14, TC-1697-080).
		def enter(object, destination: nil)
			# Pre-flight 1: the traveler must be movable at all (#17).
			unless object.movable
				object.message "You find yourself unable to move."
				return false
			end

			# Pre-flight 2: a Gate with no Areas configured has nowhere to go.
			# WHY this runs before the linked-source check: with zero Areas the
			# linked check would refuse first and dead-code the 0-area branch —
			# the emptiness refusal is the truer message (Step 2 Design §3
			# step 3, TC-1697-078).
			if @areas.count < 1
				object.message "This Gate has no connected Areas."
				return false
			end

			# Pre-flight 3: the traveler's current Area must be linked to this
			# Gate.  A bad link is a refusal, never an unhandled exception
			# raised mid-gameplay (#14, TC-1697-079).
			source_area = object.location
			linked = source_area && @areas.any? { |entry| entry[:object].equal?(source_area) }
			unless linked
				object.message "You are not on a side of this Gate that you can traverse."
				return false
			end

			# Pre-flight 4: Realm flavor message when the Gate cannot be
			# traversed, then the lock message.  WHY traversable is checked
			# before locked: the blocked-gate flavor belongs to the blocked
			# passage itself, so it wins when both flags are set (Step 2
			# Design §3 step 4, TC-1697-075).
			unless @traversable
				object.message "%s" % source_area.realm.blocked_gate_message
				return false
			end
			if @locked
				object.message "The %s is locked." % @metadata[:name]
				return false
			end

			# Pre-flight 5: resolve the destination Area by Gate arity.
			destination_area = nil
			case @areas.count
			when 1
				# Loop Gate: the only endpoint is the source Area itself, and
				# even a loop must be enterable to traverse (Step 2 Design §3
				# step 5, TC-1697-082).
				unless @areas[0][:enterable]
					object.message "The passage cannot be entered from this side."
					return false
				end
				destination_area = source_area
			else
				if destination
					# Explicit destination (`move <area name>`): must be a
					# connected non-source endpoint that is enterable (Q4,
					# TC-1697-095).
					entry = @areas.find do | e |
						e[:object].equal?(destination) && !e[:object].equal?(source_area)
					end
					if entry.nil? || !entry[:enterable]
						object.message "That destination is not enterable from here."
						return false
					end
					destination_area = entry[:object]
				elsif @areas.count == 2
					# Two Areas: the destination is the non-source endpoint,
					# which must be enterable from this side (TC-1697-066/067).
					entry = @areas.find { | e | !e[:object].equal?(source_area) }
					if entry.nil? || !entry[:enterable]
						object.message "The passage cannot be entered from this side."
						return false
					end
					destination_area = entry[:object]
				else
					# More than two Areas and no explicit destination: an
					# interactive numbered menu for Players; non-Player
					# MobileObjects refuse cleanly without reading stdin (Q4,
					# TC-1697-093).
					destination_area = self.choose_interactive_destination(object, source_area)
					return false unless destination_area
				end
			end

			# Traversal output sequence (issue #21 RULING #7 / Step 2 Design
			# §3 step 6).  The screen is cleared at the start of traversal so
			# gate messages are not wiped by the upcoming Area#describe call.
			object.message "\033[2J\033[H"

			# Do anything related to ingress here.
			object.message "You have entered the '%s' Gate [%s]" % [ @metadata[:name], self.connection_label ] if $DEBUG

			# Do anything that happens while inside the gate (subclass hook).
			# The hook receives the traversal context as ARGUMENTS (#12);
			# an explicit false aborts the traversal in place, before any
			# movement and before the step-through line (TC-1697-055).
			result = self.gate_specific(object, source_area: source_area, destination_area: destination_area)
			if result == false
				return false
			end

			# One-area loop flavor text prints after gate_specific and before
			# the step-through line (unchanged ordering).
			object.message "This Gate seems to only return to the Area you're leaving..." if @areas.count == 1

			# Non-debug traversal line that always prints.
			object.message "You step through the %s." % @metadata[:name]

			# Do anything related to egress here.
			object.message "You have exited the '%s' Gate [%s]" % [ @metadata[:name], self.connection_label ] if $DEBUG

			# Commit the move: only now, after every check has passed, is the
			# traveler removed from the source Area and entered into the
			# destination Area (atomic pre-flight, #14).
			source_area.contents.delete(object)
			destination_area.enter(object)

			return true
		end

		# Resolve a >2-area destination interactively for a Player, or
		# refuse cleanly for non-Player MobileObjects.
		#
		# Inputs:
		#   object     => the traveling MobileObject
		#   source_area => the Area being left
		# Output: the chosen DMUD::Area, or nil when refused/cancelled.
		# Side effects: emits the numbered menu via object.message and reads
		# the choice through Player#prompt_input — never $stdin directly —
		# so Minitest can stub the single input seam deterministically
		# (RULING H4, TC-1697-087..091).
		#
		# WHY filter to visible && enterable: the menu must only offer real
		# choices; hidden or one-way endpoints are never selectable (Q4,
		# RULING H3).
		def choose_interactive_destination(object, source_area)
			candidates = @areas.select do | entry |
				!entry[:object].equal?(source_area) && entry[:visible] && entry[:enterable]
			end
			if candidates.empty?
				object.message "There are no passages you can take from here."
				return nil
			end
			unless object.is_a?(DMUD::Player)
				# Non-Player MobileObjects have no console to answer a menu,
				# so they refuse without reading stdin (Q4, TC-1697-093).
				object.message "It cannot choose a destination on its own."
				return nil
			end
			# WHY String.new: the menu is mutated with << below, and under
			# Ruby's chilled-string literals a bare literal would emit
			# "literal string will be frozen in the future" warnings under -w
			# (same discipline as Area#describe's buffer).
			menu = String.new("Choose a destination:\n")
			candidates.each_with_index do | entry, index |
				menu << "  %d) %s\n" % [ index + 1, entry[:object].metadata[:name] ]
			end
			object.message menu

			choice = object.prompt_input("Destination (0 to cancel): ", add_history: false)
			# nil (EOF), blank, non-numeric, out-of-range, and 0 all cancel
			# cleanly in place (TC-1697-089..091).
			selection = nil
			if choice.respond_to?(:strip)
				text = choice.strip
				if text.match?(/\A\d+\z/)
					number = text.to_i
					selection = candidates[number - 1] if number >= 1 && number <= candidates.count
				end
			end
			unless selection
				object.message "You decide to stay where you are."
				return nil
			end
			return selection[:object]
		end

		# Specific Gate actions that happen while traversing the gate.
		# Subclasses override this to add custom behavior (locks, tolls,
		# flavor).
		#
		# Inputs:
		#   object           => the traveling MobileObject
		#   source_area      => the Area being left
		#   destination_area => the Area being entered
		# Output: nil (or anything non-false) to allow the traversal;
		# explicitly false to abort the traversal in place before any
		# movement occurs.
		#
		# WHY arguments instead of instance variables: statelessness
		# (#12) plus a testable seam — the old signature read a stale
		# per-traversal ivar that broke reentrancy (TC-1697-052/054).
		def gate_specific(object, source_area: nil, destination_area: nil)
		end

		# Return a short, human-readable label describing this Gate's connected
		# Areas.
		#
		# Formats (per issue #21, RULING #4):
		#   two visible sides:  "Foyer <> Grand Hall"
		#   hidden side:        "Foyer <> Secret Room (hidden)"
		#   one-area loop:      "Foyer (loop)"
		#   zero areas:         "(no areas)"
		# Area order follows @areas insertion order.
		def connection_label
			return '(no areas)' if @areas.empty?
			return "%s (loop)" % @areas[0][:object].metadata[:name] if @areas.count == 1

			@areas.map do | entry |
				# Duplicate the name so appending "(hidden)" does not mutate the
				# Area's actual display name.
				label = entry[:object].metadata[:name].dup
				label << ' (hidden)' unless entry[:visible]
				label
			end.join(' <> ')
		end

		# Return a short display string for the Gate.
		def to_s
			"%s [%s]" % [ @metadata[:name], self.connection_label ]
		end

		# Return a detailed inspection string for the Gate.  The class
		# prefix is namespaced under module DMUD (Q5, TC-1697-069).
		def inspect
			"#<DMUD::Gate id=%s name=%s connections=%s>" % [ @id, @metadata[:name], self.connection_label ]
		end
	end
end