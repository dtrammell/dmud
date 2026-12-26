###
# DMUD — Distributed Multi-User Dungeon
#
# Entry point for the dmud gem.  Loads every class file under lib/dmud/.
# Every engine class lives inside the DMUD module namespace (issue #32,
# Milestone 1, Q5): DMUD::DMUDObject, DMUD::Realm, DMUD::Region,
# DMUD::Area, DMUD::Gate, DMUD::MobileObject (with DMUD::NPC, DMUD::MOB,
# DMUD::Item, DMUD::Player), and DMUD::Session.  World scripts should use
# `require 'dmud'` (and optionally `include DMUD`) and then construct
# Realms, Regions, Areas, Gates, and Players with strict keyword arguments
# as shown in the examples/ directory.
###

require_relative 'dmud/dmud_object'
require_relative 'dmud/realm'
require_relative 'dmud/region'
require_relative 'dmud/area'
require_relative 'dmud/gate'
require_relative 'dmud/mobile_object'
require_relative 'dmud/player'
require_relative 'dmud/session'