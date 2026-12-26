# DMUD — Test Case Design: Issue #32 Milestone 1 (Realm, Tier Schema, Strict Keyword DSL, & Safe Stateless Gates)

SE run #1697, Step 3 (Quality Assurance), **revised per Step 4 review**
(Project Leadership, 2026-12-26). This is a **test design document**,
not an implementation. No minitest code lives here; the runnable suite will
live under `test/` and run via `rake test`, per the agreed design in
[#32](https://github.com/dtrammell/dmud/issues/32) (bundling
[#11](https://github.com/dtrammell/dmud/issues/11),
[#12](https://github.com/dtrammell/dmud/issues/12),
[#13](https://github.com/dtrammell/dmud/issues/13),
[#14](https://github.com/dtrammell/dmud/issues/14), and
[#17](https://github.com/dtrammell/dmud/issues/17)).

- **Base commit:** `09fd966c4cbda12900e9b3d10c64e3c96294ef54`
- **Branch:** `feature/issue-32-milestone-1-core-dsl`
- **Target output:** `tests/TEST-CASES-ISSUE-32.md`

Every expected result below is derived from:
- **AC-1..AC-7:** acceptance criteria in `dtrammell/dmud#32`
- **RULING Q1–Q6:** validated Step 1 rulings in `dtrammell/dmud#32`
- **Step 2 Design:** Agreed Solution Design comment on `dtrammell/dmud#32`
- **RULING H1–H4:** binding Step 4 Project Leadership rulings (Section H)
- **Issue #11/#12/#13/#14/#17:** bundled issue bodies and ruling comments
- **DESIGN.md §1–§3:** settled target architecture in `docs/DESIGN.md`
- **Unchanged:** documented behavior in `docs/ARCHITECTURE.md` / `test/` not altered by Milestone 1

Zero open questions and zero speculative hedges remain; all four items
raised at Step 3 are resolved by **RULING H1–H4** in Section H.

---

## Conventions & Test Fixtures

- **Milestone 1 Fixture World (`fixture_world`):** an in-process world built with
  `DMUD::*` keyword APIs (no auto-starting `Session`):
  - `DMUD::Realm` named `"Aethelgard"` with:
    - `rules: { combat: :turn_based, max_inventory_depth: 4 }`
    - `setting_schema:` using **non-identity `Rational` and multi-type values**
      (so default-fallthrough or `1.0`-identity bugs cannot pass silently):
      - `gravity: { type: Numeric, default: 1.25r, range: 0.25r..3.75r, area_override: true }`
      - `ambient_temp: { type: Integer, default: 68, range: -40..120, area_override: false }`
      - `lighting: { type: Symbol, default: :dim, in: [:dark, :dim, :bright], area_override: true }`
      - `pvp_enabled: { type: :boolean, default: true, area_override: true }`
      - `biome_tag: { type: String, default: 'temperate', area_override: true }`
    - `blocked_gate_message: 'A shimmering ward bars the passage.'` (non-default;
      separate tests verify the default literal `'A mysterious barrier prevents you from passing.'`)
  - `DMUD::Region` named `"House"` (`realm: realm`, `settings: { gravity: 2.5r, ambient_temp: 72 }`)
  - `DMUD::Area`s under `House`:
    - `Game Lobby` (`default_start: true`)
    - `Foyer` (`settings: { gravity: 0.75r }`)
    - `Grand Hall`
    - `Stairs`
    - `Secret Room`
  - `DMUD::Gate`s:
    - `Front Door`: `lobby.add_gate(front_door, visible: false, enterable: false)` and
      `foyer.add_gate(front_door, visible: true, enterable: true)`
    - `Grand Archway`: `foyer` <-> `grand_hall` (both visible & enterable)
    - `Spiral Staircase`: `foyer` <-> `stairs` (both visible & enterable)
    - `Hidden Passage`: `foyer` (visible & enterable) <-> `secret_room` (`visible: false, enterable: true`)
  - `DMUD::Player` named `"Leeroy Jenkins"` placed in `foyer` (or `lobby` where spawn/one-way tests begin in Lobby).
- **Bare-area-name ban:** subprocess tests asserting current location must match
  exact `"Location: <name>"` lines (stripping ` (ID:...)` when `$DEBUG` is on),
  never bare area-name substrings.
- **Subprocess timeouts:** `Session#start` retains its per-turn `sleep 1` (#16 out
  of scope), so every real-subprocess test uses a generous ~30s timeout.
- **Shared interactive input seam (`RULING H4`):** `Player#prompt_input(prompt, add_history: false)`
  is the single line-reader used by both `Player#query` (`add_history: true`) and
  the `>2`-area `Gate` destination choice menu (`add_history: false`). When
  `$stdout.tty?` is true it delegates to `Reline.readline(prompt, add_history)`;
  otherwise it executes `print prompt; line = $stdin.gets; puts; line`. Minitest
  can drive both command entry and `>2`-area menu selection deterministically
  by stubbing `Player#prompt_input` (or `Reline.readline` with `FakeTTY`) without
  Reline ENOTTY noise.
- **Automated vs. Manual:** "automated minitest" belongs under `test/` and runs
  unattended under `rake test`. "manual check" covers diff/doc/staging gates.

---

## A. Namespace & Gem Layout (AC-1, Q5)

### TC-1697-001 — All 11 DMUD classes are defined under `module DMUD`
- **Covers:** AC-1, Q5, Step 2 Design §1
- **Type:** automated minitest (subprocess)
- **Setup:** fresh Ruby process `ruby -Ilib -rdmud -e ...`
- **Input:** check `DMUD.const_defined?(name, false)` and superclass chain for
  `DMUDObject`, `Realm`, `Region`, `Area`, `Gate`, `MobileObject`, `NPC`,
  `MOB`, `Item`, `Player`, `Session`
- **Expected:** exit 0; all 11 constants exist directly under `DMUD`;
  `Realm`, `Region`, `Area`, `Gate`, `MobileObject`, `Session` inherit from
  `DMUD::DMUDObject`; `NPC`, `MOB`, `Item`, `Player` inherit from
  `DMUD::MobileObject`. Derivation: AC-1 & Step 2 Design §1–§2.

### TC-1697-002 — `require 'dmud'` defines zero top-level global constants
- **Covers:** AC-1, Q5
- **Type:** automated minitest (subprocess)
- **Setup:** fresh Ruby process `ruby -Ilib -rdmud -e ...` (without `include DMUD`)
- **Input:** evaluate `Object.const_defined?(c, false)` for each of
  `:DMUDObject`, `:Realm`, `:Region`, `:Area`, `:Gate`, `:MobileObject`,
  `:NPC`, `:MOB`, `:Item`, `:Player`, `:Session`
- **Expected:** exit 0; every single check returns `false`. Derivation: AC-1
  verbatim ("`require 'dmud'` defines no top-level global `Area`, `Gate`,
  `Item`, `Player`, `Region`, `Realm`, or `Session` constants").

### TC-1697-003 — `include DMUD` exposes all classes cleanly for world scripts
- **Covers:** AC-1, Q5, Step 2 Design §1
- **Type:** automated minitest (subprocess)
- **Setup:** fresh Ruby process `ruby -Ilib -rdmud -e "include DMUD; ..."`
- **Input:** compare `Realm.equal?(DMUD::Realm)`, `Region.equal?(DMUD::Region)`,
  `Area.equal?(DMUD::Area)`, `Gate.equal?(DMUD::Gate)`,
  `Player.equal?(DMUD::Player)`, `Session.equal?(DMUD::Session)`,
  `Item.equal?(DMUD::Item)`, `NPC.equal?(DMUD::NPC)`, `MOB.equal?(DMUD::MOB)`
- **Expected:** exit 0; all comparisons return `true`. Derivation: Q5 & Step 2 Design §1.

### TC-1697-004 — `lib/dmud/realm.rb` exists and `lib/dmud.rb` requires all 8 files via `require_relative`
- **Covers:** AC-1, Step 2 Design §1
- **Type:** automated minitest (static check)
- **Setup:** inspect `lib/dmud/realm.rb` and `lib/dmud.rb`
- **Input:** check file existence and `require_relative` lines in `lib/dmud.rb`
- **Expected:** `lib/dmud/realm.rb` exists; `lib/dmud.rb` contains
  `require_relative 'dmud/<stem>'` for all 8 stems (`dmud_object`, `realm`,
  `region`, `area`, `gate`, `mobile_object`, `player`, `session`), with
  `dmud/realm` required after `dmud/dmud_object`; zero `require './...'` lines.
  Derivation: Step 2 Design §1 + Unchanged `GemLayoutTest`.

### TC-1697-005 — `examples/example_world.rb` uses `require 'dmud'` and `include DMUD`
- **Covers:** AC-1, Q5, Step 2 Design §1
- **Type:** automated minitest (static check)
- **Setup:** read `examples/example_world.rb`
- **Input:** scan for `require 'dmud'` and `include DMUD`
- **Expected:** contains `require 'dmud'` followed by `include DMUD`; contains
  no `require_relative` calls for individual `lib/dmud/*.rb` files and no
  `game_entrance` references. Derivation: AC-1 & Step 2 Design §1.

### TC-1697-006 — `DMUD::MobileObject` class name is preserved (no `MovableObject`)
- **Covers:** AC-1, Unchanged #9/#21
- **Type:** automated minitest
- **Setup:** `require_relative '../lib/dmud'`
- **Input:** check `DMUD.const_defined?(:MobileObject)` and `DMUD.const_defined?(:MovableObject)`
- **Expected:** `DMUD::MobileObject` is defined; `DMUD::MovableObject` and
  `::MovableObject` are not defined. Derivation: Unchanged `TC-1502-007` under `module DMUD`.

### TC-1697-007 — Packaged gem ships `lib/dmud/realm.rb` and enforces namespace isolation outside repo
- **Covers:** AC-1, AC-7
- **Type:** automated minitest (subprocess)
- **Setup:** `gem build dmud.gemspec` + `gem install --install-dir <tmp> --no-document`;
  run from an unrelated temp `cwd`
- **Input:** `ruby -e "require 'dmud'; raise if Object.const_defined?(:Realm, false); puts DMUD::Realm.new(name: 'Pkg').id"`
- **Expected:** exit 0; stdout is a valid UUID string; `DMUD::Realm` loads from
  the installed gem without top-level constant leakage. Derivation: AC-1 + packaging seam.

### TC-1697-008 — Double `require 'dmud'` is idempotent under `module DMUD`
- **Covers:** AC-1
- **Type:** automated minitest
- **Setup:** `require_relative '../lib/dmud'` already loaded
- **Input:** call `require_relative '../lib/dmud'` a second time
- **Expected:** returns `false`; all `DMUD::*` constants remain identical.
  Derivation: Unchanged `TC-1502-015` under `module DMUD`.

---

## B. `DMUD::Realm`, Hierarchy, Cross-Realm Rejection, & Schema-Bounded Tier Settings (AC-2, Q2, Q6)

### TC-1697-009 — `DMUD::Realm.new` default attribute values
- **Covers:** AC-2, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `realm = DMUD::Realm.new`
- **Input:** inspect `id`, `metadata`, `rules`, `setting_schema`,
  `blocked_gate_message`, `regions`, `default_start_area`
- **Expected:** `id` is a UUID string; `metadata[:name] == 'New Realm'`;
  `metadata[:description] == ''`; `rules == {}`; `setting_schema == {}`;
  `blocked_gate_message == 'A mysterious barrier prevents you from passing.'`;
  `regions == []`; `default_start_area.nil?` is `true`. Derivation: Step 2 Design §2.

### TC-1697-010 — `Realm#rules` and `Realm#setting_schema` are deep-frozen on construction
- **Covers:** AC-2, Q6, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** construct `Realm` with nested `rules: { combat: { dice: [1, 6] } }`
  and `setting_schema: { lighting: { type: Symbol, default: :dim, in: [:dark, :dim, :bright], area_override: true } }`
- **Input:** attempt mutations:
  1. `realm.rules[:new_rule] = true`
  2. `realm.rules[:combat][:dice] << 20`
  3. `realm.setting_schema[:extra] = {}`
  4. `realm.setting_schema[:lighting][:default] = :bright`
  5. `realm.setting_schema[:lighting][:in] << :blinding`
- **Expected:** every mutation raises `FrozenError`; `frozen?` is `true` on
  `realm.rules`, nested hashes/arrays in `rules`, `realm.setting_schema`,
  each schema entry hash, and each `in:` collection. Derivation: Q6 & Step 2 Design §2.

### TC-1697-011 — Mutating caller's input hashes after `Realm.new` cannot alter frozen `Realm` state
- **Covers:** AC-2, Q6 (adversarial aliasing)
- **Type:** automated minitest
- **Setup:** create local `rules_input = { mode: { strict: true } }` and
  `schema_input = { lighting: { type: Symbol, default: :dim, in: [:dark, :dim], area_override: false } }`;
  pass into `DMUD::Realm.new(name: 'Iso', rules: rules_input, setting_schema: schema_input)`
- **Input:** attempt to mutate `rules_input[:mode][:strict] = false` and `schema_input[:lighting][:in] << :neon`
- **Expected:** either the caller mutation raises `FrozenError` (frozen in place)
  OR succeeds on the caller's copy while `realm.rules[:mode][:strict] == true`
  and `realm.setting_schema[:lighting][:in] == [:dark, :dim]` remain untouched
  and frozen. In no case may `realm.rules` or `realm.setting_schema` change.
  Derivation: AC-2 immutability invariant.

### TC-1697-012 — Invalid `setting_schema` definitions rejected at `Realm.new`
- **Covers:** AC-2, Step 2 Design §2 (adversarial schema validation)
- **Type:** automated minitest (parameterized)
- **Setup:** none
- **Input:** construct `DMUD::Realm.new(name: 'Bad', setting_schema: ...)` for each invalid case:
  1. non-Symbol key (`'gravity' => { type: Numeric, default: 1.0r }`)
  2. non-Hash entry (`gravity: 1.0r`)
  3. missing `:type` (`gravity: { default: 1.0r }`)
  4. missing `:default` (`gravity: { type: Numeric }`)
  5. invalid `:type` (`gravity: { type: :bogus, default: 1 }`)
  6. default fails `:type` (`gravity: { type: Integer, default: 'high' }` and `flag: { type: :boolean, default: 1 }`)
  7. default outside `:range` (`gravity: { type: Numeric, default: 5.0r, range: 0.25r..3.75r }`)
  8. default outside `:in` (`lighting: { type: Symbol, default: :neon, in: [:dark, :dim] }`)
  9. non-Range `:range` (`gravity: { type: Numeric, default: 1, range: [0, 2] }`)
  10. non-Enumerable `:in` (`lighting: { type: Symbol, default: :dim, in: :dim }`)
  11. non-boolean `:area_override` (`gravity: { type: Numeric, default: 1, area_override: 'yes' }`)
- **Expected:** every case raises `ArgumentError`. Derivation: Step 2 Design §2
  ("Invalid schema definitions at `Realm.new` raise `ArgumentError`").

### TC-1697-013 — All 5 schema types (`Numeric`, `Integer`, `Symbol`, `String`, `:boolean`) accept valid values and reject type mismatches
- **Covers:** AC-2, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `Realm` with schema entries for `Numeric`, `Integer`, `Symbol`,
  `String`, and `:boolean` (all `area_override: true`), plus a `Region` and `Area`
- **Input:**
  - Valid sets: `Numeric` accepts `Rational` (`1.5r`), `Integer` (`2`), `Float` (`1.5`);
    `Integer` accepts `42`; `Symbol` accepts `:bright`; `String` accepts `'alpine'`;
    `:boolean` accepts `true` and `false`.
  - Invalid sets: `Numeric` rejects `'1.5'`; `Integer` rejects `1.5r` and `1.5`;
    `Symbol` rejects `'bright'`; `String` rejects `:alpine`; `:boolean` rejects
    `nil`, `0`, `1`, `'true'`, `'false'`.
- **Expected:** every valid value succeeds; every invalid value raises `ArgumentError`.
  Derivation: Step 2 Design §2.

### TC-1697-014 — Non-identity `Rational` `range:` BVA (exact min/max pass; min-epsilon/max+epsilon reject)
- **Covers:** AC-2, Q6, DESIGN.md §4 (exact `Rational` discipline)
- **Type:** automated minitest
- **Setup:** `Realm` with `gravity: { type: Numeric, default: 1.25r, range: 0.25r..3.75r, area_override: true }`;
  `Region` with `gravity: 2.5r`; `Area` with `gravity: 0.75r`
- **Input:** test `area.set_setting(:gravity, val)` for:
  - `0.25r` (exact min) -> passes, `effective_setting(:gravity) == 0.25r`
  - `3.75r` (exact max) -> passes, `effective_setting(:gravity) == 3.75r`
  - `0.24r` (just below min) -> raises `ArgumentError`
  - `3.76r` (just above max) -> raises `ArgumentError`
- **Expected:** exact inclusive bounds succeed and return exact `Rational` values;
  out-of-bounds values raise `ArgumentError`. Derivation: Step 2 Design §2 + BVA.

### TC-1697-015 — Exclusive `Range` (`0.25r...3.75r`) enforces `Range#cover?` upper bound
- **Covers:** AC-2, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `Realm` with `gravity: { type: Numeric, default: 1.25r, range: 0.25r...3.75r, area_override: true }`
- **Input:** `region.set_setting(:gravity, 3.74r)` vs `region.set_setting(:gravity, 3.75r)`
- **Expected:** `3.74r` passes; `3.75r` raises `ArgumentError`. Derivation: Step 2 Design §2 (`range.cover?(val)`).

### TC-1697-016 — `in:` enum set accepts declared members and rejects outsiders
- **Covers:** AC-2, Q6, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `fixture_world` (`lighting: { type: Symbol, default: :dim, in: [:dark, :dim, :bright], area_override: true }`)
- **Input:** `foyer.set_setting(:lighting, :dark)`, `foyer.set_setting(:lighting, :bright)`,
  then `foyer.set_setting(:lighting, :blinding)` and `foyer.set_setting(:lighting, 'dark')`
- **Expected:** `:dark` and `:bright` succeed; `:blinding` and `'dark'` raise `ArgumentError`.
  Derivation: Q6 & Step 2 Design §2.

### TC-1697-017 — `area_override: false` (and omitted default) blocks `Area` override while allowing `Region` override
- **Covers:** AC-2, Q6, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `fixture_world` (`ambient_temp` has `area_override: false`; plus a schema entry omitting `:area_override` entirely)
- **Input:**
  1. `region.set_setting(:ambient_temp, 55)` -> succeeds
  2. `DMUD::Area.new(name: 'Freezer', region: region, settings: { ambient_temp: 10 })`
  3. `foyer.set_setting(:ambient_temp, 10)`
  4. `foyer.set_setting(:default_no_override_key, ...)`
- **Expected:** step 1 succeeds; steps 2, 3, and 4 all raise `ArgumentError`.
  Derivation: Step 2 Design §2 (`area_override: false` default; `Area` requires `area_override == true`).

### TC-1697-018 — 3-tier `effective_setting(key)` resolution (`Area -> Region -> Realm default`) with non-identity `Rational`s
- **Covers:** AC-2, Q6, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `Realm` with `gravity` default `1.25r` (`0.25r..3.75r`, `area_override: true`):
  - `region_default` (no override) -> `area_r1` (no override)
  - `region_heavy` (`settings: { gravity: 2.5r }`) -> `area_r2_inherit` (no override), `area_r2_light` (`settings: { gravity: 0.75r }`)
- **Input:** call `effective_setting(:gravity)` on `region_default`, `area_r1`,
  `region_heavy`, `area_r2_inherit`, `area_r2_light`
- **Expected:** returns `1.25r`, `1.25r`, `2.5r`, `2.5r`, `0.75r` respectively
  (all `Rational`, exact equality). Derivation: AC-2 & Q6.

### TC-1697-019 — Falsy `:boolean` `false` override is NOT shadowed by truthy parent/default (adversarial `||` trap)
- **Covers:** AC-2, Q6 (adversarial falsy-value edge case)
- **Type:** automated minitest
- **Setup:** `Realm` with `pvp_enabled: { type: :boolean, default: true, area_override: true }`;
  `region_safe` with `settings: { pvp_enabled: false }`;
  `area_inherit` (no override under `region_safe`);
  `area_arena` with `settings: { pvp_enabled: true }` under `region_safe`;
  `region_pvp` (inherits `true`) -> `area_sanctuary` with `settings: { pvp_enabled: false }`
- **Input:** call `effective_setting(:pvp_enabled)` on each
- **Expected:** `region_safe => false`, `area_inherit => false`, `area_arena => true`,
  `region_pvp => true`, `area_sanctuary => false`. Derivation: AC-2 + `Hash#key?` semantics.

### TC-1697-020 — Runtime `Region#set_setting` propagates to inheriting child `Area`s without clobbering overridden `Area`s
- **Covers:** AC-2, Q6, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `region_heavy` (`gravity: 2.5r`), `area_inherit` (unset), `area_override` (`gravity: 0.75r`)
- **Input:** `region_heavy.set_setting(:gravity, 3.0r)`
- **Expected:** `region_heavy.effective_setting(:gravity) == 3.0r`;
  `area_inherit.effective_setting(:gravity) == 3.0r`;
  `area_override.effective_setting(:gravity) == 0.75r`. Derivation: Q6.

### TC-1697-021 — Runtime `Area#set_setting` updates only that `Area` (isolated from siblings & parent `Region`)
- **Covers:** AC-2, Q6
- **Type:** automated minitest
- **Setup:** `region_heavy` (`gravity: 2.5r`), `area_a`, `area_b` (both initially inheriting)
- **Input:** `area_a.set_setting(:gravity, 0.5r)`
- **Expected:** `area_a.effective_setting(:gravity) == 0.5r`;
  `area_b.effective_setting(:gravity) == 2.5r`;
  `region_heavy.effective_setting(:gravity) == 2.5r`. Derivation: Q6.

### TC-1697-022 — Failed `set_setting` leaves prior setting state completely unmutated
- **Covers:** AC-2 (atomicity on rejection)
- **Type:** automated minitest
- **Setup:** `area` with `gravity: 0.75r` and `region` with `ambient_temp: 72`
- **Input:** attempt `area.set_setting(:gravity, 9.0r)`, `area.set_setting(:ambient_temp, 50)`,
  `area.set_setting(:nonexistent, 1)`, `region.set_setting(:ambient_temp, 'cold')`
- **Expected:** every call raises `ArgumentError`; afterwards
  `area.effective_setting(:gravity) == 0.75r` and
  `region.effective_setting(:ambient_temp) == 72`. Derivation: AC-2 & Q6.

### TC-1697-023 — `effective_setting` raises `ArgumentError` on unknown keys
- **Covers:** AC-2, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `fixture_world`
- **Input:** `house.effective_setting(:mana_density)` and `foyer.effective_setting(:mana_density)`
- **Expected:** both raise `ArgumentError`. Derivation: Step 2 Design §2.

### TC-1697-024 — `Region#settings` and `Area#settings` cannot bypass validation via direct hash mutation
- **Covers:** AC-2, Step 2 Design §2 (adversarial bypass)
- **Type:** automated minitest
- **Setup:** `fixture_world`
- **Input:** attempt `house.settings[:gravity] = 999r` and `foyer.settings[:ambient_temp] = -999`
- **Expected:** raises `FrozenError` (per Step 2 Design §2: frozen copy/reader),
  and `effective_setting` remains unchanged. Derivation: Step 2 Design §2.

### TC-1697-025 — `Region.new` requires a non-nil `DMUD::Realm`
- **Covers:** AC-2, Q2, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** none
- **Input:** `DMUD::Region.new(name: 'Orphan')`, `DMUD::Region.new(name: 'Orphan', realm: nil)`,
  `DMUD::Region.new(name: 'Orphan', realm: 'not a realm')`
- **Expected:** all three raise `ArgumentError`. Derivation: Q2 & Step 2 Design §2.

### TC-1697-026 — `Area.new` requires a non-nil `DMUD::Region`
- **Covers:** AC-2, Q2, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** valid `realm = DMUD::Realm.new(name: 'R')`
- **Input:** `DMUD::Area.new(name: 'Orphan')`, `DMUD::Area.new(name: 'Orphan', region: nil)`,
  `DMUD::Area.new(name: 'Orphan', region: realm)`, `DMUD::Area.new(name: 'Orphan', region: 'House')`
- **Expected:** all four raise `ArgumentError`. Derivation: Q2 & Step 2 Design §2.

### TC-1697-027 — Valid `Realm -> Region -> Area` construction auto-registers and exposes `region`/`realm` readers
- **Covers:** AC-2, Q2, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `realm = DMUD::Realm.new(name: 'R')`; `region = DMUD::Region.new(name: 'Reg', realm: realm)`;
  `area = DMUD::Area.new(name: 'Room', region: region)`
- **Input:** inspect `realm.regions`, `region.realm`, `region.areas`, `area.region`, `area.realm`
- **Expected:** `realm.regions == [region]`; `region.realm.equal?(realm)`;
  `region.areas == [area]`; `area.region.equal?(region)`; `area.realm.equal?(realm)`.
  Derivation: Q2 & Step 2 Design §2.

### TC-1697-028 — `Realm#add_region` is idempotent and rejects wrong types or foreign-`Realm` regions
- **Covers:** AC-2, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `realm_a`, `realm_b`, `region_a` (in `realm_a`), `region_b` (in `realm_b`)
- **Input:**
  1. `realm_a.add_region(region_a)` (already registered at `Region.new`)
  2. `realm_a.add_region('not a region')`
  3. `realm_a.add_region(region_b)`
- **Expected:** step 1 returns `true` and `realm_a.regions.count == 1` (no duplicate);
  steps 2 and 3 raise `ArgumentError` and leave `realm_a.regions == [region_a]`.
  Derivation: Step 2 Design §2.

### TC-1697-029 — `Region#add_area` is idempotent and rejects wrong types or foreign-`Region` areas
- **Covers:** AC-2, Step 2 Design §2 (supersedes legacy `TC-1502-022` duplicate-add behavior)
- **Type:** automated minitest
- **Setup:** `realm`, `region_1`, `region_2`, `area_1` (in `region_1`), `area_2` (in `region_2`)
- **Input:**
  1. `region_1.add_area(area_1)` (already registered at `Area.new`)
  2. `region_1.add_area('not an area')`
  3. `region_1.add_area(area_2)`
- **Expected:** step 1 returns `true` and `region_1.areas.count == 1` (deduplicated);
  steps 2 and 3 raise `ArgumentError` and leave `region_1.areas == [area_1]`.
  Derivation: Step 2 Design §2.

### TC-1697-030 — Intra-`Realm`, cross-`Region` `Gate` links and traverses cleanly
- **Covers:** AC-2, DESIGN.md §1 ("Gate boundary law")
- **Type:** automated minitest
- **Setup:** one `Realm`, two `Region`s (`surface` and `caverns`), `courtyard` in `surface`,
  `well_shaft` in `caverns`, `Gate.new(name: 'Well Rope')`
- **Input:** `courtyard.add_gate(gate)`, `well_shaft.add_gate(gate)`; move `Player` from `courtyard` to `well_shaft`
- **Expected:** both `add_gate` calls succeed; traversal succeeds; `player.location == well_shaft`;
  `player.location.region == caverns`; `player.location.realm == courtyard.realm`.
  Derivation: DESIGN.md §1.

### TC-1697-031 — Cross-`Realm` `Gate` rejected via `Area#add_gate` with zero mutation on either side
- **Covers:** AC-2, Q2, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `area_a` in `realm_a`, `area_b` in `realm_b`, `gate = DMUD::Gate.new(name: 'Rift')`;
  `area_a.add_gate(gate)`
- **Input:** `area_b.add_gate(gate)`
- **Expected:** raises `ArgumentError`; afterwards `area_b.gates` is `[]`,
  `gate.areas.map { |e| e[:object] } == [area_a]`, and `area_a.gates == [gate]`.
  Derivation: Q2 & Step 2 Design §2 ("without mutating either `@gates` or `gate.areas`").

### TC-1697-032 — Cross-`Realm` `Gate` rejected via `Gate#add_area` with zero mutation
- **Covers:** AC-2, Q2, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `area_a` in `realm_a`, `area_b` in `realm_b`, `gate = DMUD::Gate.new(name: 'Rift')`;
  `gate.add_area(area_a)`
- **Input:** `gate.add_area(area_b)`
- **Expected:** raises `ArgumentError`; `gate.areas.map { |e| e[:object] } == [area_a]`.
  Derivation: Step 2 Design §2.

### TC-1697-033 — 3-way cross-`Realm` `Gate` rejects foreign 3rd `Area` without disturbing existing 2 links
- **Covers:** AC-2, Q2 (adversarial multi-area boundary)
- **Type:** automated minitest
- **Setup:** `area_a1`, `area_a2` in `realm_a` linked via `portal`; `area_b1` in `realm_b`
- **Input:** `area_b1.add_gate(portal)`
- **Expected:** raises `ArgumentError`; `portal.areas.size == 2`; `area_b1.gates` is `[]`.
  Derivation: Q2 & Step 2 Design §2.

### TC-1697-034 — `Realm#blocked_gate_message` accepts custom non-default flavor string
- **Covers:** AC-2, AC-6, Issue #14, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `realm = DMUD::Realm.new(name: 'Orbital', blocked_gate_message: 'Emergency bulkheads seal the corridor.')`
- **Input:** read `realm.blocked_gate_message`
- **Expected:** equals `'Emergency bulkheads seal the corridor.'`.
  Derivation: Step 2 Design §2 & DESIGN.md §3.

---

## C. Strict Keyword-Only DSL (AC-3, #11, Q1)

### TC-1697-035 — Keyword construction happy paths (arbitrary keyword order) for `Realm`, `Region`, `Area`, `Gate`
- **Covers:** AC-3, #11, Q1, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** none
- **Input:** construct each with reversed keyword order:
  - `DMUD::Realm.new(blocked_gate_message: 'Wall.', description: 'Desc', name: 'R', rules: {}, setting_schema: {})`
  - `DMUD::Region.new(description: 'RegDesc', realm: realm, name: 'Reg', settings: {})`
  - `DMUD::Area.new(default_start: true, description: 'ADesc', region: region, name: 'Start', settings: {})`
  - `DMUD::Gate.new(locked: true, traversable: false, visible: false, description: 'GDesc', name: 'Door')`
- **Expected:** all attributes match the supplied keywords regardless of order.
  Derivation: #11 ("Order no longer matters") & Step 2 Design §2.

### TC-1697-036 — Keyword construction happy paths (arbitrary keyword order) for `MobileObject`, `NPC`, `MOB`, `Item`, `Player`
- **Covers:** AC-3, #11, Q1, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** valid `area`
- **Input:** construct each class passing `description:`, `location:`, `name:`,
  `movable:`, `carryable:` in non-standard order (and also with defaults only: `name:`, `location:`)
- **Expected:** every class binds `metadata[:name]`, `metadata[:description]`,
  `location`, `movable`, and `carryable` accurately; subclass defaults hold
  when `carryable:` is omitted (`Item => true`, `NPC/MOB/Player => false`,
  `MobileObject => true`). Derivation: AC-3, AC-6, Step 2 Design §2.

### TC-1697-037 — Keyword construction happy path for `Session.new`
- **Covers:** AC-3, #11, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `realm`, `region`, `lobby` (`default_start: true`), `foyer`, `player`
- **Input:** `DMUD::Session.new(autostart: false, name: 'Test Sess', realm: realm, start_location: foyer, player: player)`
- **Expected:** returns `DMUD::Session` instance without entering blocking `start`
  loop; `session.metadata[:name] == 'Test Sess'`; `session.player.equal?(player)`;
  `player.location.equal?(foyer)`. Derivation: Step 2 Design §2.

### TC-1697-038 — Helper keyword happy paths: `Area#add_gate`, `Gate#add_area`, `MobileObject#move`
- **Covers:** AC-3, #11, Step 2 Design §2, RULING H1
- **Type:** automated minitest
- **Setup:** `area_a`, `area_b`, `area_c`, `gate`, `portal`, `mob`
- **Input:**
  - `area_a.add_gate(gate, enterable: false, visible: false)`
  - `gate.add_area(area_b, enterable: true, visible: false)`
  - `mob.move(portal, destination: area_c)`
- **Expected:** all succeed with 1 required positional target object (`gate`/`area`)
  and strict keyword options applied regardless of keyword order; `gate.areas`
  entries record the exact `:visible` and `:enterable` flags; `mob.location == area_c`.
  Derivation: Step 2 Design §2 & **RULING H1**.

### TC-1697-039 — Adversarial positional arguments rejected on `Realm`, `Region`, `Area`, `Gate`
- **Covers:** AC-3, #11, Q1
- **Type:** automated minitest (parameterized)
- **Setup:** valid `realm`, `region`
- **Input:**
  1. `DMUD::Realm.new('Aethelgard')`
  2. `DMUD::Region.new('House', realm)`
  3. `DMUD::Region.new('House')`
  4. `DMUD::Area.new('Foyer', region, 'Desc')`
  5. `DMUD::Area.new('Foyer')`
  6. `DMUD::Gate.new('Front Door')`
- **Expected:** every single call raises `ArgumentError`. Derivation: Q1 & AC-3
  ("positional arguments or unknown keywords raise `ArgumentError`").

### TC-1697-040 — Adversarial positional arguments rejected on `MobileObject`, `NPC`, `MOB`, `Item`, `Player`
- **Covers:** AC-3, #11, Q1
- **Type:** automated minitest (parameterized)
- **Setup:** valid `area`
- **Input:**
  1. `DMUD::MobileObject.new('Thing', area)`
  2. `DMUD::NPC.new('Bob', area)`
  3. `DMUD::MOB.new('Rat', area)`
  4. `DMUD::Item.new('Sword', area, 'Sharp')`
  5. `DMUD::Player.new('Leeroy Jenkins', area)`
- **Expected:** every single call raises `ArgumentError`. Derivation: Q1 & AC-3.

### TC-1697-041 — Adversarial positional arguments rejected on `Session.new`
- **Covers:** AC-3, #11, Q1
- **Type:** automated minitest
- **Setup:** valid `player`, `area`
- **Input:** `DMUD::Session.new(player, area)` and `DMUD::Session.new(player)`
- **Expected:** both raise `ArgumentError`. Derivation: Q1 & AC-3.

### TC-1697-042 — Adversarial positional option arguments rejected on `add_gate`, `add_area`, `move`
- **Covers:** AC-3, #11, Q1, Step 2 Design §2, RULING H1
- **Type:** automated minitest
- **Setup:** `area_a`, `area_b`, `gate`, `mob`
- **Input:**
  1. `area_a.add_gate(gate, false)` (legacy positional `visible`)
  2. `area_a.add_gate(gate, false, false)`
  3. `gate.add_area(area_a, false)` (legacy positional `visibility`)
  4. `mob.move(gate, area_b)` (positional `destination`)
- **Expected:** every single call raises `ArgumentError` (primary target object is
  positional; all option arguments are strict Ruby keywords). Derivation: Q1, AC-3,
  Step 2 Design §2, and **RULING H1**.

### TC-1697-043 — Adversarial unknown keywords rejected across every public constructor
- **Covers:** AC-3, #11, Q1
- **Type:** automated minitest (parameterized)
- **Setup:** valid `realm`, `region`, `area`, `player`
- **Input:** invoke each constructor with one unknown/misspelled/retired keyword:
  - `DMUD::Realm.new(name: 'R', bogus: 1)`
  - `DMUD::Region.new(name: 'Reg', realm: realm, desciption: 'typo')`
  - `DMUD::Area.new(name: 'A', region: region, proximity: :local)`
  - `DMUD::Gate.new(name: 'G', game_entrance: true)`
  - `DMUD::MobileObject.new(name: 'M', location: area, weight: 5)`
  - `DMUD::NPC.new(name: 'N', location: area, hostile: false)`
  - `DMUD::MOB.new(name: 'B', location: area, hp: 10)`
  - `DMUD::Item.new(name: 'I', location: area, stackable: true)`
  - `DMUD::Player.new(name: 'P', location: area, level: 1)`
  - `DMUD::Session.new(player: player, autostart: false, timeout: 5)`
- **Expected:** every single call raises `ArgumentError`. Derivation: #11 & AC-3.

### TC-1697-044 — Adversarial unknown keywords rejected on `add_gate`, `add_area`, `move`
- **Covers:** AC-3, #11, Q1, RULING H1
- **Type:** automated minitest
- **Setup:** `area_a`, `area_b`, `gate`, `mob`
- **Input:**
  1. `area_a.add_gate(gate, visable: false)`
  2. `gate.add_area(area_b, enterble: false)`
  3. `mob.move(gate, target: area_b)`
- **Expected:** all three raise `ArgumentError`. Derivation: #11, AC-3, and **RULING H1**.

### TC-1697-045 — Missing required keywords on `MobileObject` and subclasses raise `ArgumentError`
- **Covers:** AC-3, #11, Step 2 Design §2
- **Type:** automated minitest (parameterized across `MobileObject`, `NPC`, `MOB`, `Item`, `Player`)
- **Setup:** valid `area`
- **Input:** for each class: `.new`, `.new(name: 'X')`, `.new(location: area)`
- **Expected:** all 15 calls raise `ArgumentError`. Derivation: Step 2 Design §2
  ("requires `name:` and `location:`").

### TC-1697-046 — Invalid `location:` type on `MobileObject` and subclasses raises `ArgumentError`
- **Covers:** AC-3, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `realm`, `region`
- **Input:** `DMUD::MobileObject.new(name: 'X', location: nil)`,
  `DMUD::Player.new(name: 'P', location: 'Foyer')`,
  `DMUD::Item.new(name: 'Sword', location: region)`
- **Expected:** all three raise `ArgumentError`. Derivation: Step 2 Design §2
  ("requires `name:` and `location:` (`DMUD::Area`)").

### TC-1697-047 — `Session.new` requires a `DMUD::Player` for `player:`
- **Covers:** AC-3, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `area`, `npc = DMUD::NPC.new(name: 'Bob', location: area)`
- **Input:** `DMUD::Session.new(autostart: false)`,
  `DMUD::Session.new(player: nil, autostart: false)`,
  `DMUD::Session.new(player: npc, autostart: false)`
- **Expected:** all three raise `ArgumentError`. Derivation: Step 2 Design §2.

### TC-1697-048 — `DMUD::DMUDObject.new` generates unique UUIDs and rejects stray arguments
- **Covers:** AC-3, Unchanged `TC-1502-020/021`
- **Type:** automated minitest
- **Setup:** none
- **Input:** `a = DMUD::DMUDObject.new`, `b = DMUD::DMUDObject.new`,
  `DMUD::DMUDObject.new('extra')`, `DMUD::DMUDObject.new(name: 'extra')`
- **Expected:** `a.id` and `b.id` match UUID regex and `a.id != b.id`; both
  extra-argument calls raise `ArgumentError`. Derivation: AC-3 + Unchanged.

### TC-1697-049 — `MobileObject.new` registers object in `location.contents` cleanly and silently
- **Covers:** AC-5, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `area`; capture `$stdout`
- **Input:** `item = DMUD::Item.new(name: 'Lantern', location: area)`;
  `player = DMUD::Player.new(name: 'Leeroy Jenkins', location: area)`
- **Expected:** `area.contents` includes both `item` and `player` (each once,
  count == 1 per object); neither constructor prints `Location:` room-description
  spam to `$stdout`. Derivation: Step 2 Design §2.

### TC-1697-050 — `Area#enter` is idempotent on `@contents` membership
- **Covers:** AC-5, Step 2 Design §2 (seam between `MobileObject.new` placement and `Session#initialize` calling `Area#enter`)
- **Type:** automated minitest
- **Setup:** `player = DMUD::Player.new(name: 'Leeroy Jenkins', location: area)`
- **Input:** call `area.enter(player)` twice
- **Expected:** `area.contents.count(player) == 1`; `player.location.equal?(area)`;
  each `area.enter(player)` delivers `area.describe` to `player`.
  Derivation: Step 2 Design §2 ("without duplicate entries").

---

## D. Stateless `Gate`s (AC-4, #12)

### TC-1697-051 — `Gate` has no per-traversal instance variables before traversal
- **Covers:** AC-4, #12, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** freshly constructed `gate` linked between `area_a` and `area_b`
- **Input:** inspect `gate.instance_variables`
- **Expected:** contains none of `:@object`, `:@source_area`, `:@destination_area`.
  Derivation: AC-4 verbatim.

### TC-1697-052 — `Gate` has no per-traversal instance variables DURING traversal (in-hook probe)
- **Covers:** AC-4, #12, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** subclass `ProbeGate < DMUD::Gate` whose
  `gate_specific(object, source_area: nil, destination_area: nil)` captures
  `@observed_ivars = self.instance_variables.dup` during execution
- **Input:** traverse `ProbeGate` from `area_a` to `area_b`
- **Expected:** `observed_ivars` contains none of `:@object`, `:@source_area`,
  `:@destination_area`. Derivation: AC-4 verbatim ("absent before, during, and after traversal").

### TC-1697-053 — `Gate` has no per-traversal instance variables AFTER succeeding or failing traversals
- **Covers:** AC-4, #12
- **Type:** automated minitest
- **Setup:** `gate` linking `area_a` and `area_b`
- **Input:** run (a) a successful traversal, (b) a locked-gate failed traversal,
  (c) a `traversable = false` failed traversal, (d) an unenterable-endpoint failed traversal;
  inspect `gate.instance_variables` after each
- **Expected:** after every run, `gate.instance_variables` contains none of
  `:@object`, `:@source_area`, `:@destination_area`. Derivation: AC-4 & #12.

### TC-1697-054 — `gate_specific(object, source_area:, destination_area:)` receives exact traversal arguments across all arities
- **Covers:** AC-4, #12, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** subclass `RecordingGate < DMUD::Gate` recording
  `[object, source_area, destination_area]` on each call; test on:
  (1) 1-area loop gate, (2) 2-area gate, (3) 3-area gate with explicit `destination:`
- **Input:** traverse each gate with `player`
- **Expected:**
  - 1-area: `[player, start, start]`
  - 2-area: `[player, start, other]`
  - 3-area: `[player, hub, chosen]`
  Derivation: Step 2 Design §2 & §3.

### TC-1697-055 — `gate_specific` returning `false` aborts traversal atomically before leaving `source_area`
- **Covers:** AC-4, AC-6, Step 2 Design §2 & §3 step 6
- **Type:** automated minitest
- **Setup:** subclass `TollDenyingGate < DMUD::Gate` whose `gate_specific`
  sends `object.message('TOLL DENIED: no coin.')` and returns `false`
- **Input:** `result = player.move(toll_gate)` from `area_a` to `area_b`
- **Expected:** `result == false`; `player.location.equal?(area_a)`;
  `area_a.contents.include?(player) == true`; `area_b.contents.include?(player) == false`;
  captured messages include `'TOLL DENIED: no coin.'` and do NOT include
  `'You step through'` or `'Location: '`. Derivation: Step 2 Design §2 & §3 step 6.

### TC-1697-056 — `gate_specific` returning `nil` (default) or truthy allows traversal to commit
- **Covers:** AC-4, Step 2 Design §2 & §3 step 6
- **Type:** automated minitest
- **Setup:** (a) base `DMUD::Gate` (returns `nil`), (b) subclass returning `:ok`
- **Input:** traverse each from `area_a` to `area_b`
- **Expected:** both return `true`, move `player` into `area_b`, and remove
  `player` from `area_a.contents`. Derivation: Step 2 Design §2 ("If `gate_specific`
  explicitly returns `false`, traversal aborts").

### TC-1697-057 — Reentrant / nested traversal through the same `Gate` instance has zero cross-contamination
- **Covers:** AC-4, #12 (adversarial concurrency / reentrancy probe)
- **Type:** automated minitest
- **Setup:** `area_a` and `area_b` linked by a single `ReentrantGate < DMUD::Gate`
  instance; `player_1` starts in `area_a`, `player_2` starts in `area_b`.
  When `player_1` enters `gate_specific`, the hook triggers `player_2.move(self)`
  in the opposite direction before returning `true` for `player_1`.
- **Input:** `player_1.move(reentrant_gate)`
- **Expected:** `player_2.location.equal?(area_a)` and `area_a.contents.include?(player_2)`;
  `player_1.location.equal?(area_b)` and `area_b.contents.include?(player_1)`;
  `area_a.contents.include?(player_1) == false`; `area_b.contents.include?(player_2) == false`;
  `reentrant_gate.instance_variables` has none of `:@object`, `:@source_area`, `:@destination_area`.
  Derivation: #12 ("isn't reentrant: two players going through the same gate at the same time").

---

## E. Default Starting `Area` & Per-Endpoint `visible:` / `enterable:` (AC-5, #13, Q3)

### TC-1697-058 — `Gate@game_entrance` is completely removed
- **Covers:** AC-5, #13, Q3, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `gate = DMUD::Gate.new(name: 'Front Door')`
- **Input:** check `gate.respond_to?(:game_entrance)`, `gate.respond_to?(:game_entrance=)`,
  `gate.instance_variables`, and `DMUD::Gate.new(name: 'X', game_entrance: true)`
- **Expected:** both `respond_to?` return `false`; `:@game_entrance` absent from
  `gate.instance_variables`; keyword `game_entrance:` raises `ArgumentError`.
  Derivation: AC-5 & Q3.

### TC-1697-059 — `Area` `default_start:` defaults to `false` and `default_start: true` registers `Realm#default_start_area`
- **Covers:** AC-5, #13, Q3, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `realm`, `region`
- **Input:**
  1. `regular = DMUD::Area.new(name: 'Hall', region: region)`
  2. `spawn = DMUD::Area.new(name: 'Lobby', region: region, default_start: true)`
- **Expected:** `regular.default_start? == false` (and `regular.default_start == false`);
  `spawn.default_start? == true` (and `spawn.default_start == true`);
  `realm.default_start_area.equal?(spawn)`. Derivation: Step 2 Design §2.

### TC-1697-060 — Second `default_start: true` `Area` in the same `Realm` raises `ArgumentError` cleanly
- **Covers:** AC-5, #13, Q3, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `realm`, `region_1`, `region_2`; `spawn_1 = DMUD::Area.new(name: 'Lobby', region: region_1, default_start: true)`
- **Input:** attempt `DMUD::Area.new(name: 'Alt Spawn', region: region_2, default_start: true)`
  (and also in `region_1`)
- **Expected:** raises `ArgumentError`; `realm.default_start_area.equal?(spawn_1)`
  remains intact; rejected area is NOT left in `region_2.areas` or `region_1.areas`.
  Derivation: Q3 & Step 2 Design §2 ("at most one `default_start: true` `Area` per `Realm`").

### TC-1697-061 — Distinct `Realm`s can each register their own `default_start: true` `Area`
- **Covers:** AC-5, Q3 (positive isolation across Realms)
- **Type:** automated minitest
- **Setup:** `realm_a` -> `reg_a` -> `spawn_a` (`default_start: true`);
  `realm_b` -> `reg_b` -> `spawn_b` (`default_start: true`)
- **Input:** inspect `realm_a.default_start_area` and `realm_b.default_start_area`
- **Expected:** both construct without error; `realm_a.default_start_area.equal?(spawn_a)`;
  `realm_b.default_start_area.equal?(spawn_b)`. Derivation: Q3 & AC-5.

### TC-1697-062 — `Session.new(player:, realm:, autostart: false)` places new player into `realm.default_start_area` via `Area#enter`
- **Covers:** AC-5, Q3, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `realm` with `lobby` (`default_start: true`) and `other`; `player`
  constructed with `location: other` (or `location: lobby`); capture messages delivered to `player`
- **Input:** `DMUD::Session.new(player: player, realm: realm, autostart: false)`
- **Expected:** `player.location.equal?(lobby)`; `lobby.contents.include?(player) == true`;
  `lobby.contents.count(player) == 1`; initial `lobby.describe` (`"Location: Game Lobby"`)
  is delivered to `player`; if player started in `other`, `other.contents` no longer
  leaves a stale duplicate (or cleanly transfers/enters `lobby`).
  Derivation: AC-5 & Step 2 Design §2.

### TC-1697-063 — `Session.new(player:, start_location:, realm:, autostart: false)` honors explicit `start_location:` over `realm.default_start_area`
- **Covers:** AC-5, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `realm` with `lobby` (`default_start: true`) and `foyer`; `player`
- **Input:** `DMUD::Session.new(player: player, start_location: foyer, realm: realm, autostart: false)`
- **Expected:** `player.location.equal?(foyer)`; `foyer.contents.include?(player) == true`;
  `foyer.describe` (`"Location: Foyer"`) delivered to `player`. Derivation: Step 2 Design §2.

### TC-1697-064 — `Session.new(player:, autostart: false)` without `start_location:` or `realm.default_start_area` uses `player.location`
- **Covers:** AC-5, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `realm_no_default` (no `default_start: true` area); `foyer`; `player` at `foyer`
- **Input:** `DMUD::Session.new(player: player, realm: realm_no_default, autostart: false)`
  and `DMUD::Session.new(player: player, autostart: false)`
- **Expected:** both resolve starting area to `foyer`, keep `foyer.contents.include?(player) == true`
  (count == 1), and deliver `foyer.describe`. Derivation: Step 2 Design §2
  ("resolves starting `Area` from `start_location:` (or `realm.default_start_area` / `player.location`)").

### TC-1697-065 — Hidden-but-enterable endpoint (`visible: false, enterable: true`): omitted from `Exits:`, reachable by `move <name>`
- **Covers:** AC-5, #13, Q3
- **Type:** automated minitest
- **Setup:** `fixture_world` (`Secret Room` linked to `Hidden Passage` with `visible: false, enterable: true`); `player` in `Foyer`
- **Input:** inspect visible exits from `Foyer`, then execute `query_player(player, 'move secret room')`
- **Expected:** `'Secret Room'` is absent from visible exits; `move secret room`
  succeeds, moves `player` to `secret_room`, updates `foyer.contents` (removed)
  and `secret_room.contents` (added), emits `"You step through the Hidden Passage."`
  and `"Location: Secret Room"`. Derivation: AC-5 & Q3.

### TC-1697-066 — One-way hidden endpoint (`visible: false, enterable: false`): forward `Lobby -> Foyer` works; reverse `Foyer -> Game Lobby` refuses cleanly in place
- **Covers:** AC-5, #13, Q3 (replaces legacy bug-pinning `TC-1502-115`)
- **Type:** automated minitest
- **Setup:** `fixture_world` (`Front Door`: `Lobby` `visible: false, enterable: false`,
  `Foyer` `visible: true, enterable: true`); `player` starts in `Game Lobby`
- **Input:**
  1. `query_player(player, 'move foyer')`
  2. `query_player(player, 'move game lobby')`
- **Expected:**
  1. Step 1 succeeds: `player.location == foyer`, `foyer.contents.include?(player) == true`,
     `lobby.contents.include?(player) == false`, messages include `'Location: Foyer'`.
  2. Step 2 refuses cleanly: `player.location == foyer`, `foyer.contents.include?(player) == true`,
     `lobby.contents.include?(player) == false`; emits a non-empty refusal message;
     does NOT emit `'You step through'` and does NOT emit `'Location: Foyer'`
     (zero round-trip re-entry!). Derivation: AC-5, Q3, Issue #13.

### TC-1697-067 — One-way visible endpoint (`visible: true, enterable: false`): outgoing works, incoming refuses cleanly in place
- **Covers:** AC-5, AC-6, Q3, RULING H2, RULING H3 (see also `TC-1697-106` for `Exits:` visibility)
- **Type:** automated minitest
- **Setup:** `ledge` and `pit` linked by `chute = DMUD::Gate.new(name: 'Drop Chute')`;
  `ledge.add_gate(chute, visible: true, enterable: false)`;
  `pit.add_gate(chute, visible: true, enterable: true)`
- **Input:**
  1. `player` at `ledge` runs `player.move(chute)`
  2. `player` now at `pit` runs `player.move(chute)` (and `query_player(player, 'move ledge')`)
- **Expected:**
  1. Step 1 returns `true`, moves `player` to `pit`.
  2. Step 2 returns `false`, refuses with message, leaves `player.location == pit`
     and `pit.contents.include?(player) == true`, `ledge.contents` empty, no `'You step through'`.
  Derivation: AC-5 & Step 2 Design §3 step 5.

### TC-1697-068 — `move foyer` while already in `Foyer` refuses cleanly without round-trip (replaces legacy `TC-1502-050`)
- **Covers:** AC-5, #13, Step 2 Design §4
- **Type:** automated minitest
- **Setup:** `fixture_world` with `player` in `Foyer` (no 1-area loop gate on `Foyer`)
- **Input:** `query_player(player, 'move foyer')`
- **Expected:** `player.location.equal?(foyer)`; `foyer.contents.include?(player) == true`;
  does NOT emit `"You step through"`; emits refusal/not-accessible message
  (because `gate_lookup` resolves connected *non-source* areas unless a 1-area loop
  gate is present). Derivation: Step 2 Design §2 (`gate_lookup`) & §4.

### TC-1697-069 — `Gate#connection_label`, `#to_s`, and `#inspect` reflect `DMUD::Gate` namespace and unchanged label formats
- **Covers:** AC-1, AC-5, Step 2 Design §2 & §4 (updates `TC-1502-096`)
- **Type:** automated minitest
- **Setup:** gates with 0 areas, 1 area, 2 visible areas, 2 areas with 1 hidden (`visible: false, enterable: true`), and 3 areas
- **Input:** call `connection_label`, `to_s`, and `inspect`
- **Expected:**
  - 0 areas: `'(no areas)'`
  - 1 area: `'Foyer (loop)'`
  - 2 visible: `'Foyer <> Grand Hall'`
  - 1 hidden: `'Foyer <> Secret Room (hidden)'`
  - 3 areas: `'Hub <> North <> East'`
  - `to_s`: `'Test Gate [Foyer <> Grand Hall]'`
  - `inspect`: `"#<DMUD::Gate id=#{gate.id} name=Test Gate connections=Foyer <> Grand Hall>"`
  Derivation: Step 2 Design §2 verbatim.

### TC-1697-070 — `Gate#add_area` records default and explicit `visible:` / `enterable:` flags in `gate.areas`
- **Covers:** AC-5, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `area_a`, `area_b`, `gate = DMUD::Gate.new(name: 'Door')`
- **Input:** `gate.add_area(area_a)` and `gate.add_area(area_b, visible: false, enterable: false)`
- **Expected:** `gate.areas[0] == { object: area_a, visible: true, enterable: true }` and
  `gate.areas[1] == { object: area_b, visible: false, enterable: false }`.
  Derivation: Step 2 Design §2 verbatim.

---

## F. Pre-Flight Safety, Flags, & All `Gate` Arities (AC-6, #14, #17, Q4)

### TC-1697-071 — Obsolete `Area@proximity` is completely removed
- **Covers:** AC-6, #17, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `area = DMUD::Area.new(name: 'Hall', region: region)`
- **Input:** inspect `area.instance_variables`, `area.respond_to?(:proximity)`, `area.respond_to?(:proximity=)`
- **Expected:** `:@proximity` is NOT in `area.instance_variables`; both `respond_to?`
  return `false`. Derivation: AC-6 & Step 2 Design §2 ("Removes obsolete `@proximity`").

### TC-1697-072 — `Gate` exposes `locked`, `traversable`, and `visible` accessors and constructor defaults
- **Covers:** AC-6, #17, Step 2 Design §2
- **Type:** automated minitest
- **Setup:** `g_default = DMUD::Gate.new(name: 'Plain')`;
  `g_custom = DMUD::Gate.new(name: 'Vault', visible: false, traversable: false, locked: true)`
- **Input:** read and mutate `visible`, `traversable`, `locked` on both instances
- **Expected:** `g_default` has `visible == true`, `traversable == true`, `locked == false`;
  `g_custom` has `visible == false`, `traversable == false`, `locked == true`;
  mutating `g_default.locked = true`, `g_default.traversable = false`,
  `g_default.visible = false` persists cleanly. Derivation: Step 2 Design §2.

### TC-1697-073 — `Gate#locked = true` refuses traversal with exact locked message; unlocking restores traversal
- **Covers:** AC-6, #14, #17, Step 2 Design §3 step 4
- **Type:** automated minitest
- **Setup:** `area_a` <-> `area_b` via `vault = DMUD::Gate.new(name: 'Iron Door', locked: true)`; `player` in `area_a`
- **Input:**
  1. `res1 = player.move(vault)` (and also via `query_player(player, 'move area_b')`)
  2. `vault.locked = false`; `res2 = player.move(vault)`
- **Expected:**
  1. `res1 == false`; messages contain `"The Iron Door is locked."`;
     `player.location.equal?(area_a)`; `area_a.contents.include?(player) == true`;
     `area_b.contents.include?(player) == false`; zero exception.
  2. `res2 == true`; `player.location.equal?(area_b)`; `area_b.contents.include?(player) == true`;
     `area_a.contents.include?(player) == false`.
  Derivation: Step 2 Design §3 step 4 verbatim.

### TC-1697-074 — `Gate#traversable = false` emits `source_area.realm.blocked_gate_message` (default & custom non-default)
- **Covers:** AC-6, #14, #17, Step 2 Design §3 step 4
- **Type:** automated minitest
- **Setup:**
  - World 1: default `Realm` (default `blocked_gate_message`), `gate.traversable = false`
  - World 2: custom `Realm` with `blocked_gate_message: 'Emergency bulkheads seal the corridor.'`, `gate.traversable = false`
- **Input:** attempt `player.move(gate)` in both worlds
- **Expected:** both return `false`, leave `player` in `source_area.contents` with
  `player.location == source_area`, raise zero exceptions, and emit:
  - World 1: `'A mysterious barrier prevents you from passing.'`
  - World 2: `'Emergency bulkheads seal the corridor.'`
  Derivation: AC-6 & Step 2 Design §2, §3 step 4.

### TC-1697-075 — Pre-flight precedence when both `traversable: false` and `locked: true`
- **Covers:** AC-6, Step 2 Design §3 step 4
- **Type:** automated minitest
- **Setup:** `gate = DMUD::Gate.new(name: 'Sealed Vault', traversable: false, locked: true)` in custom `Realm`
- **Input:** `player.move(gate)`
- **Expected:** returns `false`, emits `source_area.realm.blocked_gate_message`
  (checked before `locked` per Step 2 sequence step 4), leaves `player` in place.
  Derivation: Step 2 Design §3 step 4.

### TC-1697-076 — `MobileObject#movable` and `#carryable` accessors, subclass defaults, and keyword overrides
- **Covers:** AC-6, #17, Step 2 Design §2 & §4 (replaces legacy `TC-1502-035`)
- **Type:** automated minitest
- **Setup:** valid `area`
- **Input:**
  - Defaults: `MobileObject`, `Item`, `Player`, `NPC`, `MOB` constructed with `(name:, location:)` only
  - Overrides: `Item.new(name: 'Anvil', location: area, carryable: false, movable: false)`,
    `NPC.new(name: 'Sprite', location: area, carryable: true)`,
    `Player.new(name: 'Frozen Hero', location: area, movable: false)`
  - Runtime setters: `item.carryable = false`, `mob.movable = false`
- **Expected:**
  - Defaults: all have `movable == true`; `MobileObject#carryable == true`,
    `Item#carryable == true`, `Player#carryable == false`, `NPC#carryable == false`,
    `MOB#carryable == false`.
  - Overrides & setters all persist via public `movable`/`movable=` and `carryable`/`carryable=` accessors.
  Derivation: AC-6 & Step 2 Design §2.

### TC-1697-077 — `MobileObject#movable = false` blocks movement cleanly before touching `Gate`
- **Covers:** AC-6, #17, Step 2 Design §2 & §3 step 1
- **Type:** automated minitest
- **Setup:** `area_a` <-> `area_b` via `CountingGate < DMUD::Gate` (counts `gate_specific` calls);
  `player = DMUD::Player.new(name: 'Rooted', location: area_a, movable: false)`
- **Input:** `res = player.move(counting_gate)` and `query_player(player, 'move area_b')`
- **Expected:** `res == false`; refusal message delivered to `player`;
  `player.location.equal?(area_a)`; `area_a.contents.include?(player) == true`;
  `area_b.contents.include?(player) == false`; `counting_gate.hook_calls == 0`.
  Derivation: Step 2 Design §2 & §3 step 1.

### TC-1697-078 — Atomic pre-flight invariant: 0-area `Gate` refuses cleanly without exception
- **Covers:** AC-6, #14, Step 2 Design §3 step 3
- **Type:** automated minitest
- **Setup:** `orphan_gate = DMUD::Gate.new(name: 'Void Door')` (0 areas); `player` in `area_a`
- **Input:** `res = player.move(orphan_gate)`
- **Expected:** `res == false`; refusal message emitted; `player.location.equal?(area_a)`;
  `area_a.contents.include?(player) == true`; zero exception raised.
  Derivation: AC-6 & Step 2 Design §3 step 2–3.

### TC-1697-079 — Atomic pre-flight invariant: unlinked `source_area` refuses cleanly without exception
- **Covers:** AC-6, #14, Step 2 Design §3 step 2
- **Type:** automated minitest
- **Setup:** `gate` linking `area_b` <-> `area_c`; `player` located in unrelated `area_a`
- **Input:** `res = player.move(gate)`
- **Expected:** `res == false`; refusal message emitted; `player.location.equal?(area_a)`;
  `area_a.contents.include?(player) == true`; `area_b.contents` and `area_c.contents` unchanged;
  zero exception raised. Derivation: Step 2 Design §3 step 2.

### TC-1697-080 — Atomic pre-flight invariant: failed traversal never clears screen, never emits step-through, and never transiently deletes from `source_area.contents`
- **Covers:** AC-6, #14, Step 2 Design §3 (anti-regression for old `Area#exit` premature delete bug)
- **Type:** automated minitest
- **Setup:** spy wrapper / subclass on `area_a.contents` (or override `delete` counter) across
  every pre-flight failure mode: `movable: false`, unlinked source, 0-area gate,
  `traversable: false`, `locked: true`, `enterable: false`, `gate_specific => false`
- **Input:** run `player.move(gate)` for each failure mode
- **Expected:** for all pre-flight failures (steps 1–5): `contents.delete` call count == 0,
  no `"\033[2J\033[H"` clear-screen emitted, no `$DEBUG` entered/exited lines emitted,
  no `"You step through"` emitted; for `gate_specific => false` (step 6): `contents.delete`
  call count == 0 and no `"You step through"` emitted.
  Derivation: Step 2 Design §3 ("All checks run before removing `object` from `source_area.contents`").

### TC-1697-081 — 1-area loop `Gate` (`count == 1`, `enterable: true`) traverses cleanly via gate name, area name, and `move`
- **Covers:** AC-6, #14, Step 2 Design §3
- **Type:** automated minitest
- **Setup:** `maze = DMUD::Area.new(name: 'Twisty Maze', region: region)`;
  `spin = TestGate.new(name: 'Spinning Door')`; `maze.add_gate(spin)`; `player` in `maze`
- **Input:**
  1. `query_player(player, 'move spinning door')` (`$DEBUG = false`)
  2. `query_player(player, 'move twisty maze')` (`$DEBUG = true`)
  3. `player.move(spin)`
- **Expected:** all 3 succeed (`true`); `player.location.equal?(maze)`;
  `maze.contents.count(player) == 1` (no duplicate, no removal); output order matches:
  clear-screen -> [`$DEBUG` entered] -> `gate_specific` ->
  `"This Gate seems to only return to the Area you're leaving..."` ->
  `"You step through the Spinning Door."` -> [`$DEBUG` exited] -> `"Location: Twisty Maze"`.
  Derivation: Step 2 Design §3 step 5–7 & Unchanged `TraversalTest`.

### TC-1697-082 — 1-area loop `Gate` with `enterable: false` refuses cleanly in place
- **Covers:** AC-6, Step 2 Design §3 step 5
- **Type:** automated minitest
- **Setup:** `maze.add_gate(spin, visible: true, enterable: false)`; `player` in `maze`
- **Input:** `res = player.move(spin)`
- **Expected:** `res == false`; refusal message emitted; `player.location.equal?(maze)`;
  `maze.contents.count(player) == 1`; no `"You step through"` emitted.
  Derivation: Step 2 Design §3 step 5 ("requires endpoint `enterable: true`").

### TC-1697-083 — 2-area `Gate` (`count == 2`) full traversal, `contents` transfer, and pinned message order (`$DEBUG` off & on)
- **Covers:** AC-6, Step 2 Design §3
- **Type:** automated minitest
- **Setup:** `start` <-> `other` via `TestGate.new(name: 'Toll Gate')`; `player` in `start`
- **Input:** traverse `start -> other` (`$DEBUG = false`), then `other -> start` (`$DEBUG = true`)
- **Expected:** both return `true`; `contents` cleanly transfers (`start` loses player,
  `other` gains player, then reversed); pinned 4-element order (`$DEBUG` off) and
  6-element order (`$DEBUG` on, with `[Start <> Other]` connection label) verified.
  Derivation: Step 2 Design §3 & Unchanged `TC-1502-082/083/089`.

### TC-1697-084 — `>2`-area `Gate`: direct `move <target_area>` routes directly with NO menu prompt (replaces legacy `TC-1502-116` crash)
- **Covers:** AC-6, #14, Q4, Step 2 Design §3 step 5 & §4
- **Type:** automated minitest
- **Setup:** Hub Portal (`portal = DMUD::Gate.new(name: 'Nexus Portal')`) linking 5 areas in one `Realm`:
  - `hub` (visible: true, enterable: true)
  - `north` (visible: true, enterable: true)
  - `east` (visible: true, enterable: true)
  - `hidden_vault` (visible: false, enterable: true)
  - `sealed_pit` (visible: true, enterable: false)
  `player` starts in `hub`; stub/fail if menu input reader is invoked a second time.
- **Input:** `query_player(player, 'move north')`
- **Expected:** moves `player` directly to `north` with NO menu prompt;
  `player.location.equal?(north)`; `hub.contents.include?(player) == false`;
  `north.contents.include?(player) == true`; emits `"You step through the Nexus Portal."`
  and `"Location: North"`. Derivation: Q4 & Step 2 Design §3 step 5.

### TC-1697-085 — `>2`-area `Gate`: direct `move <hidden_area>` routes to `visible: false, enterable: true` endpoint without menu
- **Covers:** AC-5, AC-6, Q4
- **Type:** automated minitest
- **Setup:** same 5-area `Nexus Portal` from `TC-1697-084`; `player` in `hub`
- **Input:** `query_player(player, 'move hidden vault')`
- **Expected:** routes directly to `hidden_vault` with NO menu prompt;
  `player.location.equal?(hidden_vault)`; `hub.contents.include?(player) == false`;
  `hidden_vault.contents.include?(player) == true`. Derivation: Q3 & Q4.

### TC-1697-086 — `>2`-area `Gate`: direct `move <unenterable_area>` refuses cleanly in place without menu
- **Covers:** AC-5, AC-6, Q4
- **Type:** automated minitest
- **Setup:** same 5-area `Nexus Portal` from `TC-1697-084`; `player` in `hub`
- **Input:** `query_player(player, 'move sealed pit')`
- **Expected:** refuses cleanly with message and NO menu prompt;
  `player.location.equal?(hub)`; `hub.contents.include?(player) == true`;
  `sealed_pit.contents` empty; no `"You step through"`. Derivation: Step 2 Design §3 step 5.

### TC-1697-087 — `>2`-area `Gate`: `move <gate_name>` or `player.move(portal)` prompts numbered menu via `Player#prompt_input(prompt, add_history: false)` listing ONLY `visible && enterable` non-source endpoints
- **Covers:** AC-6, #14, Q4, Step 2 Design §3 step 5, RULING H3, RULING H4
- **Type:** automated minitest
- **Setup:** same 5-area `Nexus Portal` from `TC-1697-084`; `player` in `hub`; stub
  `player.prompt_input` (asserting `add_history: false`) to return `"1"`
- **Input:** `query_player(player, 'move nexus portal')` (and separately `player.move(portal)`)
- **Expected:** menu prompt reads through `player.prompt_input(prompt, add_history: false)`;
  menu output lists numbered options for `North` (`1`) and `East` (`2`) ONLY;
  menu output does NOT list `Hub` (source), `Hidden Vault` (`visible: false`), or
  `Sealed Pit` (`enterable: false`). Derivation: Q4, Step 2 Design §3 step 5, **RULING H3**, **RULING H4**.

### TC-1697-088 — `>2`-area `Gate` menu: valid numeric selections (`"1"`, `"2"`) move to the corresponding chosen `Area`
- **Covers:** AC-6, #14, Q4, RULING H4
- **Type:** automated minitest
- **Setup:** 5-area `Nexus Portal` (`North` = 1, `East` = 2); `player` in `hub`;
  stub `player.prompt_input` to return `"2"`
- **Input:** `player.move(portal)`
- **Expected:** returns `true`; `player.location.equal?(east)`; `hub.contents.include?(player) == false`;
  `east.contents.include?(player) == true`; emits `"You step through the Nexus Portal."`
  and `"Location: East"`. Derivation: Q4, Step 2 Design §3 step 5–7, **RULING H4**.

### TC-1697-089 — `>2`-area `Gate` menu: `"0"` cancels cleanly in place
- **Covers:** AC-6, #14, Q4, Step 2 Design §3 step 5, RULING H2, RULING H4
- **Type:** automated minitest
- **Setup:** 5-area `Nexus Portal`; `player` in `hub`; stub `player.prompt_input` to return `"0"`
- **Input:** `res = player.move(portal)`
- **Expected:** `res == false`; emits non-empty cancellation message; `player.location.equal?(hub)`;
  `hub.contents.include?(player) == true`; no clear-screen or `"You step through"`.
  Derivation: Step 2 Design §3 step 5, **RULING H2**, **RULING H4**.

### TC-1697-090 — `>2`-area `Gate` menu: blank, whitespace, non-numeric, negative, and out-of-range inputs cancel cleanly in place
- **Covers:** AC-6, #14, Q4, RULING H2, RULING H4 (BVA & adversarial menu input)
- **Type:** automated minitest (parameterized)
- **Setup:** 5-area `Nexus Portal` (2 valid options: 1..2); `player` in `hub`; stub `player.prompt_input`
- **Input:** feed each of `""`, `"   "`, `"abc"`, `"-1"`, `"3"` (max+1), `"99"`, `"1.5"`
- **Expected:** every input returns `false`, emits non-empty cancel/invalid message, keeps
  `player.location.equal?(hub)` and `hub.contents.include?(player) == true`,
  raises zero exceptions, and emits no clear-screen or `"You step through"`.
  Derivation: Q4, BVA, **RULING H2**, **RULING H4**.

### TC-1697-091 — `>2`-area `Gate` menu: `EOF` (`nil`) cancels cleanly in place without crashing
- **Covers:** AC-6, #14, Q4, Step 2 Design §3 step 5, RULING H2, RULING H4
- **Type:** automated minitest
- **Setup:** 5-area `Nexus Portal`; `player` in `hub`; stub `player.prompt_input` to return `nil`
- **Input:** `res = player.move(portal)`
- **Expected:** `res == false`; emits non-empty cancellation message; `player.location.equal?(hub)`;
  `hub.contents.include?(player) == true`; zero `NoMethodError`.
  Derivation: Q4, Step 2 Design §3 step 5, **RULING H2**, **RULING H4**.

### TC-1697-092 — `>2`-area `Gate` menu: zero eligible (`visible && enterable`) non-source endpoints refuses cleanly without blocking for input
- **Covers:** AC-6, Q4 (adversarial empty-menu edge case)
- **Type:** automated minitest
- **Setup:** 3-area `Gate` linking `hub`, `hidden_room` (`visible: false, enterable: true`),
  `sealed_room` (`visible: true, enterable: false`); `player` in `hub`; fail test if stdin/Reline is read
- **Input:** `res = player.move(portal)`
- **Expected:** `res == false`; does NOT prompt stdin; emits refusal message;
  `player.location.equal?(hub)`; `hub.contents.include?(player) == true`.
  Derivation: Q4 & Step 2 Design §3 step 5.

### TC-1697-093 — Non-`Player` (`NPC`, `MOB`, `Item`) on `>2`-area `Gate` WITHOUT `destination:` refuses cleanly without reading stdin
- **Covers:** AC-6, Q4, Step 2 Design §3 step 5
- **Type:** automated minitest (parameterized across `NPC`, `MOB`, `Item`)
- **Setup:** 3-area `Nexus Portal`; `npc`, `mob`, `item` in `hub`; guard `$stdin`/`Reline` against any read
- **Input:** `obj.move(portal)` (no `destination:` keyword)
- **Expected:** returns `false`; never touches `$stdin`/`Reline`; `obj.location.equal?(hub)`;
  `hub.contents.include?(obj) == true`; zero exception. Derivation: Q4 verbatim.

### TC-1697-094 — Non-`Player` (`NPC`, `MOB`, `Item`) on `>2`-area `Gate` WITH valid `destination:` moves cleanly
- **Covers:** AC-6, Q4, Step 2 Design §3 step 5
- **Type:** automated minitest (parameterized across `NPC`, `MOB`, `Item`)
- **Setup:** 3-area `Nexus Portal`; `npc`, `mob`, `item` in `hub`
- **Input:** `obj.move(portal, destination: north)`
- **Expected:** returns `true`; `obj.location.equal?(north)`;
  `hub.contents.include?(obj) == false`; `north.contents.include?(obj) == true`.
  Derivation: Q4 & Step 2 Design §3 step 5.

### TC-1697-095 — Non-`Player` or `Player` passing invalid/source/unenterable `destination:` to `move(portal, destination: ...)` refuses cleanly in place
- **Covers:** AC-6, Q4, Step 2 Design §3 step 5 (adversarial explicit destination)
- **Type:** automated minitest
- **Setup:** 5-area `Nexus Portal` + unlinked `elsewhere` area; `mob` and `player` in `hub`
- **Input:** `move(portal, destination: hub)` (source), `move(portal, destination: elsewhere)` (unlinked),
  `move(portal, destination: sealed_pit)` (`enterable: false`)
- **Expected:** all return `false`, leave traveler in `hub.contents` with `location == hub`,
  and raise zero exceptions. Derivation: Step 2 Design §3 step 5.

---

## G. End-to-End Runtime, Style, Code Documentation, & Migration Inventory (AC-7)

### TC-1697-096 — E2E subprocess (`ruby -Ilib examples/example_world.rb`, `$DEBUG` off) full playthrough including one-way `move game lobby` refusal
- **Covers:** AC-1, AC-5, AC-6, AC-7 (updates `TC-1502-113`)
- **Type:** automated minitest (subprocess, ~30s timeout)
- **Setup:** spawn `ruby -Ilib examples/example_world.rb`
- **Input:** pipe in order:
  `"move foyer\n"`, `"move game lobby\n"`, `"move grand hall\n"`,
  `"move foyer\n"`, `"move secret room\n"`, `"xyzzy\n"`, then EOF
- **Expected:**
  - exit status `0`
  - `"Location: <name>"` lines appear in exact order:
    `["Location: Game Lobby", "Location: Foyer", "Location: Grand Hall", "Location: Foyer", "Location: Secret Room"]`
    (NOTE: initial spawn displays `Location: Game Lobby` via `Session` + `default_start: true`,
    and `move game lobby` from `Foyer` does NOT emit a duplicate `Location: Foyer` round-trip!)
  - `"You step through the Front Door."` appears **once** (for `Lobby -> Foyer`), NOT twice
  - `"Invalid Command"` appears once (for `xyzzy`)
  - final line is `"Farewell, Leeroy Jenkins."`
  - zero literal `\\n`, zero `MATCH`/`No match`, zero `(ID:...)` suffixes.
  Derivation: AC-1, AC-5, AC-6, AC-7 + bare-area-name ban.

### TC-1697-097 — E2E subprocess from installed gem outside repo (`$DEBUG` on)
- **Covers:** AC-1, AC-5, AC-6, AC-7 (updates `TC-1502-114`)
- **Type:** automated minitest (subprocess, ~30s timeout)
- **Setup:** `gem build dmud.gemspec` + `gem install --install-dir <tmp> --no-document`;
  run `ruby -e '$DEBUG=true; load ARGV[0]' <abs example_world.rb>` from outside repo
- **Input:** same command script as `TC-1697-096`
- **Expected:** exit status `0`; same `"Location: <name>"` sequence (after stripping
  ` (ID:...)` suffix); `MATCH` debug lines, `(ID:...)` suffixes, and
  `You have entered/exited the '...' Gate [...]` lines present; `move game lobby`
  refused without round-trip; final line `"Farewell, Leeroy Jenkins."`.
  Derivation: AC-1, AC-7 + packaging seam.

### TC-1697-098 — E2E `EOF` and `SIGINT` (Ctrl-C) exit cleanly with `$DEBUG` off & on
- **Covers:** AC-7, Unchanged `TC-1502-067..074`
- **Type:** automated minitest (subprocess, ~30s timeout)
- **Setup:** spawn `examples/example_world.rb` with `$DEBUG` off and on
- **Input:** (a) immediate EOF (`""`), (b) EOF after `"move foyer\n"`,
  (c) `SIGINT` after initial prompt, (d) `SIGINT` after `"move foyer\n"`
- **Expected:** exit status `0` in all cases; final stdout line `"Farewell, Leeroy Jenkins."`;
  debug dump markers (`EOF (end of input)` / `Interrupt`, backtrace, `Session:`, `Player:`)
  present ONLY when `$DEBUG` is on. Derivation: Unchanged `ExitTest`.

### TC-1697-099 — Command parsing & lookup regression matrix (case-insensitivity, gate-name move, word boundaries, no-ops)
- **Covers:** AC-5, AC-6, Unchanged `CommandsTest` (#2, #4, #15 out of scope)
- **Type:** automated minitest
- **Setup:** Milestone 1 `fixture_world`
- **Input:**
  - `""`, `"   "`, `"lookout"`, `"items"`, `"moved"`, `"xyzzy"`, `"你好"`, `"🎮"` -> `["Invalid Command"]`
  - `"move"`, `"m"` -> `["Move where?"]`
  - `"move Dungeon"`, `"move Café"` -> `["Area '<name>' not accessible from here."]`
  - `"  move GRAND HALL  "`, `"MOVE Foyer"` -> moves cleanly
  - `"move grand archway"` (connected gate name) -> traverses `Grand Archway` into `Grand Hall`
  - `"say"`, `"say  "`, `"look"`, `"i"`, `"inventory"` -> silent no-op (`[]`)
- **Expected:** every input matches its exact expected result.
  Derivation: Step 2 Design §2 (`gate_lookup`) + Unchanged `CommandsTest`.

### TC-1697-100 — Tab-only leading indentation across all `.rb` files (`lib/`, `examples/`, `test/`)
- **Covers:** AC-7, `.editorconfig`, Step 2 Design §1
- **Type:** automated minitest (static scan)
- **Setup:** glob `lib/**/*.rb`, `examples/**/*.rb`, `test/**/*.rb` (including new `lib/dmud/realm.rb` and new test files)
- **Input:** check leading whitespace `line.chomp[/^\s*/]` on every line of every file
- **Expected:** matches `/\A\t*\z/` on 100% of lines across all 3 directories.
  Derivation: AC-7 & Step 2 Design §1 ("Hard constraint: tab-only leading indentation").

### TC-1697-101 — `.editorconfig` and typo-fix hygiene preserved
- **Covers:** AC-7, Unchanged `StyleTest`
- **Type:** automated minitest (static scan)
- **Setup:** inspect `.editorconfig` and `lib/**/*.rb`
- **Input:** verify `.editorconfig` has `indent_style = tab`; grep for `GameOjbects`,
  `###i`, `organizationsl`, `GameObject`
- **Expected:** `.editorconfig` valid; zero regressions on any fixed typo.
  Derivation: Unchanged `TC-1502-100..105`.

### TC-1697-102 — Gemspec dependency, `reline`, and file-list accuracy
- **Covers:** AC-1, AC-7, Unchanged `PackagingTest`
- **Type:** automated minitest (static scan)
- **Setup:** load `dmud.gemspec` and scan `lib/**/*.rb` + `examples/**/*.rb`
- **Input:** check `spec.files` includes `lib/dmud/realm.rb`, bare `require`s
  (minus `securerandom`) are declared in `spec.runtime_dependencies`, `reline`
  is used directly, and zero `readline`/`Readline` references exist
- **Expected:** all checks pass. Derivation: Unchanged `TC-1502-111/112` + `realm.rb`.

### TC-1697-103 — MANUAL: Code documentation audit (method header comments & inline WHY comments)
- **Covers:** AC-7, `CODE_DOCUMENTATION.md`
- **Type:** manual check (Step 6 QA review of PR diff)
- **Setup:** inspect full diff of all new/modified `.rb` files under `lib/dmud/` and `examples/`
- **Input:** check every new/changed method and every non-obvious logic block
- **Expected:**
  1. Every new/changed method has a clear header comment documenting purpose,
     inputs (with units/types), return values (including `nil`/`false` cases),
     and side effects/raised errors.
  2. Inline `WHY` comments explain non-obvious invariants: deep-freezing `Realm`
     rules/schema, `Hash#key?` falsy `:boolean` lookup, atomic pre-flight before
     `contents.delete`, `Area#enter` idempotency, non-`Player` refusal on `>2`-area
     gates, and `Gate` statelessness.
  Derivation: AC-7 verbatim & `CODE_DOCUMENTATION.md`.

### TC-1697-104 — MANUAL: `SE-dmud-test` staging verification (workflow 55)
- **Covers:** AC-7
- **Type:** manual / sub-workflow check (Step 8)
- **Setup:** fresh clone of PR branch per workflow 55 (`SE-dmud-test`)
- **Input:** run `rake test`, `gem build`, isolated `gem install`, out-of-repo
  `require 'dmud'` namespace check, and scripted `examples/example_world.rb` playthrough
- **Expected:** 100% pass with zero warnings/errors and clean exit codes.
  Derivation: AC-7 verbatim.

### TC-1697-105 — MANUAL: Repository docs consistency (`README.md`, `docs/ARCHITECTURE.md`, `docs/KNOWN_ISSUES.md`)
- **Covers:** AC-7
- **Type:** manual check (Step 6/7 review)
- **Setup:** inspect diff of any updated docs
- **Input:** verify updated docs match Milestone 1 `DMUD::*` keyword APIs and that
  out-of-scope issues (#15, #16, #19, #22–#30) are not prematurely marked resolved
- **Expected:** docs accurately reflect shipped Milestone 1 behavior.
  Derivation: AC-7 & Step 2 scope boundaries.

### TC-1697-106 — `Session#start` `Exits:` listing includes `visible: true, enterable: false` and excludes `visible: false, enterable: false` endpoints (RULING H3)
- **Covers:** AC-5, AC-6, RULING H3
- **Type:** automated minitest
- **Setup:** `Realm`, `Region`, and `pit` connected to:
  - `high_ledge` via `chute` with `high_ledge` side `visible: true, enterable: false` (and `pit` side `visible: true, enterable: true`)
  - `game_lobby` via `front_door` with `game_lobby` side `visible: false, enterable: false` (and `pit` side `visible: true, enterable: true`)
  - `secret_room` via `hidden_passage` with `secret_room` side `visible: false, enterable: true` (and `pit` side `visible: true, enterable: true`)
  - `corridor` via `archway` with both sides `visible: true, enterable: true`
  `player` starts in `pit`; run one `Session#start` turn with immediate EOF (or capture `Exits:` message delivered to `player`).
- **Input:** inspect the `Exits:` message emitted by `Session#start` for `pit`
- **Expected:**
  - `Exits:` includes `"  > High Ledge"` (`visible: true, enterable: false` — honored literally per **RULING H3**) and `"  > Corridor"` (`visible: true, enterable: true`).
  - `Exits:` excludes `"Game Lobby"` (`visible: false, enterable: false`) and `"Secret Room"` (`visible: false, enterable: true`).
  - Attempting `query_player(player, 'move high ledge')` refuses cleanly in place (per `TC-1697-067`), while `>2`-area destination menus continue filtering to `visible && enterable` (`TC-1697-087`).
  Derivation: **RULING H3** verbatim.

---

## Legacy Test Migration Inventory (Edited-Assertion Audit for Step 5/6)

Every existing test file under `test/` migrates to `DMUD::*` namespace (via
explicit `DMUD::*` or `include DMUD` where appropriate, with dedicated subprocess
namespace-isolation tests keeping `Object` unpolluted) and strict keyword
arguments (#11, Q1, Q5). The table below explicitly tracks every legacy test
whose **assertion semantics** change because Milestone 1 resolves a bug or
changes a contract that SE #1502 previously pinned:

| Legacy TC / Test | File | Pre-Milestone-1 Behavior (SE #1502) | Milestone 1 New Behavior (SE #1697) | Superseded By |
| --- | --- | --- | --- | --- |
| `TC-1502-004` / `005` | `test/gem_layout_test.rb` | Asserted 7 class files under `lib/dmud/` | Adds 8th file `lib/dmud/realm.rb` and `require_relative 'dmud/realm'` | `TC-1697-004` |
| `TC-1502-007` / `014` | `test/gem_layout_test.rb` | Asserted top-level `defined?(MobileObject)`, `Item`, `NPC`, `MOB` | Asserts `DMUD::MobileObject`/`Item`/`NPC`/`MOB` defined AND top-level globals NOT defined | `TC-1697-001`, `002`, `006` |
| `TC-1502-022` | `test/construction_test.rb` | Pinned `Region.new` zero-arg + `add_area` allowing duplicates (`count == 2`) | `Region.new(realm:)` requires `Realm`; `add_area` deduplicates idempotently (`count == 1`) and validates type/ownership | `TC-1697-025`, `029` |
| `TC-1502-025..034`, `036` | `test/construction_test.rb` | Positional `MobileObject.new('Thing', area)`, `Item.new('Sword', area)`, etc. | Keyword-only `name:`, `location:`, `description:`; positional calls raise `ArgumentError` | `TC-1697-036`, `040`, `045` |
| `TC-1502-035` | `test/construction_test.rb` | Pinned `carryable` NOT constructor-settable (4th positional arg raised) | `carryable:` and `movable:` ARE constructor keywords and `attr_accessor`s (#17); positional arg still raises | `TC-1697-036`, `040`, `076` |
| `TC-1502-050` | `test/commands_test.rb` | Pinned `move foyer` while in Foyer round-tripping through `game_entrance` | `game_entrance` removed (#13); `move foyer` while in Foyer refuses cleanly without `You step through...` | `TC-1697-068` |
| `TC-1502-063` / `064` | `test/debug_test.rb` | `Player.new('P', area)` did not add to `area.contents` until `area.enter` | `MobileObject.new` registers cleanly in `location.contents` (and `Area#enter` is idempotent); `(ID:...)` stays `$DEBUG`-gated | `TC-1697-049`, `050` |
| `TC-1502-082..091` (`TestGate`) | `test/traversal_test.rb` | `TestGate#gate_specific` read `@object` ivar on `Gate` | `TestGate#gate_specific(object, source_area: nil, destination_area: nil)` receives `object` as argument (#12 stateless) | `TC-1697-052`, `054`, `081`, `083` |
| `TC-1502-096` | `test/gate_label_test.rb` | Pinned `#<Gate id=... name=... connections=...>` | Namespaced class prefix `#<DMUD::Gate id=... name=... connections=...>` (Q5) | `TC-1697-069` |
| `TC-1502-109` | `test/packaging_test.rb` | `ruby -e "require 'dmud'; puts DMUDObject.new.id"` | Uses `DMUD::DMUDObject.new.id` (and verifies `DMUD::Realm` + zero top-level leakage) | `TC-1697-007` |
| `TC-1502-113` / `114` | `test/end_to_end_test.rb` | Started in Lobby without initial `Location: Game Lobby` describe; did not test one-way `move game lobby` refusal | Initial spawn emits `Location: Game Lobby` via `default_start: true`; adds `move game lobby` refusal check | `TC-1697-096`, `097` |
| `TC-1502-115` | `test/traversal_test.rb` | Pinned `move game lobby` from Foyer round-tripping back into Foyer (#13 bug) | `move game lobby` from Foyer refuses cleanly in place (no step-through, no re-entry) | `TC-1697-066` |
| `TC-1502-116` | `test/traversal_test.rb` | Pinned 3-area `Gate` crashing with `NoMethodError` (#14 bug) | Direct `move a` routes cleanly to `A` without menu; gate-name move prompts menu; cancel stays put | `TC-1697-084..095` |

---

## H. Step 4 Project Leadership Rulings (Resolved 2026-12-26)

All four Step 3 questions are resolved by binding Project Leadership rulings
recorded below; zero open questions remain for Step 5 implementation or Step 6 QA.

1. **`RULING H1` — Primary subject positional + strict keyword options on helpers:**
   - Confirmed final per Step 2 Design §2 and `TC-1697-038` / `042` / `044`:
     `Area#add_gate(gate, visible: true, enterable: true)`,
     `Gate#add_area(area, visible: true, enterable: true)`, and
     `MobileObject#move(gate, destination: nil)` accept their primary target
     object (`gate` / `area`) as 1 required positional argument and all options
     as strict Ruby keyword arguments (rejecting legacy 2nd positional args or
     unknown keywords with `ArgumentError`).
   - All class `.new` constructors accept 0 positional arguments (100% strict
     Ruby keyword arguments).
2. **`RULING H2` — Refusal message contract:**
   - Exact pinned literals apply to:
     - `Gate#traversable == false` -> `source_area.realm.blocked_gate_message`
       (default `'A mysterious barrier prevents you from passing.'`)
     - `Gate#locked == true` -> `"The #{gate.metadata[:name]} is locked."`
     - unknown move target -> `"Area '#{target}' not accessible from here."`
     - bare `move` -> `"Move where?"`
   - All other refusal/cancel branches (`enterable: false`, `movable: false`,
     0-area/unlinked gates, `>2`-area menu cancel/invalid/EOF) use behavioral
     assertions: non-empty player-facing message, `false` return value,
     unchanged `location` and `source_area.contents`, and zero clear-screen or
     step-through output.
3. **`RULING H3` — `Session#start` `Exits:` listing for `visible: true, enterable: false` endpoints:**
   - `Session#start`'s `Exits:` list honors `visible: true` literally: it lists
     every connected non-source area where `area[:visible]` is truthy even when
     `area[:enterable]` is `false` (e.g., a visible drop-chute or high ledge
     whose `move` attempt then refuses cleanly), while omitting `visible: false,
     enterable: false` endpoints such as `Game Lobby`.
   - The `>2`-area interactive destination choice menu continues to filter to
     `visible && enterable` (`TC-1697-087`) so it offers only selectable choices.
   - Covered by `TC-1697-106`.
4. **`RULING H4` — Shared testable input seam (`Player#prompt_input`):**
   - Pinned method signature: `Player#prompt_input(prompt, add_history: false)`,
     delegating to `Reline.readline(prompt, add_history)` when `$stdout.tty?`,
     and otherwise running `print prompt; line = $stdin.gets; puts; line`.
   - Used by both `Player#query` (`add_history: true`) and the `>2`-area `Gate`
     destination menu (`add_history: false`); referenced in Conventions and
     `TC-1697-087..091`.

---

## Coverage Summary

| Section | AC / Issues Covered | Automated TCs | Manual Checks | Total |
| --- | --- | ---: | ---: | ---: |
| A — Namespace & Gem Layout | AC-1, Q5 | 8 | 0 | 8 |
| B — `DMUD::Realm`, Hierarchy, Cross-Realm, & Tier Settings | AC-2, Q2, Q6 | 26 | 0 | 26 |
| C — Strict Keyword-Only DSL | AC-3, #11, Q1, H1 | 16 | 0 | 16 |
| D — Stateless `Gate`s | AC-4, #12 | 7 | 0 | 7 |
| E — Default Starting `Area` & `visible:`/`enterable:` | AC-5, #13, Q3, H2, H3 | 13 | 0 | 13 |
| F — Pre-Flight Safety, Flags, & All `Gate` Arities | AC-6, #14, #17, Q4, H2, H4 | 25 | 0 | 25 |
| G — End-to-End Runtime, `Exits:`, Style, Docs, & Staging | AC-5, AC-7, H3 | 8 | 3 | 11 |
| **Total** | **AC-1..AC-7 (#11–#14, #17, #32)** | **103** | **3** | **106** |


