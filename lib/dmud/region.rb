###
# Class: Region
#
# A Region object is a container for Areas.  Regions logically segregate groups of Areas
# for various organizational purposes.  A Region always belongs to exactly one Realm and
# can carry tier settings bounded by that Realm's setting_schema (issue #32, Milestone 1).
###

module DMUD

	class Region < DMUDObject
		attr_reader   :realm, :areas, :settings
		attr_accessor :metadata

		# Initialization
		#
		# Inputs:
		#   name        => String display name (default 'New Region')
		#   realm       => DMUD::Realm that owns this Region (REQUIRED keyword)
		#   description => String (default '')
		#   settings    => Hash of Symbol => value; every pair is validated
		#                 against the Realm's setting_schema before anything
		#                 registers
		#
		# Output: returns a new Region.
		# Side effects: registers self with the Realm (idempotently) and
		# stores a frozen copy of the validated settings.
		# Raises: ArgumentError when realm is not a DMUD::Realm or when any
		# initial setting key/value fails schema validation (Q2, Q6,
		# TC-1697-025).
		#
		# WHY require the Realm up front: every Area transitively guarantees
		# a non-nil .realm through its Region (Q2), and the Realm is where
		# the frozen setting_schema lives.
		def initialize(
			name: 'New Region',
			realm:,
			description: '',
			settings: {}
		)
			super()

			raise ArgumentError, 'Region requires a DMUD::Realm (realm:)' unless realm.is_a?(DMUD::Realm)
			@realm = realm

			# Instance Variables
			@metadata = {
				:name        => name,
				:description => description
			}
			@areas = []

			# Validate every initial setting BEFORE registration so a
			# rejected Region never attaches to the Realm.
			raise ArgumentError, 'settings must be a Hash' unless settings.is_a?(Hash)
			settings.each do |key, value|
				@realm.validate_setting_value!(key, value)
			end
			# WHY dup before freezing: the Region keeps its own frozen copy so
			# the world script's local hash stays mutable while the stored
			# settings can never bypass validation (TC-1697-024).
			@settings = DMUD::Realm.deep_freeze(settings.dup)

			@realm.add_region(self)
		end

		# Register an Area with this Region.
		#
		# Inputs: area => DMUD::Area (required positional).
		# Output: true.  Re-adding an already-registered Area is an
		# idempotent no-op, never a duplicate entry.
		# Raises: ArgumentError when area is not a DMUD::Area or belongs to
		# a different Region.
		#
		# WHY deduplicate: Area#initialize auto-registers, so explicit
		# world-script calls must not double-register (Step 2 Design §2,
		# TC-1697-029).
		def add_area(area)
			raise ArgumentError, 'add_area requires a DMUD::Area' unless area.is_a?(DMUD::Area)
			raise ArgumentError, 'Area belongs to a different Region' unless area.region.equal?(self)
			@areas << area unless @areas.include?(area)
			return true
		end

		# Set or override one tier setting at runtime.
		#
		# Inputs:
		#   key   => Symbol setting key
		#   value => schema-conforming value
		# Output: true.
		# Side effects: replaces the frozen settings hash with a new frozen
		# copy containing the pair.
		# Raises: ArgumentError on an unknown key, type mismatch, or an
		# out-of-bounds value; prior settings remain untouched on failure
		# (TC-1697-022).
		def set_setting(key, value)
			@realm.validate_setting_value!(key, value)
			@settings = DMUD::Realm.deep_freeze(@settings.merge(key => value))
			return true
		end

		# Resolve one tier setting for this Region: Region override first,
		# then the Realm schema's default.
		#
		# Inputs: key => Symbol setting key.
		# Output: the effective value.
		# Raises: ArgumentError on an unknown key (TC-1697-023).
		#
		# WHY Hash#key? instead of a truthiness lookup: a :boolean override
		# of false must not be shadowed by a truthy Realm default
		# (TC-1697-019).
		def effective_setting(key)
			raise ArgumentError, "Unknown setting '%s'" % key.inspect unless @realm.setting_schema.key?(key)
			return @settings[key] if @settings.key?(key)
			return @realm.setting_schema[key][:default]
		end
	end
end