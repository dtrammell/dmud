# DMUD Architecture

This document describes the classes as they exist in the code on branch
`feature/issue-32-milestone-1-core-dsl` at implementation commit
`a5dde347a782bf0f6b7028f6286396ba12582cc7` (SE run #1697, Milestone 1:
[#32](https://github.com/dtrammell/dmud/issues/32) and
[#33](https://github.com/dtrammell/dmud/issues/33), resolving
[#11](https://github.com/dtrammell/dmud/issues/11),
[#12](https://github.com/dtrammell/dmud/issues/12),
[#13](https://github.com/dtrammell/dmud/issues/13),
[#14](https://github.com/dtrammell/dmud/issues/14), and
[#17](https://github.com/dtrammell/dmud/issues/17); building on SE run #1502,
which fixed #1–#9 and packaged the engine as a gem,
[#20](https://github.com/dtrammell/dmud/issues/20)). It does not describe
unbuilt networking or cryptography features; anything planned for Milestones
2–4 is called out explicitly (and specified in [docs/DESIGN.md](DESIGN.md)).
Every method's signature, default, return value, raised error, and printed
output below was verified directly against `lib/dmud/*.rb` or by running
`examples/example_world.rb` and the `test/` suite.

## Namespace & Class hierarchy

Every engine class lives inside `module DMUD`. No top-level engine constants
leak into `Object`. World scripts `require 'dmud'` and either qualify names
(`DMUD::Realm`, `DMUD::Area`, ...) or `include DMUD`.

```mermaid
classDiagram
    namespace DMUD {
        class DMUDObject {
            +String id
        }
        class Realm {
            +Hash metadata
            +Hash rules
            +Hash setting_schema
            +Region[] regions
            +Area default_start_area
            +String blocked_gate_message
            +add_region(region) bool
            +register_default_start_area(area) bool
            +validate_setting_value!(key, value) bool
            +valid_setting_type?(type)$ bool
            +setting_value_matches_type?(type, value)$ bool
            +validate_schema!(schema)$ Hash
            +deep_freeze(object)$ Object
        }
        class Region {
            +Hash metadata
            +Realm realm
            +Area[] areas
            +Hash settings
            +add_area(area) bool
            +set_setting(key, value) bool
            +effective_setting(key) Object
        }
        class Area {
            +Hash metadata
            +Region region
            +Hash settings
            +bool default_start
            +Gate[] gates
            +Object[] contents
            +realm() Realm
            +default_start?() bool
            +enter(object) bool
            +describe() String
            +set_setting(key, value) bool
            +effective_setting(key) Object
            +add_gate(gate, visible, enterable) bool
            +gate_lookup(name) Gate_or_nil
            +resolve_move_target(name) Array_or_nil
        }
        class Gate {
            +Hash metadata
            +Hash[] areas
            +bool visible
            +bool traversable
            +bool locked
            +add_area(area, visible, enterable) bool
            +enter(object, destination) bool
            +choose_interactive_destination(object, source_area) Area_or_nil
            +gate_specific(object, source_area, destination_area)
            +connection_label() String
            +to_s() String
            +inspect() String
        }
        class MobileObject {
            +Hash metadata
            +Area location
            +bool movable
            +bool carryable
            +message(message)
            +move(gate, destination) bool
        }
        class NPC
        class MOB
        class Item
        class Player {
            +message(message)
            +prompt_input(prompt, add_history) String_or_nil
            +query() Symbol_or_Object
            +command(command, hash, input) Object
        }
        class Session {
            +String id
            +Hash metadata
            +Player player
            +start()
        }
    }

    DMUDObject <|-- Realm
    DMUDObject <|-- Region
    DMUDObject <|-- Area
    DMUDObject <|-- Gate
    DMUDObject <|-- MobileObject
    DMUDObject <|-- Session
    MobileObject <|-- NPC
    MobileObject <|-- MOB
    MobileObject <|-- Item
    MobileObject <|-- Player
    Realm "1" o-- "*" Region : owns
    Realm "1" o-- "0..1" Area : default_start_area
    Region "1" o-- "*" Area : contains
    Area "*" o-- "*" Gate : connects via
    Session "1" o-- "1" Player : drives
```

All eight concrete base classes (plus the three `MobileObject` subclasses
`NPC`, `MOB`, `Item` and `Player`) inherit from `DMUD::DMUDObject`. Each
file under `lib/dmud/` is loaded by `lib/dmud.rb` via `require_relative` in
the order below:

| Class(es) | File |
| --- | --- |
| `DMUD::DMUDObject` | `lib/dmud/dmud_object.rb` |
| `DMUD::Realm` | `lib/dmud/realm.rb` |
| `DMUD::Region` | `lib/dmud/region.rb` |
| `DMUD::Area` | `lib/dmud/area.rb` |
| `DMUD::Gate` | `lib/dmud/gate.rb` |
| `DMUD::MobileObject`, `DMUD::NPC`, `DMUD::MOB`, `DMUD::Item` | `lib/dmud/mobile_object.rb` |
| `DMUD::Player` | `lib/dmud/player.rb` |
| `DMUD::Session` | `lib/dmud/session.rb` |

**`lib/dmud/mobile_object.rb` defines `DMUD::MobileObject`** — the class name
was deliberately kept as `MobileObject`, not changed to `MovableObject`.

Every `Region` belongs to exactly one `Realm`; every `Area` belongs to
exactly one `Region` (and transitively exposes `.realm`); `Gate`s may link
`Area`s only within the same `Realm`; a `Session` drives exactly one `Player`.

## Constructors & keyword-argument DSL

All public constructors in Milestone 1 use **strict Ruby keyword arguments**
([#11](https://github.com/dtrammell/dmud/issues/11), resolved). Positional or
unknown keyword arguments raise `ArgumentError`. `DMUDObject#initialize`
accepts zero arguments.

## `DMUD::DMUDObject` (`lib/dmud/dmud_object.rb`)

The root class. Every DMUD engine object inherits from it.

- **Constructor:** `initialize()` — no arguments (any positional or keyword
  argument raises `ArgumentError`).
- **State:** sets `@id` to `SecureRandom.uuid` (a random UUID string).
- **Public API:** `id` (reader) — returns the UUID string.

## `DMUD::Realm` (`lib/dmud/realm.rb`)

The root container for a world: owns `Region`s (and through them `Area`s),
immutable core `rules`, the `setting_schema` that bounds `Region` and `Area`
tier settings (Option A), the Realm's unique `default_start_area`, and the
flavor message emitted when a linked `Gate` is not traversable.

- **Constructor:**
  ```ruby
  initialize(
    name: 'New Realm',
    description: '',
    rules: {},
    setting_schema: {},
    blocked_gate_message: 'A mysterious barrier prevents you from passing.'
  )
  ```
- **State:**
  - `@metadata` (`:name`, `:description`) — accessor.
  - `@blocked_gate_message` — accessor.
  - `@rules` — deep-frozen **in place** via `Realm.deep_freeze`, so any
    post-construction mutation attempt (via the `Realm` or the caller's
    retained reference) raises `FrozenError`.
  - `@setting_schema` — validated via `Realm.validate_schema!` and
    deep-frozen **in place**.
  - `@regions` — starts empty (`[]`).
  - `@default_start_area` — starts `nil`.
- **Public instance API:**
  - `rules`, `setting_schema`, `regions`, `default_start_area` (readers);
    `metadata`, `blocked_gate_message` (accessors).
  - `add_region(region)` — validates `region.is_a?(DMUD::Region)` and
    `region.realm.equal?(self)` (otherwise raises `ArgumentError`). Appends
    idempotently (no duplicates); returns `true`.
  - `register_default_start_area(area)` — validates `area.is_a?(DMUD::Area)`
    and enforces **at most one** default starting `Area` per `Realm` (raises
    `ArgumentError` on a second claim, leaving the existing registration
    intact). Sets `@default_start_area = area` and returns `true`.
  - `validate_setting_value!(key, value)` — checks `key` exists in
    `@setting_schema`, matches `:type` (`setting_value_matches_type?`), falls
    within `:range` (skipped when absent or explicitly `nil`), and is in
    `:in` (skipped when absent or explicitly `nil`; requires
    `entry[:in].is_a?(Enumerable)` so a `String` cannot pass via substring
    `include?`). Raises `ArgumentError` on any failure; returns `true` when
    valid.
- **Public class API (schema helpers shared with `Region` and `Area`):**
  - `Realm.valid_setting_type?(type)` — `true` for `:boolean`, `Class`, or
    `Module`; `false` otherwise.
  - `Realm.setting_value_matches_type?(type, value)` — `:boolean` accepts
    only literal `true` or `false` (never truthy stand-ins); `Class`/`Module`
    uses `value.is_a?(type)`.
  - `Realm.validate_schema!(schema)` — validates `schema` is a `Hash` of
    `Symbol => Hash`, each entry has `:type` and `:default`, `:type` is
    valid, `:default` conforms to its own `:type`/`:range`/`:in`, non-`nil`
    `:range` is a `Range`, non-`nil` `:in` is `Enumerable`, and optional
    `:area_override` is strictly `true` or `false`. Deep-freezes and returns
    `schema`.
  - `Realm.deep_freeze(object)` — recursively freezes `Hash` values and
    `Array` elements in place, then freezes `object`.

## `DMUD::Region` (`lib/dmud/region.rb`)

A named container for `Area`s belonging to exactly one `Realm`, optionally
carrying tier settings bounded by that `Realm`'s `setting_schema`.

- **Constructor:**
  ```ruby
  initialize(
    name: 'New Region',
    realm:,
    description: '',
    settings: {}
  )
  ```
  - `realm:` is **required** and must be a `DMUD::Realm` (raises
    `ArgumentError` otherwise).
  - Validates `settings` is a `Hash` and checks every pair with
    `@realm.validate_setting_value!` **before** calling
    `@realm.add_region(self)`, so a rejected `Region` never attaches.
  - Stores `DMUD::Realm.deep_freeze(settings.dup)` so the caller's local hash
    remains mutable while the `Region`'s copy cannot bypass validation.
- **Public API:**
  - `realm`, `areas`, `settings` (readers); `metadata` (accessor).
  - `add_area(area)` — validates `area.is_a?(DMUD::Area)` and
    `area.region.equal?(self)` (raises `ArgumentError` otherwise). Appends
    idempotently (no duplicates); returns `true`.
  - `set_setting(key, value)` — validates via
    `@realm.validate_setting_value!(key, value)`, replaces `@settings` with a
    new deep-frozen merged copy, returns `true`. Prior settings remain
    untouched on `ArgumentError`.
  - `effective_setting(key)` — raises `ArgumentError` on an unknown key;
    returns `@settings[key]` if `@settings.key?(key)` (using `key?` so a
    falsy `:boolean` override of `false` is never shadowed by a truthy
    `Realm` default), else `@realm.setting_schema[key][:default]`.

## `DMUD::Area` (`lib/dmud/area.rb`)

A single place in the game: a room, a field, a grove. Every `Area` belongs to
a `Region` (and transitively a `Realm`), holds `Gate`s and `contents`,
supports schema-bounded Area-tier overrides, and may claim the `Realm`'s
unique `default_start` slot. The unused legacy `@proximity` instance variable
has been removed ([#17](https://github.com/dtrammell/dmud/issues/17)).

- **Constructor:**
  ```ruby
  initialize(
    name: 'New Area',
    region:,
    description: '',
    settings: {},
    default_start: false
  )
  ```
  - `region:` is **required** and must be a `DMUD::Region`.
  - Validates `settings` is a `Hash`, checks each pair with
    `@region.realm.validate_setting_value!`, **and** requires
    `setting_schema[key][:area_override] == true` (Option A tier policy).
    Stores `DMUD::Realm.deep_freeze(settings.dup)`.
  - Sets `@default_start = default_start ? true : false` and calls
    `@region.realm.register_default_start_area(self)` **before** calling
    `@region.add_area(self)`, so a rejected second `default_start` `Area`
    never lingers in its `Region`.
  - If `$DEBUG`, prints `"Area '<name>' (ID:<uuid>) Initialized"`.
- **Public API:**
  - `region`, `settings`, `default_start` (readers); `metadata`, `gates`,
    `contents` (accessors).
  - `realm` — returns `@region.realm` (guaranteed non-`nil`).
  - `default_start?` — returns `@default_start`.
  - `enter(object)` — sets `object.location = self`, appends `object` to
    `@contents` **idempotently** (`unless @contents.include?(object)`),
    messages `object` with `self.describe`, returns `true`.
  - `describe` — builds the room description into a mutable `String.new`
    buffer: `"Location: <name>"` (plus `" (ID:<uuid>)"` if `$DEBUG`), the
    description, and (when `@contents` is non-empty) a `"<name> contains:"`
    list with `"  * <item name>"` lines (plus `" (ID:<uuid>)"` if `$DEBUG`).
  - `set_setting(key, value)` — validates value against the `Realm` schema
    AND checks `setting_schema[key][:area_override] == true`, replaces
    `@settings` with a new deep-frozen merged copy, returns `true`. Prior
    settings remain untouched on `ArgumentError`.
  - `effective_setting(key)` — three-tier lookup: **`Area` override ->
    `Region` override -> `Realm` schema default**. Uses `Hash#key?` so
    `false` shadows truthy lower-priority tiers; raises `ArgumentError` on an
    unknown key.
  - `add_gate(gate, visible: true, enterable: true)` — validates
    `gate.is_a?(DMUD::Gate)` and checks **before any mutation** that every
    `Area` already linked to `gate` belongs to the same `Realm` as
    `self.realm` (raises `ArgumentError` otherwise). Appends `gate` to
    `@gates` idempotently and calls
    `gate.add_area(self, visible: visible, enterable: enterable)`; returns
    `true`.
  - `resolve_move_target(name)` — case-insensitive two-pass lookup:
    1. **Pass 1 (connected non-source `Area` names):** returns
       `[gate, entry[:object]]`. Skips `self` unless `gate.areas.count == 1`
       (so `move <current area>` refuses instead of round-tripping, while a
       1-area loop `Gate` still resolves to itself).
    2. **Pass 2 (connected `Gate` names):** returns `[gate, nil]` so
       `Gate#enter` decides destination (e.g. opening the `>2`-area menu).
    3. Returns `nil` if nothing matched.
  - `gate_lookup(name)` — thin wrapper over `resolve_move_target(name)` that
    returns just the `Gate` or `nil`.

*Note:* The legacy `Area#exit` method has been removed. `Gate#enter` now
runs the entire pre-flight check before removing the traveler from
`source_area.contents`, eliminating partial-mutation failures
([#14](https://github.com/dtrammell/dmud/issues/14), resolved).

## `DMUD::Gate` (`lib/dmud/gate.rb`)

A **stateless** link between one or more `Area`s in the same `Realm`
([#12](https://github.com/dtrammell/dmud/issues/12), resolved). Per-traversal
state (`object`, `source_area`, `destination_area`) lives strictly in method
locals — never in instance variables — so concurrent or reentrant traversals
through the same `Gate` cannot interfere.

- **Constructor:**
  ```ruby
  initialize(
    name: 'New Gate',
    description: '',
    visible: true,
    traversable: true,
    locked: false
  )
  ```
  The legacy `game_entrance` flag/keyword is gone
  ([#13](https://github.com/dtrammell/dmud/issues/13), resolved).
- **Public API:**
  - `metadata`, `areas` (readers).
  - `visible`, `traversable`, `locked` (accessors — runtime-mutable flags,
    [#17](https://github.com/dtrammell/dmud/issues/17), resolved).
  - `add_area(area, visible: true, enterable: true)` — validates
    `area.is_a?(DMUD::Area)` and checks **before mutation** that `area.realm`
    matches every already-linked endpoint's `realm` (raises `ArgumentError`
    otherwise). Appends `{ object: area, visible: visible, enterable: enterable }`
    and returns `true`.
  - `enter(object, destination: nil)` — atomic pre-flight traversal; returns
    `true` on commit or `false` on any refusal (leaving `object.location` and
    `source_area.contents` untouched).
  - `choose_interactive_destination(object, source_area)` — resolves `>2`-area
    destinations for `DMUD::Player`s via numbered menu using
    `object.prompt_input("Destination (0 to cancel): ", add_history: false)`,
    or refuses cleanly for non-`Player` `MobileObject`s.
  - `gate_specific(object, source_area: nil, destination_area: nil)` —
    subclass hook receiving traversal context as arguments; returning explicit
    `false` aborts traversal in place before movement or the step-through line.
  - `connection_label`, `to_s`, `inspect`.

### `Gate#enter` step by step (atomic pre-flight)

All five pre-flight checks run **before** any clear-screen, traversal output,
or `contents.delete`:

1. **Movable check ([#17]):** if `!object.movable`, messages
   `"You find yourself unable to move."` and returns `false`.
2. **Non-empty check:** if `@areas.count < 1`, messages
   `"This Gate has no connected Areas."` and returns `false`.
3. **Linked-source check:** resolves `source_area = object.location`. If
   `source_area` is not one of `@areas`, messages
   `"You are not on a side of this Gate that you can traverse."` and returns
   `false` (never raises).
4. **Traversable then locked checks ([#17]):**
   - If `!@traversable`, messages `source_area.realm.blocked_gate_message`
     and returns `false`. (`traversable` is checked first so Realm flavor
     wins when both flags block.)
   - If `@locked`, messages `"The <name> is locked."` and returns `false`.
5. **Destination resolution by arity & explicit target:**
   - **1 `Area` (loop):** requires `@areas[0][:enterable]` (else messages
     `"The passage cannot be entered from this side."` and returns `false`);
     sets `destination_area = source_area`.
   - **Explicit `destination:` given** (e.g. `move <area name>` on a 2- or
     `>2`-area gate): must match a connected non-source endpoint with
     `entry[:enterable] == true` (else messages
     `"That destination is not enterable from here."` and returns `false`).
   - **2 `Area`s, no explicit `destination:`:** picks the non-source endpoint;
     must have `entry[:enterable] == true` (else messages
     `"The passage cannot be entered from this side."` and returns `false`).
   - **`>2` `Area`s, no explicit `destination:`:** calls
     `choose_interactive_destination(object, source_area)`; returns `false`
     if it returns `nil`.
6. Sends ANSI clear-screen/cursor-home (`\033[2J\033[H`) to `object`.
   (Clear-on-enter remains the hardcoded interim default until per-player
   display preferences ship, [#19](https://github.com/dtrammell/dmud/issues/19).)
7. **If `$DEBUG`:** messages
   `"You have entered the '<name>' Gate [<connection_label>]"`.
8. Calls `gate_specific(object, source_area: source_area, destination_area: destination_area)`.
   If it returns explicit `false`, returns `false` immediately (no movement,
   no step-through line).
9. If `@areas.count == 1`, messages
   `"This Gate seems to only return to the Area you're leaving..."`.
10. Always messages `"You step through the <name>."`.
11. **If `$DEBUG`:** messages
    `"You have exited the '<name>' Gate [<connection_label>]"`.
12. **Atomic commit:** `source_area.contents.delete(object)` followed by
    `destination_area.enter(object)`; returns `true`.

### `Gate#connection_label`, `#to_s`, `#inspect`

- `connection_label` — `'(no areas)'` if empty; `'<name> (loop)'` for one
  area; otherwise each area name in insertion order joined by `' <> '`, with
  `' (hidden)'` appended when that endpoint has `visible: false`.
- `to_s` — `"<name> [<connection_label>]"`.
- `inspect` — `"#<DMUD::Gate id=<id> name=<name> connections=<connection_label>>"`.

## `DMUD::MobileObject` (`lib/dmud/mobile_object.rb`)

The base class for anything with a location inside an `Area`: players, NPCs,
monsters, and items.

- **Constructor:**
  ```ruby
  initialize(
    name:,
    location:,
    description: '',
    movable: true,
    carryable: true
  )
  ```
  - `name:` and `location:` are **required keywords**. `location:` must be a
    `DMUD::Area` (raises `ArgumentError` otherwise).
  - Registers `self` into `location.contents` **idempotently and silently**
    (does not call `Area#enter`, so construction never emits room text).
- **Public API:**
  - `metadata`, `location`, `movable`, `carryable` (accessors,
    [#17](https://github.com/dtrammell/dmud/issues/17)).
  - `message(message)` — empty no-op base (`Player` overrides it).
  - `move(gate, destination: nil)` — validates `gate.is_a?(DMUD::Gate)`
    (raises `ArgumentError` otherwise). Checks `@movable` **before** calling
    `gate.enter` (so `Gate` subclass hooks never fire for a rooted traveler),
    emitting `"You find yourself unable to move."` and returning `false` if
    rooted. Otherwise delegates to `gate.enter(self, destination: destination)`.

### `DMUD::NPC`, `DMUD::MOB`, `DMUD::Item`

Each subclass exposes the same strict keyword arguments and forwards them via
`super`, differing only in its default `carryable:` value (all overridable
at construction or at runtime via the `carryable=` accessor):

| Subclass | Default `carryable:` | Default `movable:` |
| --- | --- | --- |
| `DMUD::NPC` | `false` | `true` |
| `DMUD::MOB` | `false` | `true` |
| `DMUD::Item` | `true` | `true` |

## `DMUD::Player` (`lib/dmud/player.rb`)

A `MobileObject` driven by a human at a terminal.

- **Constructor:**
  ```ruby
  initialize(
    name:,
    location:,
    description: '',
    movable: true,
    carryable: false
  )
  ```
  Sets up `@commands = COMMAND_PATTERNS.dup` and configures `Reline`
  tab-completion (`Reline.completion_append_character = ' '` and
  `Reline.completion_proc`).
- **Reline, not Readline:** requires `'reline'` directly; the legacy
  `Readline` module is unused.
- **Public API:**
  - `message(message)` — `puts message`.
  - `prompt_input(prompt, add_history: false)` — **single shared interactive
    input seam** used by both `#query` (`add_history: true`) and the
    `>2`-area `Gate` destination menu (`add_history: false`). When
    `$stdout.tty?` is true, delegates to `Reline.readline(prompt, add_history)`;
    otherwise prints `prompt`, reads `$stdin.gets`, emits a newline via
    `puts`, and chomps the terminator so both branches return a terminator-free
    `String` or `nil` on EOF.
  - `query` — prints a blank line separately from the prompt, calls
    `prompt_input("<name>: Command> ", add_history: true)`, returns `:eof`
    on `nil` (the primary Ctrl-D EOF path on interactive TTYs,
    [#33](https://github.com/dtrammell/dmud/issues/33)), logs `$DEBUG` input
    line if enabled, strips whitespace, iterates `@commands` stopping at the
    first match, and emits `"Invalid Command"` if none matched.
  - `command(command, hash, input)`:
    - `:move` — strips matched verb, emits `"Move where?"` and returns
      `false` if empty; otherwise prints `$DEBUG` line if enabled and calls
      `self.location.resolve_move_target(target)`. If found, unpacks
      `gate, destination = resolved` and calls
      `self.move(gate, destination: destination)`. If `nil`, emits
      `"Area '<target>' not accessible from here."` and returns `false`.
    - `:say`, `:look`, `:inventory` — explicit branches returning `true`
      (still no-ops, [#15](https://github.com/dtrammell/dmud/issues/15), open).
    - `:custom` — unused placeholder stub.

## `DMUD::Session` (`lib/dmud/session.rb`)

Ties one `DMUD::Player` to a running game loop.

- **Constructor:**
  ```ruby
  initialize(
    player:,
    start_location: nil,
    realm: nil,
    name: 'My Session',
    autostart: true
  )
  ```
  - `player:` is **required** and must be a `DMUD::Player` (raises
    `ArgumentError` otherwise).
  - **Starting `Area` resolution:** `start_location:` ->
    `realm.default_start_area` (if `realm:` given) -> `player.location`.
  - If a starting `Area` resolves, removes `player` from any different
    previous `Area#contents` first (preventing stale registrations) and calls
    `start_area.enter(player)` (idempotent on membership, emits the initial
    room description exactly once).
  - Calls `self.start if autostart`. Passing `autostart: false` returns
    immediately for inspection or testing; the default remains `true`
    (blocking single-player loop until Milestone 2's `Client`/`Node` split,
    [#16](https://github.com/dtrammell/dmud/issues/16)).
- **`start`:**
  - Lists `Exits:` using a mutable `String.new("Exits:\n")` buffer. Honors
    each endpoint's `visible:` flag **literally**: a `visible: true,
    enterable: false` endpoint still appears in `Exits:` (moving into it
    refuses cleanly), while `visible: false` endpoints are omitted. Excludes
    the player's current `Area`.
  - **EOF handling ([#33]):** checks `if !$stdin.tty? && $stdin.eof?` before
    calling `@player.query`. On a real terminal device, `IO#eof?` blocks
    waiting for a byte before reporting anything, which previously hung the
    game before drawing the prompt; guarding it with `!$stdin.tty?` lets
    non-TTY pipes exit immediately at EOF while real TTYs draw the prompt first
    and exit cleanly when `Reline.readline` returns `nil` on Ctrl-D (reported
    by `#query` as `:eof`).
  - Sleeps 1 second between turns. Wraps the loop in `rescue Interrupt => e`
    to call `exit_cleanly(exception: e)`.
- **`exit_cleanly(reason: nil, exception: nil)` (private):** when `$DEBUG`
  is on, prints the EOF reason + `caller` (or exception class/message +
  backtrace), then session name, player name, and current location name.
  Always prints `"Farewell, <player name>."` and calls `exit 0`.

A real `$DEBUG`-on piped run (`ruby -d -Ilib examples/example_world.rb`,
one `move foyer` command, then EOF) produces:

```text
EOF (end of input)
/home/nova/.openclaw/workspace/dmud-se-1697/lib/dmud/session.rb:113:in 'block in DMUD::Session#start'
/home/nova/.openclaw/workspace/dmud-se-1697/lib/dmud/session.rb:82:in 'Kernel#loop'
/home/nova/.openclaw/workspace/dmud-se-1697/lib/dmud/session.rb:82:in 'DMUD::Session#start'
/home/nova/.openclaw/workspace/dmud-se-1697/lib/dmud/session.rb:72:in 'DMUD::Session#initialize'
examples/example_world.rb:93:in '<main>'
Session: My Session
Player:  Leeroy Jenkins
Location: Foyer
Farewell, Leeroy Jenkins.
```

## The Gate model

### One-area loop

A `Gate` with exactly one linked `Area` sends the traveler back to that same
`Area` (provided that endpoint has `enterable: true`), printing
`"This Gate seems to only return to the Area you're leaving..."` between
`gate_specific` and the step-through line.

### Two-area normal case

The standard case: picks whichever linked endpoint is not the source `Area`,
refusing cleanly in place if that endpoint has `enterable: false`.

### More than two areas (hub / portal)

Implemented in Milestone 1 ([#14](https://github.com/dtrammell/dmud/issues/14),
resolved):

- If the traveler typed a specific connected non-source `Area` name (e.g.
  `move east wing`), `resolve_move_target` passes `destination: east_wing`
  directly and skips the menu (still enforcing `enterable: true`).
- If the traveler typed the `Gate`'s name (so `destination:` is `nil`),
  `choose_interactive_destination` filters endpoints to
  `!source && visible && enterable`. If none qualify, it refuses cleanly.
  If the traveler is a non-`Player` `MobileObject`, it emits
  `"It cannot choose a destination on its own."` and returns `nil` without
  reading `$stdin`. For a `Player`, it prints a numbered menu and reads via
  `prompt_input("Destination (0 to cancel): ", add_history: false)`; `nil`,
  blank, non-numeric, out-of-range, and `0` all cancel cleanly in place
  (`"You decide to stay where you are."`).

### Per-endpoint visibility & enterability

Each `add_gate` / `add_area` call records independent `visible:` and
`enterable:` booleans on that `Area` endpoint:

- `visible:` controls whether the endpoint appears in `Exits:` listings
  (honored literally even when `enterable: false`) and whether it appears in
  `>2`-area destination menus (which require `visible && enterable`).
- `enterable:` controls whether travelers may move **into** that endpoint.
  - `visible: false, enterable: true` — secret passage (omitted from `Exits:`,
    still reachable by `move <area name>`, like the example world's Secret
    Room).
  - `visible: false, enterable: false` — hidden one-way exit (omitted from
    `Exits:` and refuses traversal, like the Game Lobby side of the example
    world's Front Door).
  - `visible: true, enterable: false` — visible barrier (listed in `Exits:`,
    refuses traversal in place).

The legacy `@game_entrance` workaround is gone
([#13](https://github.com/dtrammell/dmud/issues/13), resolved). New players
spawn cleanly into the `Realm`'s `default_start: true` `Area`, and the
example world's `Front Door` is simply a one-way gate whose Game Lobby side
is `visible: false, enterable: false`.

## Movement sequence

```mermaid
sequenceDiagram
    actor Human
    participant Player
    participant SourceArea as Area (source)
    participant Gate
    participant DestArea as Area (destination)

    Human->>Player: "move foyer"
    Player->>Player: query() strips input, matches :move, stops
    Player->>Player: command(:move, hash, input)
    Player->>SourceArea: resolve_move_target("foyer")
    SourceArea-->>Player: [Gate, DestArea] (or [Gate, nil], or nil -> "Area '...' not accessible from here.")
    Player->>Player: move(gate, destination: DestArea) [MobileObject#move]
    Player->>Player: checks @movable (refuses before touching Gate if false)
    Player->>Gate: enter(self, destination: DestArea) [Gate#enter, stateless]
    Gate->>Gate: pre-flight (movable, arity >= 1, linked source, traversable, locked, destination enterable / menu)
    Gate->>Player: message(ANSI clear-screen)
    Gate->>Player: message("entered" line) [$DEBUG only]
    Gate->>Gate: gate_specific(self, source_area:, destination_area:)
    Note over Gate: explicit false aborts here with zero movement
    Gate->>Player: message("You step through the <name>.")
    Gate->>Player: message("exited" line) [$DEBUG only]
    Gate->>SourceArea: contents.delete(self)
    Gate->>DestArea: enter(self) [Area#enter, idempotent]
    DestArea-->>Player: message(describe)
```

## Command matching

`DMUD::Player::COMMAND_PATTERNS` (`lib/dmud/player.rb`):

| Key | Type | Regex | Notes |
| --- | --- | --- | --- |
| `:move` | `:extended` | `/^(m\|move\|go\|walk\|run)\b/i` | Case-insensitive, word-boundary. Bare verb emits `"Move where?"`. Resolves connected non-source `Area` names or connected `Gate` names. |
| `:say` | `:extended` | `/^(s\|say\|talk\|yell)\b/i` | Matches (including bare `say`), still a no-op ([#15](https://github.com/dtrammell/dmud/issues/15), open). |
| `:look` | `:extended` | `/^(l\|look\|inspect)\b/i` | Matches (including bare `look`), still a no-op ([#15](https://github.com/dtrammell/dmud/issues/15), open). |
| `:inventory` | `:extended` | `/^(i\|inventory)\b/i` | Matches (including bare `i`), still a no-op ([#15](https://github.com/dtrammell/dmud/issues/15), open). |

Word boundaries prevent prefix collisions (`lookout`, `items`, `moved` all
fall through to `"Invalid Command"`). `query` stops at the first match.

## The Session loop

See [`DMUD::Session`](#dmudsession-libdmudsessionrb) above for the full
per-turn behavior. Passing `autostart: false` returns immediately after
placing the player in the resolved starting `Area`; the default
`autostart: true` still runs the blocking single-player loop with `sleep 1`
until Milestone 2's `Client`/`Node` split
([#16](https://github.com/dtrammell/dmud/issues/16), open). Both EOF (non-TTY
pipe and interactive TTY Ctrl-D, [#33](https://github.com/dtrammell/dmud/issues/33))
and `Interrupt` (Ctrl-C) exit cleanly with status `0` and a goodbye message.

## The `$DEBUG` flag

Counting every runtime `if $DEBUG` / `... if $DEBUG` check in `lib/dmud/*.rb`
via `grep -n 'DEBUG' lib/dmud/*.rb` (excluding comment lines), `$DEBUG` is
checked in **11 places**:

1. `Area#initialize` (`lib/dmud/area.rb:89`) —
   `"Area '<name>' (ID:<uuid>) Initialized"`.
2. `Area#describe` (`lib/dmud/area.rb:138`) — area's own `(ID:<uuid>)`
   suffix after `"Location: <name>"`.
3. `Area#describe` (`lib/dmud/area.rb:143`) — per-item `(ID:<uuid>)` suffix
   in the contents listing.
4. `Gate#enter` (`lib/dmud/gate.rb:194`) —
   `"You have entered the '<name>' Gate [<connection_label>]"`.
5. `Gate#enter` (`lib/dmud/gate.rb:213`) —
   `"You have exited the '<name>' Gate [<connection_label>]"` (inside
   `Gate#enter`, right before committing the move).
6. `Player#query` (`lib/dmud/player.rb:141`) — `"Input: '<input>'"`.
7. `Player#query` (`lib/dmud/player.rb:149`) —
   `"Processing command '<key>'..."`.
8. `Player#query` (`lib/dmud/player.rb:151`) — `"  MATCH!!! (...)"`.
9. `Player#query` (`lib/dmud/player.rb:156`) — `"  No match (...)"`.
10. `Player#command` (`lib/dmud/player.rb:186`) —
    `"Moving to Area '<target>'"`.
11. `Session#exit_cleanly` (`lib/dmud/session.rb:144`) — EOF/`Interrupt`
    debug dump (reason or exception, backtrace, session/player/location state)
    printed before the always-on goodbye line.

Running with `ruby -d` (or setting `$DEBUG = true`) enables all 11.

## Example world walkthrough (`examples/example_world.rb`)

`examples/example_world.rb` is the repo's example world script. It uses
`require 'dmud'`, `include DMUD`, and strict keyword-argument constructors
across a `Realm` (`Trammell House`), one `Region` (`House`), five `Area`s,
four `Gate`s, one `Player` (`Leeroy Jenkins`), and a `Session`:

```mermaid
flowchart TB
    subgraph Realm["Realm: Trammell House"]
        subgraph Region["Region: House"]
            Lobby["Game Lobby (default_start: true)"]
            Foyer["Foyer"]
            GrandHall["Grand Hall"]
            Stairs["Stairs"]
            SecretRoom["Secret Room"]

            Lobby <-- "Front Door (Lobby: visible=false, enterable=false)" --> Foyer
            Foyer <-- "Grand Archway" --> GrandHall
            Foyer <-- "Spiral Staircase" --> Stairs
            Foyer <-- "Hidden Passage (Secret Room: visible=false, enterable=true)" --> SecretRoom
        end
    end
```

| Link | Gate name | Endpoint flags (non-default side) |
| --- | --- | --- |
| Game Lobby <-> Foyer | `Front Door` | Lobby: `visible: false, enterable: false` (one-way exit into house) |
| Foyer <-> Grand Hall | `Grand Archway` | Both sides default (`visible: true, enterable: true`) |
| Foyer <-> Stairs | `Spiral Staircase` | Both sides default (`visible: true, enterable: true`) |
| Foyer <-> Secret Room | `Hidden Passage` | Secret Room: `visible: false, enterable: true` (hidden but enterable) |

On startup, `Session.new(player: player, realm: realm)` resolves the starting
`Area` to `Game Lobby` (via `realm.default_start_area`), emits its room
description immediately, and lists `Foyer` under `Exits:`. `move foyer`
steps through the `Front Door` into the `Foyer`. From the `Foyer`, `Exits:`
lists only `Grand Hall` and `Stairs`; `move game lobby` refuses cleanly
because the Lobby side is `enterable: false`, while `move secret room`
succeeds because the Secret Room side is `enterable: true`. See the exact
captured transcript in the [README](../README.md#commands-you-can-type-today).

## A note on constructor arguments

All Milestone 1 constructors (`Realm.new`, `Region.new`, `Area.new`,
`Gate.new`, `MobileObject.new` and its subclasses, `Session.new`) now use
strict Ruby keyword arguments ([#11](https://github.com/dtrammell/dmud/issues/11),
resolved). Passing positional or unknown keyword arguments raises
`ArgumentError`. `DMUDObject.new` takes no arguments.
