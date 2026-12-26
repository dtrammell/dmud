###
# Root Distributed Multi-User Dungeon (DMUD) Object Class
#
# This root class mostly contains default values for variables common to all DMUD objects,
# as well as utility methods related to the object instances themselves (export/import,
# integrity validation, etc.).
###

require 'securerandom'

module DMUD

	# Root class for every DMUD engine object.  Its only contract is a fresh
	# random UUID per instance.
	class DMUDObject
		attr_reader :id

		# Initialization
		#
		# Inputs: none.  Any positional or keyword argument raises
		# ArgumentError, which keeps every subclass's strict keyword-only
		# constructor honest (issue #11, Q1, TC-1697-048).
		#
		# Output: returns a new DMUDObject.
		# Side effects: draws one UUID from SecureRandom.
		def initialize
			@id = SecureRandom.uuid
		end
	end
end