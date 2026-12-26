#!/usr/bin/env ruby

require 'dmud'

include DMUD

###
# Example World Definition
#
# A small realm containing a house: a Game Lobby used as the starting
# location for new players, plus a Foyer, Grand Hall, Stairs, and a Secret
# Room.  The Front Door is one-way: its Game Lobby side is hidden AND
# unenterable, so new spawns pass through it into the house but cannot
# return.  The Secret Room side of the Hidden Passage is hidden but still
# enterable, so it is reachable by name even though it never appears in
# the Exits: list.
###

# Realm root container for the world
realm = Realm.new(
	name: 'Trammell House',
	description: 'A cozy realm containing a single mysterious house.'
)

# "house" Region container for local Areas
house = Region.new(name: 'House', realm: realm)

# Game Lobby Area: the default starting Area for new players (#13)
lobby = Area.new(
	name: 'Game Lobby',
	region: house,
	description: 'You stand in the Game Lobby.  A Front Door leads into the house.',
	default_start: true
)

# Foyer area
foyer = Area.new(
	name: 'Foyer',
	region: house,
	description: 'The Foyer is large and inviting.  You see Stairs to the right and an entrance to a Grand Hall directly ahead.'
)

# Front Door gate: one-way entrance.  The Lobby side is hidden and
# unenterable (visible: false, enterable: false); the Foyer side is a
# normal visible, enterable endpoint (#13, Q3).
front_door = Gate.new(name: 'Front Door')
lobby.add_gate(front_door, visible: false, enterable: false)
foyer.add_gate(front_door, visible: true, enterable: true)

# Grand Hall Area
grand_hall = Area.new(
	name: 'Grand Hall',
	region: house,
	description: 'The Grand Hall spreads out before you.  To the South is the Foyer.'
)
gate_gh_f = Gate.new(name: 'Grand Archway')
foyer.add_gate(gate_gh_f)
grand_hall.add_gate(gate_gh_f)

# Stairs
stairs = Area.new(
	name: 'Stairs',
	region: house,
	description: 'The Stairs go up and down.  At the bottom of the Stairs is the Foyer.'
)
gate_s_f = Gate.new(name: 'Spiral Staircase')
foyer.add_gate(gate_s_f)
stairs.add_gate(gate_s_f)

# Secret Room: hidden-but-enterable passage side (#13, Q3)
secret_room = Area.new(
	name: 'Secret Room',
	region: house,
	description: 'The Secret Room was not meant to be found...  What secrets might it hold???  The only way out is back to the Foyer.'
)
gate_sr_f = Gate.new(name: 'Hidden Passage')
foyer.add_gate(gate_sr_f)
secret_room.add_gate(gate_sr_f, visible: false, enterable: true)

###
# Game Start
###

# Player Object
player = Player.new(
	name: 'Leeroy Jenkins',
	location: lobby,
	description: 'LEEEROOOOOOOY JENKINZZZZZZ'
)

# Game Session: resolves the player's starting Area from the Realm's
# default-start Area and runs the blocking play loop.
Session.new(player: player, realm: realm)

# Game Play should continue from within the session object from here forward based on user input