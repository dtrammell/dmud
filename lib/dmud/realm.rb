###
# Class: Realm
#
# A Realm object is the root container for a world (issue #32, Milestone 1):
# it owns Regions (and through them Areas), the frozen rules of play, the
# setting_schema that bounds Region and Area tier settings, the Realm's
# unique default starting Area, and the flavor message shown when a linked
# Gate is not traversable.
###

module DMUD

	class Realm < DMUDObject
		attr_reader   :rules, :setting_schema, :regions, :default_start_area
		attr_accessor :metadata, :blocked_gate_message

		# Initialization
		#
		# Inputs:
		#   name                 => String display name (default 'New Realm')
		#   description          => String (default '')
		#   rules                => Hash of arbitrary gameplay rules; deep-frozen
		#   setting_schema       => Hash of Symbol => setting definition; each
		#                          definition declares { type:, default:,
		#                          range:, in:, area_override: }; validated
		#                          then deep-frozen
		#   blocked_gate_message => String flavor message emitted when a
		#                          traveler attempts a non-traversable Gate
		#                          linked to an Area of this Realm
		#
		# Output: returns a new Realm.
		# Side effects: deep-freezes rules and setting_schema, including
		# every nested Hash/Array and each :in collection.
		# Raises: ArgumentError when any setting_schema definition is invalid
		# (see Realm.validate_schema!).
		#
		# WHY deep-freeze in place rather than dup: the schema is the Realm's
		# contract with its Regions and Areas.  Freezing the caller's own
		# hashes means any post-construction mutation attempt — whether
		# through the Realm or through the caller's retained reference —
		# raises immediately instead of silently diverging (Q6,
		# TC-1697-010/011).
		def initialize(
			name: 'New Realm',
			description: '',
			rules: {},
			setting_schema: {},
			blocked_gate_message: 'A mysterious barrier prevents you from passing.'
		)
			super()

			# Instance Variables
			@metadata = {
				:name        => name,
				:description => description
			}
			@blocked_gate_message = blocked_gate_message
			@rules         = self.class.deep_freeze(rules)
			@setting_schema = self.class.validate_schema!(setting_schema)
			@regions           = []
			@default_start_area = nil
		end

		# Register a Region with this Realm.
		#
		# Inputs: region => DMUD::Region (required positional).
		# Output: true.  Re-adding an already-registered Region is an
		# idempotent no-op, never a duplicate entry.
		# Raises: ArgumentError when region is not a DMUD::Region or
		# belongs to a different Realm.
		#
		# WHY deduplicate: Region#initialize auto-registers with its Realm,
		# so explicit world-script calls must not double-register
		# (Step 2 Design §2, TC-1697-028).
		def add_region(region)
			raise ArgumentError, 'add_region requires a DMUD::Region' unless region.is_a?(DMUD::Region)
			raise ArgumentError, 'Region belongs to a different Realm' unless region.realm.equal?(self)
			@regions << region unless @regions.include?(region)
			return true
		end

		# Record this Realm's unique default starting Area.
		#
		# Inputs: area => DMUD::Area constructed with default_start: true.
		# Output: true.
		# Raises: ArgumentError when this Realm already has a default
		# starting Area — at most ONE per Realm (Q3) — or when area is not
		# a DMUD::Area.  On rejection the existing registration stays intact.
		#
		# WHY called from Area#initialize BEFORE Region registration: a
		# rejected second spawn Area must not linger in any Region's area
		# list (TC-1697-060).
		def register_default_start_area(area)
			raise ArgumentError, 'register_default_start_area requires a DMUD::Area' unless area.is_a?(DMUD::Area)
			if @default_start_area
				raise ArgumentError, "Realm '%s' already has a default starting Area ('%s')" % [
					@metadata[:name],
					@default_start_area.metadata[:name]
				]
			end
			@default_start_area = area
			return true
		end

		# Validate one setting value against this Realm's schema.
		#
		# Inputs:
		#   key   => Symbol setting key
		#   value => candidate value
		# Output: true when the value is acceptable.
		# Raises: ArgumentError on an unknown key, a type mismatch, or an
		# out-of-:range / out-of-:in value.
		#
		# WHY nil-tolerant bounds: an entry may explicitly declare `range: nil`
		# or `in: nil` to mean "no bound" (Step 2 Design §2), so a present-but-nil
		# bound must be skipped rather than NoMethodError'd.
		#
		# Shared by Region and Area so every tier validates against the same
		# frozen schema (Q6, Step 2 Design §2).
		def validate_setting_value!(key, value)
			entry = @setting_schema[key]
			raise ArgumentError, "Unknown setting '%s'" % key.inspect unless entry
			type = entry[:type]
			unless self.class.setting_value_matches_type?(type, value)
				raise ArgumentError, "Setting '%s' expects a %s value (got %s)" % [
					key, type.inspect, value.class
				]
			end
			if entry.key?(:range) && !entry[:range].nil? && !entry[:range].cover?(value)
				raise ArgumentError, "Setting '%s' value is outside its :range" % key
			end
			if entry.key?(:in) && !entry[:in].nil?
				# WHY is_a?(Enumerable) and not respond_to?(:include?): String answers
				# include? with substring semantics without being Enumerable, so a
				# non-Enumerable :in like 'abc' must be rejected outright
					# (TC-1697-012).
				unless entry[:in].is_a?(Enumerable)
					raise ArgumentError, ":in for '%s' must be an Enumerable set" % key
				end
				unless entry[:in].include?(value)
					raise ArgumentError, "Setting '%s' value is not in its :in set" % key
				end
			end
			return true
		end

		# --- Class-level schema helpers, shared with Region and Area ---

		# Whether a schema :type declaration is one of the supported forms:
		# a Ruby Class or Module (Numeric, Integer, Symbol, String, ...) or
		# the special :boolean marker for true/false.
		#
		# Inputs: type => the declared :type value from a schema entry.
		# Output: true when the type can be validated against, false when a
		# schema entry carrying it must be rejected as invalid.
		def self.valid_setting_type?(type)
			return true if type == :boolean
			return true if type.is_a?(Class) || type.is_a?(Module)
			return false
		end

		# Whether a concrete value satisfies a schema :type declaration.
		#
		# Inputs:
		#   type  => the declared :type value (a Class, Module, or :boolean)
		#   value => the candidate setting value
		# Output: true when the value conforms; :boolean accepts ONLY true
		# or false (never truthy stand-ins), and Class/Module types use
		# is_a? (so Integer rejects Rational/Float even though both are
		# Numeric).
		def self.setting_value_matches_type?(type, value)
			if type == :boolean
				return value == true || value == false
			end
			return value.is_a?(type)
		end

		# Validate an entire setting_schema and return it deep-frozen.
		#
		# Inputs: schema => Hash of Symbol => definition Hash.  A definition
		# may explicitly declare `range: nil` / `in: nil` for "no bound"
		# (Step 2 Design §2).
		# Output: the validated schema, deep-frozen.
		# Raises: ArgumentError on any malformed definition — a non-Symbol
		# key, a non-Hash entry, a missing :type or :default, an invalid
		# :type, a default that fails its own type/:range/:in checks, a
		# non-Range :range, a non-Enumerable :in, or a non-boolean
		# :area_override (Step 2 Design §2, TC-1697-012).
		def self.validate_schema!(schema)
			raise ArgumentError, 'setting_schema must be a Hash' unless schema.is_a?(Hash)
			schema.each do |key, entry|
				raise ArgumentError, "setting_schema key %s must be a Symbol" % key.inspect unless key.is_a?(Symbol)
				raise ArgumentError, "setting_schema entry '%s' must be a Hash" % key unless entry.is_a?(Hash)
				raise ArgumentError, "setting_schema entry '%s' is missing :type" % key unless entry.key?(:type)
				raise ArgumentError, "setting_schema entry '%s' is missing :default" % key unless entry.key?(:default)
				type = entry[:type]
				unless valid_setting_type?(type)
					raise ArgumentError, "setting_schema entry '%s' has an invalid :type (%s)" % [key, type.inspect]
				end
				default = entry[:default]
				unless setting_value_matches_type?(type, default)
					raise ArgumentError, "Default for '%s' fails its own :type" % key
				end
				# WHY nil-tolerant: `range: nil` / `in: nil` mean "no bound".
				if entry.key?(:range) && !entry[:range].nil?
					raise ArgumentError, ":range for '%s' must be a Range" % key unless entry[:range].is_a?(Range)
					raise ArgumentError, "Default for '%s' is outside :range" % key unless entry[:range].cover?(default)
				end
				if entry.key?(:in) && !entry[:in].nil?
					# WHY is_a?(Enumerable) and not respond_to?(:include?): String
					# answers include? with substring semantics without being
					# Enumerable, so a non-Enumerable :in like 'abc' must be
					# rejected outright (TC-1697-012).
					raise ArgumentError, ":in for '%s' must be an Enumerable set" % key unless entry[:in].is_a?(Enumerable)
					raise ArgumentError, "Default for '%s' is not in :in" % key unless entry[:in].include?(default)
				end
				if entry.key?(:area_override)
					override = entry[:area_override]
					unless override == true || override == false
						raise ArgumentError, ":area_override for '%s' must be true or false" % key
					end
				end
			end
			return deep_freeze(schema)
		end

		# Recursively freeze a data structure used as frozen-by-contract
		# state (rules, setting_schema, tier settings copies).
		#
		# Inputs: object => Hash, Array, or scalar to freeze.
		# Output: the same object, frozen (and all nested containers frozen).
		#
		# WHY freeze in place rather than dup: freezing the caller's own
		# hashes means post-construction mutation attempts raise FrozenError
		# immediately instead of silently diverging from Realm state
		# (TC-1697-011).
		def self.deep_freeze(object)
			case object
			when Hash
				object.each_value { |value| deep_freeze(value) }
			when Array
				object.each { |value| deep_freeze(value) }
			end
			return object.freeze
		end
	end
end