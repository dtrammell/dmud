###
# Class: Area
#
# The Area object.  This object represents a distinct area that can be described in the game,
# such as a room in a castle, an open field, a forest grove, etc.  Areas have gates (or exits
# in MUD nomenclature) which provide an entrance, exit, or both, to the area.  Areas may have
# unique commands relative to the area.  Areas can contain other objects, including players.
#
# Milestone 1 (issue #32): every Area belongs to a Region (and through it a Realm),
# supports tier settings bounded by the Realm's setting_schema, may be the Realm's
# unique default starting Area, and links Gates per-endpoint with visible/enterable
# flags.  The legacy @proximity ivar is gone (#17).
###

module DMUD

	class Area < DMUDObject
		attr_accessor :metadata, :gates, :contents
		attr_reader     :region, :settings, :default_start

		# Initialization
		#
		# Inputs:
		#   name          => String display name (default 'New Area')
		#   region        => DMUD::Region that owns this Area (REQUIRED keyword)
		#   description   => String (default '')
		#   settings      => Hash of Area-tier setting overrides; every key
		#                   must exist in the Realm schema and be
		#                   area_override: true (Option A tier rules)
		#   default_start => whether new players spawn here (default false;
		#                   at most one default_start Area per Realm, Q3)
		#
		# Output: returns a new Area.
		# Side effects: registers with the Region (idempotently) and, when
		# default_start: true, claims the Realm's default_start_area slot.
		# Raises: ArgumentError when region is not a DMUD::Region, when any
		# setting is unknown / out of bounds / not area-overridable, or when
		# a second default_start Area would be created for the Realm
		# (TC-1697-026, 017, 060).
		def initialize(
			name: 'New Area',
			region:,
			description: '',
			settings: {},
			default_start: false
		)
			super()

			# WHY capture the Region first: every validation and registration
			# below needs the Realm schema, and .region/.realm must be
			# non-nil from here on (Q2).
			raise ArgumentError, 'Area requires a DMUD::Region (region:)' unless region.is_a?(DMUD::Region)
			@region = region

			# Validate settings against the Realm schema BEFORE registering:
			# a rejected Area must not linger in the Region's area list
			# (TC-1697-060 zero-mutation rule).
			raise ArgumentError, 'settings must be a Hash' unless settings.is_a?(Hash)
			settings.each do |key, value|
				@region.realm.validate_setting_value!(key, value)
				# WHY the area_override gate: Option A tier settings only permit
				# Area overrides where the schema explicitly opts in
				# (Step 2 Design §2, TC-1697-017).
				unless @region.realm.setting_schema[key][:area_override] == true
					raise ArgumentError, "Setting '%s' does not allow Area overrides" % key
				end
			end
			@settings = DMUD::Realm.deep_freeze(settings.dup)

			# WHY claim the default-start slot BEFORE region registration: the
			# Realm enforces at most one spawn Area, and a failed claim must
			# leave this Area attached nowhere (Q3, TC-1697-060).
			@default_start = default_start ? true : false
			@region.realm.register_default_start_area(self) if @default_start

			# Instance Variables
			@metadata = {
				:name        => name,
				:description => description
			}
			# NOTE: the legacy @proximity ivar is removed (#17) — proximity is
			# not part of the Milestone 1 Area contract (TC-1697-071).
			@gates    = []
			@contents = []

			@region.add_area(self)

			# DEBUG Output
			if $DEBUG
				puts "Area '%s' (ID:%s) Initialized" % [ @metadata[:name], @id ]
			end
		end

		# The owning Realm (via the Region).  Guaranteed non-nil (Q2).
		def realm
			return @region.realm
		end

		# Predicate form of default_start for readable world scripts.
		def default_start?
			return @default_start
		end

		# Enter the Area: register the object and show it the description.
		#
		# Inputs: object => the MobileObject entering this Area.
		# Output: true.
		# Side effects: sets object.location to self, adds object to
		# @contents exactly once, and delivers this Area's description to
		# the object.
		#
		# WHY idempotent membership: MobileObject#initialize, Session
		# placement, and repeated enter calls can all place the same object;
		# duplicates would corrupt Area#describe listings (Step 2 Design §2,
		# TC-1697-049/050).
		def enter(object)
			# Set the object's location
			object.location = self
			# Add the object to the Area's contents
			@contents << object unless @contents.include?(object)
			# Message the object
			object.message self.describe

			return true
		end

		# Build and return the room description for this Area.
		#
		# Output:
		#   A String containing the location name, optional description, and a
		#   list of objects currently in the area.  Object IDs are only appended
		#   when $DEBUG is on.
		def describe
			# Use String.new so the buffer is mutable even when Ruby treats string
			# literals as frozen by default.
			desc = String.new
			desc << "Location: %s" % @metadata[:name]
			desc << " (ID:%s)" % @id if $DEBUG
			desc << "\n\n" + @metadata[:description] + "\n"
			desc << "\n%s contains:\n" % @metadata[:name] if @contents.count > 0
			@contents.each do | obj |
				desc << "  * %s" % obj.metadata[:name]
				desc << " (ID:%s)" % obj.id if $DEBUG
				desc << "\n"
			end
			desc << "\n"

			return desc
		end

		# Set or override one Area tier setting at runtime.
		#
		# Inputs:
		#   key   => Symbol setting key
		#   value => schema-conforming value
		# Output: true.
		# Side effects: replaces the frozen settings hash with a new frozen
		# copy containing the pair.
		# Raises: ArgumentError on an unknown key, a type/bounds failure, or
		# when the schema entry is not area_override: true; prior settings
		# are untouched on failure (TC-1697-022).
		def set_setting(key, value)
			@region.realm.validate_setting_value!(key, value)
			# Same Option A rule as initialize: Areas may only override the
			# settings that explicitly allow it (Step 2 Design §2).
			unless @region.realm.setting_schema[key][:area_override] == true
				raise ArgumentError, "Setting '%s' does not allow Area overrides" % key
			end
			@settings = DMUD::Realm.deep_freeze(@settings.merge(key => value))
			return true
		end

		# Resolve one tier setting for this Area: Area override -> Region
		# override -> Realm schema default (Step 2 Design §2).
		#
		# Inputs: key => Symbol setting key.
		# Output: the effective value.
		# Raises: ArgumentError on an unknown key (TC-1697-023).
		#
		# WHY Hash#key? instead of a truthiness lookup: a false :boolean Area
		# override must shadow a truthy Region value or Realm default
		# (TC-1697-019).
		def effective_setting(key)
			raise ArgumentError, "Unknown setting '%s'" % key.inspect unless realm.setting_schema.key?(key)
			return @settings[key] if @settings.key?(key)
			return @region.effective_setting(key)
		end

		# Utility: Add a Gate to this Area with per-endpoint flags.
		#
		# Inputs:
		#   gate      => DMUD::Gate (required positional)
		#   visible   => whether this endpoint appears in Exits: listings
		#               (default true)
		#   enterable => whether travelers may move INTO this endpoint
		#               (default true)
		# Output: true.
		# Raises: ArgumentError when gate is not a DMUD::Gate or when the
		# Gate already links an Area from a different Realm.
		#
		# WHY check cross-Realm linkage BEFORE mutating anything: a rejected
		# link must leave both @gates and gate.areas completely untouched
		# (Q2, TC-1697-031).
		def add_gate(gate, visible: true, enterable: true)
			raise ArgumentError, 'add_gate requires a DMUD::Gate' unless gate.is_a?(DMUD::Gate)
			gate.areas.each do | entry |
				unless entry[:object].realm.equal?(self.realm)
					raise ArgumentError, 'Gates may not link Areas from different Realms'
				end
			end

			# Add the gate to the Area's Gates List
			@gates << gate unless @gates.include?(gate)

			# Add the Area to the Gate's Areas List with this endpoint's flags
			gate.add_area(self, visible: visible, enterable: enterable)

			# Success
			return true
		end

		# Utility: resolve a move target by name, case-insensitively, and
		# return just the serving Gate.
		#
		# Inputs: name => String area or gate name as typed by a player.
		# Output: the DMUD::Gate serving the named target, or nil when no
		# connected target matches.
		#
		# Thin wrapper over resolve_move_target for callers that only need
		# the Gate (legacy call sites and tests).
		def gate_lookup(name)
			resolved = self.resolve_move_target(name)
			return resolved[0] if resolved
			return nil
		end

		# Resolve a move target by name into its Gate and destination Area.
		#
		# Inputs: name => String as typed by a player (case-insensitive).
		# Output: an Array [gate, destination_area] where destination_area
		# is nil when the name matched a connected GATE (direct traversal /
		# >2-area menu), or nil entirely when no connected target matches.
		#
		# WHY skip the source Area except on one-area loop Gates: "move
		# <current area name>" must refuse rather than round-trip (#13,
		# TC-1697-068), but a 1-area loop Gate's only endpoint IS the source
		# Area, and moving through it is exactly the loop traversal
		# (TC-1697-081).
		def resolve_move_target(name)
			lowered = name.downcase

			# Pass 1: connected non-source Area names route directly.
			@gates.each do | gate |
				gate.areas.each do | entry |
					next if entry[:object].equal?(self) && gate.areas.count > 1
					if entry[:object].metadata[:name].downcase == lowered
						return [gate, entry[:object]]
					end
				end
			end

			# Pass 2: connected Gate names traverse the Gate itself (used by
			# `move <gate name>`, e.g. the >2-area destination menu, Q4).
			@gates.each do | gate |
				if gate.metadata[:name].downcase == lowered
					return [gate, nil]
				end
			end

			# No connected target
			return nil
		end
	end
end