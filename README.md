# DMUD — Distributed Multi-User Dungeon

DMUD is Dustin Trammell's Ruby world-building project: a gem of plain Ruby
classes under `module DMUD` (`DMUD::Realm`, `DMUD::Region`, `DMUD::Area`,
`DMUD::Gate`, `DMUD::MobileObject`, `DMUD::Session`, ...) that a developer
composes into a MUD-style game world, the way `examples/example_world.rb`
does.

**Distributed networking is planned, not implemented.** The name describes
where the project is going: multiple game servers linked by `Gate`s
over [libp2p](https://libp2p.io/) via an internal Rust sidecar daemon
(`dmud-p2p`, [#30](https://github.com/dtrammell/dmud/issues/30); not yet
integrated — no networking code exists in this repo). **Today, DMUD runs as a
single-player game in one terminal.** You build a world in a Ruby script that
requires the `dmud` gem, run that script, and play it yourself from the same
process, as `examples/example_world.rb` does.

This README describes what exists in the code right now (including Milestone 1:
[#32](https://github.com/dtrammell/dmud/issues/32) and
[#33](https://github.com/dtrammell/dmud/issues/33)), including its remaining
rough edges. See [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md) for the current
list of limitations and planned work, and the
[issue tracker](https://github.com/dtrammell/dmud/issues) for everything
that's tracked.

## Core concepts

Every engine class lives inside `module DMUD` (zero top-level engine constants
leak into `Object`). World scripts `require 'dmud'` and either qualify names
(`DMUD::Area`, ...) or `include DMUD`.

- **`DMUD::DMUDObject`** — the root class of every DMUD object. It assigns
  every instance a random UUID (`id`) and accepts no constructor arguments;
  every other class inherits from it.
- **`DMUD::Realm`** — the root world container owning `Region`s (and through
  them `Area`s). Holds immutable, deep-frozen core `rules`, a validated and
  deep-frozen `setting_schema` bounding `Region` and `Area` tier settings,
  the Realm's unique `default_start_area`, and `blocked_gate_message` (flavor
  shown when a linked `Gate` is not traversable).
- **`DMUD::Region`** — a named container belonging to a required `realm:`
  (`DMUD::Realm`) that groups `Area`s together and may carry schema-validated
  `settings`.
- **`DMUD::Area`** — a single place in the game (a room, a field, a grove)
  belonging to a required `region:` (`DMUD::Region`, exposing `.realm`
  transitively), with optional `settings` overrides (for schema keys declaring
  `area_override: true`), a `default_start` flag (at most one per `Realm`),
  a list of connecting `Gate`s with per-endpoint `visible:`/`enterable:`
  flags, and a list of objects currently inside it.
- **`DMUD::Gate`** — a stateless link between `Area`s in the same `Realm`
  that an object passes through to travel between them; it's what MUD players
  usually call an "exit." Supports 1-area loops, 2-area standard exits, and
  `>2`-area hubs/portals (with an interactive numbered menu for `Player`s),
  and exposes runtime-mutable `visible`, `traversable`, and `locked` flags.
- **`DMUD::MobileObject`** — the base class, defined in
  [`lib/dmud/mobile_object.rb`](lib/dmud/mobile_object.rb), for anything that
  exists inside an `Area` and has a location, with runtime-mutable `movable`
  and `carryable` flags. Its subclasses are `DMUD::Player` (a human player,
  with command parsing and a Reline prompt; default `carryable: false`),
  `DMUD::NPC` (non-player character; default `carryable: false`), `DMUD::MOB`
  (monster; default `carryable: false`), and `DMUD::Item` (default
  `carryable: true`).
- **`DMUD::Session`** — ties one `DMUD::Player` to a game loop: resolves
  the starting `Area` (`start_location:` -> `realm.default_start_area` ->
  `player.location`), places the player cleanly, prints the current area's
  visible exits, asks for a command, and repeats. Defaults to
  `autostart: true`; pass `autostart: false` for non-blocking inspection or
  testing.

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the full class
reference, exact keyword-argument signatures, movement sequence diagram, and a
walkthrough of the example world.

## Requirements

- **Ruby 3.3 or newer.** The `.ruby-version` file pins `3.3.0`, and
  `dmud.gemspec` declares `required_ruby_version '>= 3.3'`. Everything in this
  document was run on Ruby **4.0.5**; older supported versions (3.3, 3.4)
  are not tested here.
- **Runtime dependency: `reline`** (`~> 0.5` in the gemspec; `0.7.0` is what
  actually resolved and was used for every example in this document). On
  Ruby 3.4+ and 4.0, `reline` (along with `minitest` and `rake`) ships as a
  *bundled* gem, not stdlib, so a world project that uses Bundler needs it
  declared explicitly — that's why it's a real gemspec dependency instead of
  an assumed-available stdlib `require`. The code requires `'reline'` and
  calls `Reline.readline` directly; it does not use the older `Readline`
  compatibility module at all.
- **Development dependencies:** `minitest` (`>= 5.0, < 7` — the suite is written
  to run under both minitest 5 and 6; `6.1.0` is what this document's test
  run used) and `rake` (`~> 13.0`; `13.4.2` here).
- **Standard library:** `securerandom` (object IDs) — this one stays a plain
  stdlib require, it is not a gem dependency.

## Quick start

### From a clone, for development

```bash
git clone https://github.com/dtrammell/dmud.git
cd dmud
bundle install        # installs reline, minitest, rake
ruby -Ilib examples/example_world.rb
```

`-Ilib` puts the repo's own `lib/` on the load path, so
`examples/example_world.rb`'s `require 'dmud'` finds the gem's code without
installing anything. `require_relative` inside `lib/` resolves relative to
the files themselves, so it does not matter which directory you run this from.

### As an installed gem

```bash
gem build dmud.gemspec
gem install ./dmud-0.0.1.gem
ruby -e "require 'dmud'; puts DMUD::DMUDObject.new.id"
```

Both `gem build` and `gem install` work locally, and once installed,
`require 'dmud'` works from anywhere — it does **not** need to be run from
inside this repo. This gem has not been published to RubyGems.org; publishing
and a versioning policy are explicitly out of scope for now (tracked in
[#20](https://github.com/dtrammell/dmud/issues/20)).

**`examples/example_world.rb` itself is not packaged into the installed
gem** — `dmud.gemspec`'s file list only ships `lib/**/*.rb` plus `LICENSE`,
`README.md`, `docs/ARCHITECTURE.md`, and `docs/KNOWN_ISSUES.md`
(`docs/DESIGN.md` is repository design documentation). To run the example world
against an installed gem rather than `-Ilib`, keep a copy of
`examples/example_world.rb` from a clone (it only needs `require 'dmud'` to
find the installed gem).

Either way, you'll see the starting area described, an `Exits:` list, and a
prompt:

```text
Leeroy Jenkins: Command> 
```

### Commands you can type today

| You type | Matches | What happens right now |
| --- | --- | --- |
| `move <area or gate>`, `m ...`, `go ...`, `walk ...`, `run ...` | `:move` | Resolves a connected non-source `Area` name directly (skipping the current `Area` except on 1-area loop `Gate`s) or a connected `Gate` name (opening a numbered destination menu on `>2`-area `Gate`s). Respects `MobileObject#movable`, `Gate#traversable`, `Gate#locked`, and per-endpoint `enterable:`. Bare `move` prints exactly `"Move where?"`. |
| `say <text>`, `s <text>`, `talk <text>`, `yell <text>` | `:say` | Recognized (including bare `say` with nothing after it) but **still does nothing** — no message is sent anywhere ([#15](https://github.com/dtrammell/dmud/issues/15)). |
| `look`, `l`, `inspect` | `:look` | Recognized, including the bare word with nothing after it, but **still does nothing**; it does not re-print the room ([#15](https://github.com/dtrammell/dmud/issues/15)). |
| `i`, `inventory` | `:inventory` | Recognized, including bare `i`/`inventory`, but **still does nothing** ([#15](https://github.com/dtrammell/dmud/issues/15)). |
| anything else | — | Prints exactly `"Invalid Command"`. Matching stops at the first command whose pattern matches the (whitespace-stripped) input, so a command is only ever dispatched once. |
| Ctrl-D (EOF) | — | Prints `"Farewell, <your name>."` and exits with status `0`. On interactive TTYs, `Reline.readline` returns `nil` (reported by `Player#query` as `:eof`); on non-TTY pipes, `Session#start` pre-checks `!$stdin.tty? && $stdin.eof?` ([#33](https://github.com/dtrammell/dmud/issues/33)). With `$DEBUG` on (`ruby -d`), it first prints `"EOF (end of input)"`, a backtrace, and the session/player state, then the goodbye line. |
| Ctrl-C (Interrupt) | — | Same clean exit as EOF: goodbye and status `0`; with `$DEBUG` on, the `Interrupt` exception and its backtrace print first, then state, then goodbye. |

A word-boundary match means `lookout`, `items`, and `moved` do **not** match
`look`/`inventory`/`move` respectively — they fall through to `"Invalid
Command"` instead of being swallowed by a stray prefix match. Debug output
(which command pattern matched, object UUIDs, the gate traversal's
entered/exited lines) only prints when `$DEBUG` is on — see
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md#the-debug-flag).

A worked example, from a real run (`printf 'move foyer\nlook\nsay hi\nmove secret room\nxyzzy\n' | ruby -Ilib examples/example_world.rb`).
The only editing done to this transcript is removing the ANSI clear-screen line
(`\033[2J\033[H\n`) that `Gate#enter` sends at the start of each traversal, so
it's readable in Markdown — everything else, including the initial `Game Lobby`
description and the fact that `look` and `say hi` produce no visible output at
all, is exactly what printed:

```text
Location: Game Lobby

You stand in the Game Lobby.  A Front Door leads into the house.

Game Lobby contains:
  * Leeroy Jenkins

Exits:
  > Foyer

Leeroy Jenkins: Command> 
You step through the Front Door.
Location: Foyer

The Foyer is large and inviting.  You see Stairs to the right and an entrance to a Grand Hall directly ahead.

Foyer contains:
  * Leeroy Jenkins

Exits:
  > Grand Hall
  > Stairs

Leeroy Jenkins: Command> 
Exits:
  > Grand Hall
  > Stairs

Leeroy Jenkins: Command> 
Exits:
  > Grand Hall
  > Stairs

Leeroy Jenkins: Command> 
You step through the Hidden Passage.
Location: Secret Room

The Secret Room was not meant to be found...  What secrets might it hold???  The only way out is back to the Foyer.

Secret Room contains:
  * Leeroy Jenkins

Exits:
  > Foyer

Leeroy Jenkins: Command> 
Invalid Command
Exits:
  > Foyer
Farewell, Leeroy Jenkins.
```

## Writing your own world

There is no tutorial yet ([#10](https://github.com/dtrammell/dmud/issues/10),
still open, now unblocked). All public constructors (`Realm.new`,
`Region.new`, `Area.new`, `Gate.new`, `MobileObject.new` and its
subclasses, and `Session.new`) now use **strict Ruby keyword arguments**
([#11](https://github.com/dtrammell/dmud/issues/11), resolved) — passing
positional or unknown keyword arguments raises `ArgumentError`:

```ruby
require 'dmud'
include DMUD

realm  = Realm.new(name: 'Trammell House')
house  = Region.new(name: 'House', realm: realm)
lobby  = Area.new(name: 'Game Lobby', region: house, default_start: true)
foyer  = Area.new(name: 'Foyer', region: house)
door   = Gate.new(name: 'Front Door')
lobby.add_gate(door, visible: false, enterable: false)
foyer.add_gate(door, visible: true, enterable: true)

player = Player.new(name: 'Leeroy Jenkins', location: lobby)
Session.new(player: player, realm: realm)
```

Until there's a tutorial, read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and
`examples/example_world.rb` itself, which is the working example world in the
repo.

## Development

```bash
bundle install
rake test
```

`rake test` (the Rakefile's default task) runs the full `test/` suite under
minitest; it passed cleanly here (215 runs, 13603 assertions, 0
failures, 0 errors) on Ruby 4.0.5 with minitest 6.1.0. (Run plain `rake test`
rather than `bundle exec rake test`, because Bundler's `RUBYOPT` interferes
with the isolated `GEM_HOME` packaging subprocess tests.) The suite covers
namespace isolation, `Realm` schema/tier settings, strict keyword DSL,
stateless atomic `Gate`s, arities, visibility/enterability flags, `$DEBUG`
gating, piped EOF/SIGINT handling, real-PTY interactive TTY EOF/Ctrl-C
([#33](https://github.com/dtrammell/dmud/issues/33)), and gem packaging.

## More documentation

- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) — class-by-class reference
  (with `lib/dmud/` file paths and exact keyword signatures), the `Realm` /
  `Region` / `Area` tier schema, the stateless `Gate` pre-flight sequence,
  command matching, the `Session` loop and TTY/pipe exit handling, the
  `$DEBUG` flag sites, and a map of the example world.
- [docs/DESIGN.md](docs/DESIGN.md) — target architecture from the Nov–Dec 2026
  design discussions (showing which Milestone 1 foundations are now implemented
  and what remains planned for Milestones 2–4: `Client`/`Node` split, custom
  commands, `dmud-p2p` sidecar/JCS wire encoding, recursive `Container`
  Merkle manifests, Treap stat rollups, three-party handoffs, anti-collusion
  provenance, cooperative verifiable RNG, and generative `Area`s).
- [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md) — remaining limitations,
  quirks, and planned design work, grouped by area, each linking to its
  tracked issue.
- [Issue tracker](https://github.com/dtrammell/dmud/issues) — the full,
  up-to-date list, including the planned tutorial
  ([#10](https://github.com/dtrammell/dmud/issues/10)) and Milestone 2–4
  design issues.
