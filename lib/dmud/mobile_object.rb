###
# Class MobileObject
#
# This is the root class for all mobile game objects, such as players, other characters,
# items, etc.  Basically, anything that is not an Area or a Gate.  Objects may or may not
# be able to move around.  Objects may or may not be able to be acquired by other objects
# and carried around.
###

module DMUD

	class MobileObject < DMUDObject
		attr_accessor :metadata, :location, :movable, :carryable

		# Initialization
		#
		# Inputs:
		#   name        => String display name (REQUIRED keyword)
		#   location    => DMUD::Area the object starts in (REQUIRED keyword)
		#   description => String (default '')
		#   movable     => whether the object can move (default true, #17)
		#   carryable   => whether the object can be carried (default true)
		#
		# Output: returns a new MobileObject.
		# Side effects: registers self into location.contents exactly once,
		# silently — no room description is printed; Area#enter handles
		# display when a Session places a traveler (TC-1697-049).
		# Raises: ArgumentError when location is not a DMUD::Area
		# (TC-1697-046) or for positional/unknown arguments (Q1).
		#
		# WHY register directly instead of via Area#enter: constructors must
		# be silent — enter would deliver the room description to this
		# object, spamming every construction site.
		def initialize(name:, location:, description: '', movable: true, carryable: true)
			super()
			raise ArgumentError, 'location must be a DMUD::Area' unless location.is_a?(DMUD::Area)

			# Instance Variables
			@metadata = {
				:name        => name,
				:description => description
			}
			@movable    = movable
			@carryable  = carryable
			@location   = location
			@location.contents << self unless @location.contents.include?(self)
		end

		# Incoming message processor for messages received by the MobileObject.
		# The base class is a silent no-op; Player overrides it to render.
		#
		# Inputs: message => String delivered to the object.
		# Output: nil.
		def message(message)
		end

		# Move the MobileObject through a Gate.
		#
		# Inputs:
		#   gate        => DMUD::Gate (required positional)
		#   destination => optional explicit target DMUD::Area (keyword)
		# Output: true on a committed traversal, false on any refusal.
		# Side effects: delegates the full atomic pre-flight traversal to
		# Gate#enter, which commits the contents transfer only after every
		# check passes (Step 2 Design §3).
		# Raises: ArgumentError when gate is not a DMUD::Gate.
		#
		# WHY the movable check lives here as well as in Gate#enter: move()
		# refuses before touching the Gate at all, so Gate subclass hooks
		# never fire for a rooted traveler (TC-1697-077).
		def move(gate, destination: nil)
			raise ArgumentError, 'move requires a DMUD::Gate' unless gate.is_a?(DMUD::Gate)
			unless @movable
				self.message "You find yourself unable to move."
				return false
			end
			return gate.enter(self, destination: destination)
		end
	end

	###
	# Specialized Mobile Objects
	###

	# NPC MobileObject — not carryable by default (#17).
	class NPC < MobileObject
		# Initialization
		#
		# Forwards the strict keyword arguments to MobileObject, then applies
		# the NPC default: carryable: false (unless explicitly overridden).
		def initialize(name:, location:, description: '', movable: true, carryable: false)
			super(name: name, location: location, description: description, movable: movable, carryable: carryable)
		end
	end

	# Monster Object MobileObject — not carryable by default (#17).
	class MOB < MobileObject
		# Initialization
		#
		# Forwards the strict keyword arguments to MobileObject, then applies
		# the MOB default: carryable: false (unless explicitly overridden).
		def initialize(name:, location:, description: '', movable: true, carryable: false)
			super(name: name, location: location, description: description, movable: movable, carryable: carryable)
		end
	end

	# Carryable Item — carryable by default (#17).
	class Item < MobileObject
		# Initialization
		#
		# Forwards the strict keyword arguments to MobileObject, then applies
		# the Item default: carryable: true (unless explicitly overridden).
		def initialize(name:, location:, description: '', movable: true, carryable: true)
			super(name: name, location: location, description: description, movable: movable, carryable: carryable)
		end
	end
end