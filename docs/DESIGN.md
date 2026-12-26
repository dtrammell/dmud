# DMUD Target Architecture & Settled Design Decisions

> **Scope of this document — target design with Milestone 1 foundation status:**
> - **[docs/ARCHITECTURE.md](ARCHITECTURE.md)** documents the engine **as implemented today** on branch `feature/issue-32-milestone-1-core-dsl` (implementation commit `a5dde34`, SE run #1697): a single-process, single-terminal Ruby gem (`lib/dmud/*.rb`) with no networking, inventory containers, or cryptographic verification yet.
> - **Milestone 1 foundations NOW IMPLEMENTED** ([#32](https://github.com/dtrammell/dmud/issues/32), [#33](https://github.com/dtrammell/dmud/issues/33)): `module DMUD` namespace, `DMUD::Realm` & Option A schema-bounded tier settings (`Realm` -> `Region` -> `Area`, cross-`Realm` `Gate` rejection, `blocked_gate_message`), strict Ruby keyword-argument DSL ([#11](https://github.com/dtrammell/dmud/issues/11)), stateless atomic `Gate` traversal with 1/2/`>2`-area support ([#12](https://github.com/dtrammell/dmud/issues/12), [#14](https://github.com/dtrammell/dmud/issues/14)), `default_start` `Area` and per-endpoint `visible:`/`enterable:` flags ([#13](https://github.com/dtrammell/dmud/issues/13)), runtime-mutable `Gate` (`visible`, `traversable`, `locked`) and `MobileObject` (`movable`, `carryable`) flags with `@proximity` removed ([#17](https://github.com/dtrammell/dmud/issues/17)), `Session.new(..., autostart: false)` opt-out, and interactive TTY EOF handling ([#33](https://github.com/dtrammell/dmud/issues/33)).
> - **Remaining target design (Milestones 2–4, NOT yet implemented):** `Node` hosting, `Client`/`Node` split & non-blocking multi-session loop ([#16](https://github.com/dtrammell/dmud/issues/16)), display preferences ([#19](https://github.com/dtrammell/dmud/issues/19)), custom commands ([#22](https://github.com/dtrammell/dmud/issues/22)), cryptographic rules/provenance ([#23](https://github.com/dtrammell/dmud/issues/23)), installer ([#25](https://github.com/dtrammell/dmud/issues/25)), generative `Area`s ([#26](https://github.com/dtrammell/dmud/issues/26)), recursive Merkle `Container`s / Treap rollups / three-party handoff ([#27](https://github.com/dtrammell/dmud/issues/27)), verifiable RNG ([#29](https://github.com/dtrammell/dmud/issues/29)), and `dmud-p2p` sidecar / JCS wire encoding ([#30](https://github.com/dtrammell/dmud/issues/30)).
> - **[docs/KNOWN_ISSUES.md](KNOWN_ISSUES.md)** and [Section 6](#6-world-building-api-direction--open-design-questions) below track **still-open design questions** and current code quirks separately from settled architectural rulings.

Note on packaging: `docs/DESIGN.md` is repository design documentation and is intentionally omitted from `dmud.gemspec`'s packaged file list (which ships only `lib/**/*.rb`, `LICENSE`, `README.md`, `docs/ARCHITECTURE.md`, and `docs/KNOWN_ISSUES.md`).

## Contents

1. [World Hierarchy & Rule Tiers (`Realm` -> `Region` -> `Area`, plus `Node`)](#1-world-hierarchy--rule-tiers-realm---region---area-plus-node)
2. [Client / Node Split, Non-Blocking `Session`s, & Concurrency](#2-client--node-split-non-blocking-sessions--concurrency)
3. [Gate Traversal & Arity Rules](#3-gate-traversal--arity-rules)
4. [Recursive `Container` Model, Merkle Manifests, & Three-Party Handoff](#4-recursive-container-model-merkle-manifests--three-party-handoff)
5. [Generative Areas Mode](#5-generative-areas-mode)
6. [World-Building API Direction & Open Design Questions](#6-world-building-api-direction--open-design-questions)

---

## 1. World Hierarchy & Rule Tiers (`Realm` -> `Region` -> `Area`, plus `Node`)

**Tracked in:** [#22](https://github.com/dtrammell/dmud/issues/22), [#23](https://github.com/dtrammell/dmud/issues/23) (with failure-flavor link to [#14](https://github.com/dtrammell/dmud/issues/14))

> **Milestone 1 status:** The logical `DMUD::Realm` -> `DMUD::Region` -> `DMUD::Area` hierarchy, deep-frozen `Realm#rules` and `setting_schema`, Option A schema-bounded tier overrides (`effective_setting`), `blocked_gate_message`, and cross-`Realm` `Gate` rejection are **now implemented** in `lib/dmud/realm.rb`, `region.rb`, `area.rb`, and `gate.rb` ([#32](https://github.com/dtrammell/dmud/issues/32)). Physical `Node` hosting, versioned ruleset hashes, and peer verification remain target design for Milestones 2–4 ([#23](https://github.com/dtrammell/dmud/issues/23), [#30](https://github.com/dtrammell/dmud/issues/30)).

### Logical tiers vs. physical hosting

- **`Realm` (root world & immutable core ruleset):** The master container for an entire game world and its authoritative, versioned core ruleset ([#23](https://github.com/dtrammell/dmud/issues/23)). A `Realm` defines fixed gameplay laws — combat mechanics, carry/inventory capacity and slot rules, item schemas, and cryptographic consensus invariants — along with `Realm`-wide flavor settings such as the in-world barrier description shown when a cross-Node `Gate` is unreachable or fails verification ([#14](https://github.com/dtrammell/dmud/issues/14)).
- **`Region` (shared-setting zone within one `Realm`):** An explicitly designer-declared container of connected `Area`s inside a single `Realm` that share environmental or tier settings (biome, gravity, temperature, ambient lighting, generative seed, etc.). A `Region` is usually hosted on a single `Node`, but **may span multiple `Node`s** when operators co-host a zone across servers.
- **`Area` (single room/location):** An individual place (a room, cavern, street, or clearing) belonging to exactly one `Region` (and transitively to that `Region`'s `Realm`).
- **`Node` (running engine instance):** One running DMUD server process. Physical hosting is orthogonal to the `Realm` hierarchy: **a single `Node` can host `Region`s and `Area`s from multiple different `Realm`s simultaneously**, tracking which `Realm` every hosted object belongs to and enforcing that `Realm`'s ruleset on it.

### `Gate` boundary law

`Gate`s can connect `Area`s:
- within the same `Region` (on one `Node` or across `Node`s),
- across different `Region`s within the **same** `Realm` (on one `Node` or across `Node`s),
- **never across different `Realm`s.** Because each `Realm` defines incompatible core rulesets and item schemas, `Realm`s are strictly isolated game universes even when co-hosted on the same `Node`.

```mermaid
flowchart TB
    subgraph Logical["Logical World Hierarchy (no cross-Realm Gates)"]
        subgraph Realm1["Realm A (immutable core ruleset + schema)"]
            Reg1["Region A1 (e.g. Surface Keep)"]
            Reg2["Region A2 (e.g. Sunken Caverns — spans Nodes 1 & 2)"]
            A1["Area: Courtyard"]
            A2["Area: Well Shaft"]
            A3["Area: Grotto"]
            Reg1 --> A1
            Reg2 --> A2
            Reg2 --> A3
            A1 <-- "Intra-Realm Gate (cross-Region)" --> A2
            A2 <-- "Intra-Region Gate (cross-Node)" --> A3
        end
        subgraph Realm2["Realm B (distinct core ruleset)"]
            Reg3["Region B1 (e.g. Orbital Dock)"]
            B1["Area: Airlock"]
            Reg3 --> B1
        end
    end

    subgraph Physical["Physical Engine Hosting"]
        Node1["Node 1 (hosts Reg A1, part of Reg A2, and Reg B1)"]
        Node2["Node 2 (hosts part of Reg A2)"]
    end

    Node1 -. "hosts" .-> A1
    Node1 -. "hosts" .-> A2
    Node1 -. "hosts" .-> B1
    Node2 -. "hosts" .-> A3
```

### Rule-Tier Override Policy (Option A — settled 2026-12-20)

To support local environmental variety across `Region`s and `Area`s without allowing a peer `Node` to weaken consensus rules ([#23](https://github.com/dtrammell/dmud/issues/23)), DMUD uses **schema-bounded tier overrides**:

1. **`Realm` core rules cannot be overridden.** Core mechanics (combat formulas, inventory/container invariants, item provenance rules, handoff validation) are fixed at the `Realm` tier. Neither a `Region`, an `Area`, nor a designer-registered custom command ([#22](https://github.com/dtrammell/dmud/issues/22)) may bypass them.
2. **Explicit `Realm` parameter schema.** A `Realm`'s ruleset schema explicitly declares which environmental or tier parameters are adjustable by lower tiers (for example, `gravity`, `temperature`, `visibility_lighting`, or `encounter_depth_scale`), their valid types and numeric/enum bounds, and a per-parameter flag indicating whether an individual `Area` may override its enclosing `Region`'s value.
3. **Peer verification includes tier conformance.** When a peer `Node` or a `Player`'s `Client` verifies an adjacent `Node` behind a cross-Node `Gate`, it checks both that the peer runs the exact `Realm` ruleset hash and — when a `Region` spans `Node`s or exposes boundary settings — that the peer's declared `Region`/`Area` parameters conform to the `Realm` schema and bounds.

---

## 2. Client / Node Split, Non-Blocking `Session`s, & Concurrency

**Tracked in:** [#16](https://github.com/dtrammell/dmud/issues/16), [#17](https://github.com/dtrammell/dmud/issues/17), [#19](https://github.com/dtrammell/dmud/issues/19), [#22](https://github.com/dtrammell/dmud/issues/22), [#30](https://github.com/dtrammell/dmud/issues/30) (with integrity links to [#23](https://github.com/dtrammell/dmud/issues/23), [#27](https://github.com/dtrammell/dmud/issues/27), [#29](https://github.com/dtrammell/dmud/issues/29))

> **Milestone 1 status:** `Session.new` now accepts `autostart: false` for non-blocking inspection/testing, `Player#prompt_input` centralizes terminal reads, and the unused `Area@proximity = :local` field is removed ([#17](https://github.com/dtrammell/dmud/issues/17)). By default, however, `Session.new` still starts a blocking single-player `loop` with `sleep 1` per turn (`autostart: true`), `Player#query` still drives terminal I/O via `Reline`, and `Gate#enter` still writes raw ANSI clear-screen bytes ([docs/ARCHITECTURE.md](ARCHITECTURE.md#dmudsession-libdmudsessionrb)). The full `Client` / `Node` split, standby sessions, custom commands, and `dmud-p2p` sidecar remain target design for Milestones 2–4.

### Transport-agnostic `Node` and separate `Client`

- **No local vs. remote special case:** A `Node` makes no architectural distinction between a player on the same machine and a player across the internet. Every player connects through a `Client` over a session transport — even for single-player or localhost play. (As a consequence, the unused `Area@proximity = :local` field flagged in [#17](https://github.com/dtrammell/dmud/issues/17) is superseded by uniform session transport and remote `Gate` endpoints; see [Section 6](#6-world-building-api-direction--open-design-questions).)
- **`Client` owns terminal I/O and display preferences:** Interactive line editing and scope-aware tab completion (`Reline`), screen clearing (classic scrolling vs. clear-on-enter), and ANSI color vs. monochrome rendering ([#19](https://github.com/dtrammell/dmud/issues/19)) live entirely in the `Client`.
- **`Player` is strictly the in-world entity:** Inside a `Node`, `Player` represents the character in the world graph (location, stats, recursive inventory containers, active leases), receiving structured events/output over its bound `Session` rather than calling `Reline` or `puts` directly.
- **Non-blocking `Session` lifecycle:** Constructing a `Session` only configures state and returns immediately ([#16](https://github.com/dtrammell/dmud/issues/16)); a `Node` multiplexes many concurrent `Session`s without blocking the main process or imposing a one-second `sleep` between commands.

### Event-loop atomic command ticks + opt-in interaction leases (Option A — settled 2026-12-20)

Multi-user real-time play requires players to act independently without turn-taking delays, while preventing race conditions when two players interact with the same object simultaneously ([#16](https://github.com/dtrammell/dmud/issues/16)):

1. **Non-blocking session I/O, single-threaded atomic command ticks:** Network and local socket I/O across all `Session`s is non-blocking, enqueueing parsed commands onto the `Node`'s event loop. The `Node` executes discrete command ticks sequentially on a single event loop. Multi-object mutations within a tick (such as two players submitting `take sword` simultaneously, or moving an object between `Container`s) execute atomically to completion without OS thread mutexes, lock-ordering deadlocks, or half-mutated object graphs.
2. **Opt-in in-world interaction leases:** Separately from engine memory safety, world objects expose an optional gameplay **interaction lease** mode:
   - **`:none` (default):** No exclusive lock. Multiple players can interact with the same object across ticks (for example, an entire party attacking the same `MOB` or inspecting a statue at the same time).
   - **`:exclusive` (opt-in):** Used for stateful multi-turn mechanisms or puzzles (picking a chest lock, operating a multi-dial mechanism, conversing with a single-customer vendor). While held, competing commands receive an in-world busy message. To prevent AFK grief-locking, `:exclusive` leases automatically release on **idle timeout**, **`Area` exit**, or **`Session` disconnect**.

### Active + Standby Multi-Session Lookahead

To make cross-Node `Gate` travel seamless and catch offline or rule-incompatible peers *before* a player attempts to step through a `Gate` ([#14](https://github.com/dtrammell/dmud/issues/14), [#16](https://github.com/dtrammell/dmud/issues/16), [#23](https://github.com/dtrammell/dmud/issues/23)):

1. **Pre-connecting standby `Session`s:** Whenever a `Player` enters an `Area` containing one or more cross-Node `Gate`s, the `Client` automatically opens authenticated **standby `Session`s** in the background to each adjacent `Node`.
2. **Lookahead availability & rule verification:** Over each standby `Session`, the `Client` checks liveness and verifies the adjacent `Node`'s `Realm` ruleset hash and `Region`/`Area` tier manifest ([#23](https://github.com/dtrammell/dmud/issues/23)). That pre-check determines whether the cross-Node `Gate` is currently traversable before the player ever types `move`.
3. **Promotion and demotion on traversal:** When the `Player` traverses a cross-Node `Gate` and the handoff commits ([Section 4](#4-recursive-container-model-merkle-manifests--three-party-handoff)), the standby `Session` on the destination `Node` promotes to **active**. The previous `Node`'s `Session` demotes to **standby** while the `Player` remains in the adjacent `Area` (keeping return travel instant), and closes cleanly once the `Player` moves to an `Area` no longer adjacent to that `Node`.

```mermaid
flowchart LR
    Client["Player Client (Reline UI + Ed25519 keypair)"]
    subgraph NodeA["Node A"]
        AreaA["Area: Border Watchtower (Player's current Area)"]
    end
    subgraph NodeB["Node B (reachable & rules verified)"]
        AreaB["Area: East Bridge"]
    end
    subgraph NodeC["Node C (offline or ruleset mismatch)"]
        AreaC["Area: Ruined Portal"]
    end

    Client == "Active Session" ==> NodeA
    Client -. "Standby Session (verified OK)" .-> NodeB
    Client -. "Standby Probe (failed -> Gate blocked)" .-> NodeC
    AreaA <-- "Cross-Node Gate (traversable)" --> AreaB
    AreaA x-- "Cross-Node Gate (renders Realm barrier flavor)" --x AreaC
```

### Designer-Registered Custom Commands (Option A — settled 2026-12-26)

World builders can register custom commands (e.g., `"pull lever"`) scoped to specific tiers of the world hierarchy ([#22](https://github.com/dtrammell/dmud/issues/22)):

1. **Scope lookup precedence:** Dispatch searches `Area -> Region -> Realm -> Node -> built-ins` and stops on the first matching command. The `Client`'s `Reline` prompt uses scope-aware tab completion reflecting the player's current effective command set.
2. **Controlled built-in shadowing:** In-world built-ins (`look`, `say`, `move`) **may** be shadowed by scoped designer commands (for example, overriding `look` in a pitch-black room). **Protected `Client`/escape/integrity commands** — `quit`/disconnect, local cryptographic `inventory` manifest audits, and client display settings ([#19](https://github.com/dtrammell/dmud/issues/19)) — execute locally inside `Client` and are **non-shadowable**.
3. **Client-side player macros:** Player-defined macros (the legacy `:custom` stub in `Player#command`) live strictly in `Client`, expanding client-side into standard command text before transmission so untrusted player code never executes on a `Node`.
4. **Consensus sandbox:** Arbitrary `Node`-local Ruby command blocks may freely drive flavor output, room/puzzle state, `Gate` locks, and non-portable local props. Any mutation to portable items, consensus stats, or currency must invoke canonical `Realm` rule transitions ([#23](https://github.com/dtrammell/dmud/issues/23), [#29](https://github.com/dtrammell/dmud/issues/29)) rather than bypassing them.

### Internal Rust `libp2p` Sidecar (`dmud-p2p`), Remote `Gate` Addressing, & Canonical Encoding (Option B — settled 2026-12-26)

DMUD separates networking transport mechanics from the Ruby simulation engine via a bundled sidecar daemon ([#30](https://github.com/dtrammell/dmud/issues/30)):

- **Bundled sidecar daemon:** DMUD bundles an internal Rust `libp2p` sidecar daemon (`dmud-p2p`, modeled on Starbitrage's `sbd`; no standalone public RubyGem is published). Ruby `Node` and `Client` processes talk to `dmud-p2p` over a local Unix Domain Socket at `~/.dmud/p2p.sock` (mode `0600`).
- **Zero-Rust local dev mode:** Because `Session`s are transport-agnostic ([#16](https://github.com/dtrammell/dmud/issues/16)), local development, single-host play, and `rake test` run over in-process/local sockets without requiring `dmud-p2p` or a Rust toolchain.
- **Remote `Gate` addressing:** Cross-Node `Gate` endpoints address targets as `{ realm_id, peer_id, region_id, gate_id, hint_multiaddrs }`, where `peer_id` is authoritative via Kademlia DHT and relay circuits and `hint_multiaddrs` serve only as connection hints.
- **Canonical wire encoding:** All signed envelopes, [#27](https://github.com/dtrammell/dmud/issues/27) Merkle manifests, [#23](https://github.com/dtrammell/dmud/issues/23) provenance events, and [#29](https://github.com/dtrammell/dmud/issues/29) RNG commitments serialize with **RFC 8785 JCS (JSON Canonicalization Scheme)** so signatures and hashes remain bit-for-bit identical across implementations and peer `Node`s.

---

## 3. Gate Traversal & Arity Rules

**Tracked in:** [#12](https://github.com/dtrammell/dmud/issues/12), [#13](https://github.com/dtrammell/dmud/issues/13), [#14](https://github.com/dtrammell/dmud/issues/14), [#17](https://github.com/dtrammell/dmud/issues/17)

> **Milestone 1 status — local traversal implemented:** `DMUD::Gate` is now stateless ([#12](https://github.com/dtrammell/dmud/issues/12)), `Gate#enter` runs full atomic pre-flight checks before removing the traveler from `source_area.contents` (and legacy `Area#exit` is removed, [#14](https://github.com/dtrammell/dmud/issues/14)), 1-area loop, 2-area standard, and `>2`-area interactive destination menu arities are implemented ([#14](https://github.com/dtrammell/dmud/issues/14)), `@game_entrance` is replaced by `Area#default_start` and per-endpoint `visible:`/`enterable:` flags ([#13](https://github.com/dtrammell/dmud/issues/13)), and `visible`/`traversable`/`locked`/`movable`/`carryable` are enforced runtime flags ([#17](https://github.com/dtrammell/dmud/issues/17)). Cross-Node remote `Gate` handoff and fraud-proof barriers remain target design ([#23](https://github.com/dtrammell/dmud/issues/23), [#27](https://github.com/dtrammell/dmud/issues/27), [#30](https://github.com/dtrammell/dmud/issues/30)).

### Stateless `Gate` instances ([#12](https://github.com/dtrammell/dmud/issues/12))

A `Gate` instance holds only structural and designer-configured state (`id`, `metadata`, connected `Area` endpoints and per-side visibility, lock/traversability state from [#17](https://github.com/dtrammell/dmud/issues/17), and any `gate_specific` rule/hook). Per-traversal context — the traveling object, resolved source `Area`, and chosen destination `Area` — is passed per call (or carried in an ephemeral traversal context object) rather than written to `@object`, `@source_area`, or `@destination_area` on the `Gate`.

### Failed-move invariant & `Realm` barrier flavor ([#14](https://github.com/dtrammell/dmud/issues/14), [#17](https://github.com/dtrammell/dmud/issues/17))

- **Failed moves stay put:** Any denied or failed traversal — a locked `Gate` (`@locked`, [#17](https://github.com/dtrammell/dmud/issues/17)), `@traversable == false`, a `gate_specific` rejection, a cancelled multi-destination prompt, or a cross-Node `Gate` whose peer `Node` is offline, times out during handoff, or fails `Realm`/`Region` rule verification — **leaves the traveler in the source `Area`** (`Area#contents` and `object.location` unchanged) and never crashes the `Session`. Removal from the source `Area` happens atomically with destination placement (locally in a single event-loop tick, or remotely at the `COMMIT` step of the handoff protocol in [Section 4](#4-recursive-container-model-merkle-manifests--three-party-handoff)).
- **`Realm`-configured barrier flavor:** When a cross-Node `Gate` cannot be traversed because the remote `Node` is unreachable or fails cryptographic rule verification, the player sees an immersive in-world message configured on the `Realm` (for example, *"A shimmering magical barrier blocks the archway."* in a fantasy `Realm`, or *"Emergency bulkheads seal the corridor."* in a sci-fi `Realm`) rather than raw socket exceptions.

### Retained `Gate` arities & game entrance behavior ([#13](https://github.com/dtrammell/dmud/issues/13), [#14](https://github.com/dtrammell/dmud/issues/14))

All three non-empty `Gate` arities are intentionally kept in the architecture (settled 2026-11-27):

| Connected `Area`s | Status | Target behavior |
| --- | --- | --- |
| **2 `Area`s** | Kept (standard) | Resolves the endpoint other than the traveler's current `Area`; honors per-side `visible` flags in exit listings. |
| **1 `Area` (loop)** | Kept | Returns the traveler to the same `Area` with loop messaging; used for disorienting mazes and boundary caps in generative dungeons ([#26](https://github.com/dtrammell/dmud/issues/26)). |
| **> 2 `Area`s (hub/portal)** | Kept | Prompts the player with a destination choice menu among visible/eligible endpoints (or aborts cleanly in place if cancelled) instead of leaving destination `nil` and crashing ([#14](https://github.com/dtrammell/dmud/issues/14)). |

**Initial spawn vs. subsequent traversal ([#13](https://github.com/dtrammell/dmud/issues/13)):** Entering the world on initial session start must place the `Player` cleanly without relying on a `@game_entrance` flag that overwrites `object.location` on later traversals. Once a `Player` is in an `Area`, every `Gate` resolves source and destination strictly from the `Player`'s actual current `Area`.

---

## 4. Recursive `Container` Model, Merkle Manifests, & Three-Party Handoff

**Tracked in:** [#19](https://github.com/dtrammell/dmud/issues/19), [#23](https://github.com/dtrammell/dmud/issues/23), [#27](https://github.com/dtrammell/dmud/issues/27), [#29](https://github.com/dtrammell/dmud/issues/29), [#30](https://github.com/dtrammell/dmud/issues/30) (preserving [#14](https://github.com/dtrammell/dmud/issues/14) and using [#16](https://github.com/dtrammell/dmud/issues/16) standby `Session`s)

Today, `Area@contents` is a flat Ruby `Array`, `Player` has no inventory structure (`inventory` is a no-op stub, [#15](https://github.com/dtrammell/dmud/issues/15)), and `Item` has no containment or serialization model. For distributed cross-Node travel, DMUD unifies containment under a recursive Merkle-hashed `Container` tree paired with an atomic three-party handoff protocol.

### `Player` as root `Container` ([#17](https://github.com/dtrammell/dmud/issues/17), [#27](https://github.com/dtrammell/dmud/issues/27))

- **Unified containment:** `Area`s, `Player`s (and `NPC`/`MOB` inventories), and container `Item`s (equipped/worn slots, backpacks, nested bags, belt pouches, cases) share a recursive `Container` model.
- **`Realm`-enforced container invariants:** Every insertion or transfer checks `MobileObject` carryability/movability ([#17](https://github.com/dtrammell/dmud/issues/17)), `Realm`-defined equipment slot categories, maximum container nesting depth, weight/volume/count limits, and **cycle prevention** (no container can directly or transitively contain itself).

### Bottom-up Merkle manifest tree (`SHA-256` + `Ed25519`) ([#19](https://github.com/dtrammell/dmud/issues/19), [#23](https://github.com/dtrammell/dmud/issues/23), [#27](https://github.com/dtrammell/dmud/issues/27))

Each node in a `Player`'s containment tree serializes deterministically using **RFC 8785 JCS** ([#30](https://github.com/dtrammell/dmud/issues/30)) into a canonical manifest, hashed bottom-up with `SHA-256` and signed with `Ed25519` (matching Ruby's `digest`/`openssl` stdlib and `libp2p` key primitives):

1. **Leaf `Item` manifest:** Commits to `(schema_version, object_id, realm_id, archetype, attributes, provenance)` -> `item_hash = SHA-256(canonical_item)`.
2. **Intermediate `Container` manifest:** Commits to the container's own item/slot metadata plus the **ordered list of child `manifest_hash` digests** -> `container_hash = SHA-256(canonical_container)`.
3. **`Player` root manifest:** Commits to `Player` identity (`player_id`), `Realm` stats/state, and top-level equipped/carried `container_hash` / `item_hash` digests -> **`player_root_hash`**.

**Why a bottom-up Merkle tree instead of a flat blob hash:** When receiving `Node B` inspects an incoming handoff, it walks the tree bottom-up, validating every individual `Item` and `Container` against the `Realm`'s fixed ruleset ([#23](https://github.com/dtrammell/dmud/issues/23), Option A) while recomputing digests up to `player_root_hash`. Any rule violation or tampered child pinpoints the exact offending sub-container immediately and enables compact fraud/audit proofs later.

**Display-preference envelope separation ([#19](https://github.com/dtrammell/dmud/issues/19)):** Per-player presentation preferences (classic scrolling vs. clear-on-enter screen mode, ANSI color vs. monochrome) travel alongside the gameplay manifest inside the signed handoff envelope rather than inside `player_root_hash`, so toggling terminal preferences mid-session never mutates cryptographic gameplay state hashes.

```mermaid
flowchart BT
    Coin["Leaf Item: Gold Coin<br/>item_hash = SHA-256(...)"]
    Gem["Leaf Item: Ruby Gem<br/>item_hash = SHA-256(...)"]
    Sword["Leaf Item: Iron Sword<br/>item_hash = SHA-256(...)"]
    Pouch["Container Item: Belt Pouch<br/>container_hash = SHA-256(meta + [coin, gem])"]
    Pack["Container Item: Backpack<br/>container_hash = SHA-256(meta + [pouch])"]
    Equip["Equipped Slot: Main Hand<br/>container_hash = SHA-256(slot + [sword])"]
    PlayerRoot["Player Root Manifest<br/>player_root_hash = SHA-256(stats + [equip, pack])"]
    Envelope["Signed Handoff Envelope<br/>{ handoff_id, player_seq, player_root_hash, manifest_tree,<br/>display_prefs (#19), sig_Client, sig_NodeA }"]

    Coin --> Pouch
    Gem --> Pouch
    Pouch --> Pack
    Sword --> Equip
    Pack --> PlayerRoot
    Equip --> PlayerRoot
    PlayerRoot --> Envelope
```

### Player Client Integrity Participation (Option A — settled 2026-12-20)

Rather than treating cross-Node travel as purely Node-to-Node custody over a passive dumb terminal, DMUD uses a **three-party integrity model** (`Sending Node A` + `Receiving Node B` + `Player Client`, [#23](https://github.com/dtrammell/dmud/issues/23), [#27](https://github.com/dtrammell/dmud/issues/27)):

- **Player `Ed25519` identity:** Each `Player` / `Client` holds an `Ed25519` keypair (stored persistently in `~/.dmud/`, [#25](https://github.com/dtrammell/dmud/issues/25)), with `player_id` cryptographically anchored to `player_pubkey`.
- **`Session` authentication & peer rule auditing:** The `Client` authenticates both its active `Session` and its pre-connected standby `Session`s ([#16](https://github.com/dtrammell/dmud/issues/16)) using its keypair, and independently verifies adjacent `Node`s' `Realm`/`Region` rule manifests before treating cross-Node `Gate`s as traversable.
- **Outgoing handoff verification & co-signing:** Before cross-Node departure, the `Client` verifies that the outgoing manifest tree and `player_root_hash` match its expected inventory/state and **co-signs** the handoff intent (`sig_Client`). A rogue or buggy sending `Node` cannot unilaterally strip legal items or mutate inventory on departure without failing the `Client`'s co-signature check.
- **Independent receipt witness:** The `Client` retains signed handoff receipts (`SignedAccept`, `SignedCommit`) linked along a monotonic `player_seq` counter as an independent audit trail.

### Atomic Three-Step Handoff Handshake (`PREPARE -> ACCEPT -> COMMIT`) ([#27](https://github.com/dtrammell/dmud/issues/27))

A naive two-step `SEND -> ACK` transfer cannot prevent both **player cloning** (if `Node B` activates on `ACK` but the network drops `ACK` before `Node A` receives it, causing `Node A` to roll back) and **void loss** (if `Node A` deletes the player before hearing `ACK`). DMUD resolves this with a **lease-bounded three-step handshake**:

1. **`PREPARE` (`Client` + `Node A` -> `Node B`):**
   - `Node A` places the `Player` into a short-TTL `in_transit` freeze: the `Player` remains resident in the source `Area` on `Node A` ([#14](https://github.com/dtrammell/dmud/issues/14)), but inventory and state mutations are paused for the duration of the lease.
   - The `Client` verifies `player_root_hash` and co-signs `(handoff_id, gate_id, player_seq, player_root_hash)`.
   - `Node A` sends the signed `PREPARE` envelope — `{ handoff_id, realm_id, ruleset_hash, gate_id, player_id, player_seq, lease_expires_at, manifest_tree, player_root_hash, display_prefs, sig_Client, sig_A }` — to `Node B`.
2. **`ACCEPT` (`Node B` -> `Node A`, witnessed by `Client`):**
   - `Node B` checks `ruleset_hash`, verifies `sig_A` and `sig_Client`, validates every `Item` and `Container` bottom-up against the `Realm` ruleset, and confirms `recomputed_root == player_root_hash`.
   - `Node B` stages the `Player` in an **inactive** holding state tied to `lease_expires_at` and returns **`SignedAccept = Sign_B("ACCEPT", handoff_id, player_seq, player_root_hash, lease_expires_at)`**.
   - Because `SignedAccept` signs `player_root_hash`, `Node A` receives cryptographic, non-repudiable proof that `Node B` accepted the **exact, unmodified** `Player` tree.
3. **`COMMIT` (`Node A` -> `Node B`, with `Client` standby relay):**
   - `Node A` verifies `SignedAccept`, atomically removes the `Player` from the source `Area`, records a local departure tombstone `(player_seq, SignedAccept)`, and emits **`SignedCommit = Sign_A("COMMIT", handoff_id, player_seq, player_root_hash)`**.
   - Upon receiving `SignedCommit` before `lease_expires_at`, `Node B` activates the `Player` in the destination `Area`. The `Client` promotes its standby `Session` on `Node B` to **active** and demotes `Node A`'s `Session` to **standby** ([#16](https://github.com/dtrammell/dmud/issues/16)).
   - **Partition resilience via `Client` relay:** Because the `Client` already holds open `Session`s to both `Node A` and `Node B`, `Node A` also delivers `SignedCommit` to the `Client`, allowing the `Client` to relay `SignedCommit` over its standby `Session` to `Node B` if the direct `A -> B` connection hiccups right after `Node A` commits.
   - **Timeout / clean abort:** If `lease_expires_at` passes without `SignedCommit` (or if `Node B` rejects `PREPARE`), `Node B` discards the inactive staged state and `Node A` unfreezes the `Player` in the source `Area` with the `Realm`'s blocked-gate message — guaranteeing zero duplication and zero player loss ([#14](https://github.com/dtrammell/dmud/issues/14)).
   - **Replay protection:** Monotonic `player_seq` (hash-linked to the prior handoff receipt) plus unique `handoff_id` and short lease TTL prevent replay of older manifests.

```mermaid
sequenceDiagram
    participant Client as Player Client (Ed25519)
    participant NodeA as Sending Node A
    participant NodeB as Receiving Node B

    Note over Client,NodeB: Client already holds Active Session on A + verified Standby Session on B (#16)
    Client->>NodeA: "move east bridge"
    NodeA->>NodeA: Freeze Player (in_transit lease, still in source Area)
    NodeA->>Client: Outgoing manifest summary + player_root_hash
    Client->>Client: Verify expected inventory & player_root_hash
    Client-->>NodeA: sig_Client(handoff_id, gate_id, player_seq, player_root_hash)
    NodeA->>NodeB: 1. PREPARE (manifest_tree, player_root_hash, display_prefs, sig_Client, sig_A)
    NodeB->>NodeB: Verify ruleset_hash, sig_A, sig_Client & bottom-up Merkle tree
    NodeB->>NodeB: Stage Player (inactive until COMMIT, expires at lease_expires_at)
    NodeB-->>NodeA: 2. ACCEPT (SignedAccept over handoff_id, player_seq, player_root_hash)
    NodeA->>NodeA: Verify SignedAccept, remove Player from source Area, log tombstone
    NodeA->>NodeB: 3. COMMIT (SignedCommit)
    NodeA-->>Client: SignedAccept + SignedCommit receipt (Client can relay COMMIT to B if needed)
    NodeB->>NodeB: Activate Player in destination Area
    Note over Client,NodeB: Standby Session on B promotes to Active; Session on A demotes to Standby
```

### Inventory & Tier Stat Modifier Rollups (Augmented Treap — design reference, 2026-12-20)

To compute derived character stats deterministically across equipped gear, `Region`/`Area` environmental modifiers, and buffs without equip-order exploits ([#23](https://github.com/dtrammell/dmud/issues/23), [#27](https://github.com/dtrammell/dmud/issues/27)), modifiers are stored in an **augmented Treap** over associative affine transformations `f(x) = a*x + b`:

- **Canonical BST ordering:** Nodes are keyed by `(Realm_precedence_tier, object_id)`, enforcing a single canonical application order across gear, environmental tier modifiers, and buffs regardless of equip or entry order (`O(log N)` updates, `O(1)` root reads, zero equip-order exploits).
- **Deterministic heap priority:** Heap priorities are derived from `SHA-256(object_id)` so tree shape is deterministic and independent of insertion history.
- **Exact arithmetic (no floats):** Coefficients `(a, b)` **must** use Ruby exact `Rational`s or fixed-point integers — never IEEE-754 floats — so affine composition `(f2 ∘ f1)(x) = (a2*a1)*x + (a2*b1 + b2)` stays bit-for-bit associative across rotations and across peer `Node`s.

### Anti-Collusion Provenance (Option A — settled 2026-12-26) & Cooperative Verifiable RNG (settled 2026-12-26)

Three-party handoffs ([#27](https://github.com/dtrammell/dmud/issues/27)) stop a rogue `Node` from mutating state *against* a `Player`'s will, but do not by themselves stop a **colluding `Player` and friendly `Node`** from minting unearned valid-schema loot or currency. DMUD closes that gap with lightweight per-player provenance chains, bounded `Realm` faucets, and pipelined verifiable RNG ([#23](https://github.com/dtrammell/dmud/issues/23), [#29](https://github.com/dtrammell/dmud/issues/29)):

1. **Per-`Player` hash-chained provenance log (`player_seq`):** Consensus-affecting deltas (portable loot, XP/stats, currency, two-party trades) append signed, RFC 8785 JCS-canonical ([#30](https://github.com/dtrammell/dmud/issues/30)) events to the `Player`'s own hash-linked chain rather than requiring a global live blockchain or live witness quorum per drop.
2. **`Realm` faucet & rate budgets:** `Realm` schemas bound portable minting tiers and rates per depth and peer-timestamped epoch. Unlimited non-portable/cosmetic local props remain allowed as long as they cannot cross `Node`s or buff consensus stats.
3. **Cooperative `Client` + `Node` Verifiable RNG ([#29](https://github.com/dtrammell/dmud/issues/29)):** DMUD uses a pipelined **reverse hash-chain commit-reveal** protocol:
   - At `Session` establishment (rotated every `K` rolls, e.g., `K = 1000`), `Node` and `Client` commit signed reverse hash-chain tips `N_K = SHA-256^K(seed_N)` and `C_K = SHA-256^K(seed_C)`.
   - On roll `i`, `Client` signs `(session_id, player_seq, roll_seq, action_digest, C_{K-i})` inside the command packet (zero extra RTT).
   - `Node` verifies `SHA-256(C_{K-i}) == C_{K-i+1}`, reveals `N_{K-i}`, and derives the roll via `HMAC-SHA256` with rejection sampling — mixing `peer_epoch_entropy` on portable loot mints and `C1 || C2 || N` for PvP.
   - Because `N_{K-i}` is uniquely pinned by `N_{K-i+1}`, dropping the connection cannot force a different re-roll on reconnect.
4. **Fraud proofs & peer reputation:** Invalid provenance or RNG commitments fail handoff at receiving `Node B` (leaving the traveler in the source `Area` with the `Realm`'s barrier flavor, [#14](https://github.com/dtrammell/dmud/issues/14)) and yield a self-contained signed fraud proof that peers can share for reputation enforcement.

---

## 5. Generative Areas Mode

**Tracked in:** [#26](https://github.com/dtrammell/dmud/issues/26) (integrating with [#13](https://github.com/dtrammell/dmud/issues/13), [#14](https://github.com/dtrammell/dmud/issues/14), [#17](https://github.com/dtrammell/dmud/issues/17), [#23](https://github.com/dtrammell/dmud/issues/23))

Alongside hand-authored `Area` graphs, DMUD supports a **generative mode** in which unexplored territory builds itself lazily as `Player`s push beyond frontier `Gate`s ([#26](https://github.com/dtrammell/dmud/issues/26)):

- **Lazy frontier, permanent world:** When a `Player` traverses a generative frontier `Gate` into an unvisited `Area`, the hosting `Node` materializes that `Area` (theme/description from `Region` biome templates, onward `Gate`s, and optional `MOB`s, `NPC`s, traps, or loot) and persists it as a **permanent** part of the world for all subsequent visitors.
- **Depth-scaled difficulty:** `Gate`s that change vertical level (staircases, trapdoors, ladders, sinkholes) increment or decrement an integer `depth` value inherited across generation. Deeper strata scale up encounter difficulty — tougher `MOB`s, deadlier traps, and higher-tier loot — within bounds declared by the `Realm` ruleset ([#23](https://github.com/dtrammell/dmud/issues/23)).

### Two-Phase TinyKeep Adaptation (settled design reference, 2026-12-19)

To give text-MUD dungeons natural spatial loops, landmarks, and corridor pacing — while still keeping exploration lazy and deterministically verifiable by peer `Node`s ([#23](https://github.com/dtrammell/dmud/issues/23)) — DMUD adapts Phi Dinh's **TinyKeep** procedural dungeon algorithm into a **two-phase topological pipeline**:

1. **Phase 1 — Deterministic Stratum Graph Skeleton (computed in math per `(realm_rules_hash, region_seed, depth)`):**
   When the first explorer enters a new generative stratum/chunk, the `Node` computes only the lightweight room-and-edge skeleton in milliseconds:
   - **Virtual room spawn & separation:** Spawn overlapping virtual 2D `(x, y, w, h)` boxes in a tight radius and run simple axis-aligned bounding-box (AABB) separation physics until overlaps resolve.
   - **Primary room selection:** Promote boxes above a size threshold to **primary rooms**; leave smaller boxes dormant.
   - **Delaunay triangulation:** Triangulate primary room centers into a planar neighbor mesh with zero crossing edges (using relative `(dx, dy)` vectors and distances to drive directional or distance-flavored `Gate` names).
   - **Minimum Spanning Tree (MST) + ~10–15% loop chords:** Extract an MST so 100% of primary rooms are guaranteed reachable, then re-introduce ~10–15% of discarded Delaunay edges so the dungeon contains tactical loops and shortcuts rather than pure tree backtracking. Re-added loop chords serve as natural candidates for `visible: false` secret passages ([#13](https://github.com/dtrammell/dmud/issues/13)) or locked shortcut `Gate`s ([#17](https://github.com/dtrammell/dmud/issues/17)).
   - **Corridor routing & minor-room activation:** Route virtual L-shaped corridors along surviving edges; any dormant minor boxes intersected along a corridor wake up as **interstitial `Area`s** (hallways, chokepoints, traps, side alcoves) linking **landmark `Area`s** (primary chambers housing major encounters, `NPC`s, or depth-changing `Gate`s).
2. **Phase 2 — Lazy `Area` & `Gate` Materialization:**
   Individual `Area` instances, prose descriptions, contents, and onward frontier `Gate`s are hydrated lazily from the skeleton only as `Player`s actually traverse into them, then saved permanently. Because Phase 1's skeleton is a pure deterministic function of `(realm_rules_hash, region_seed, depth)`, peer `Node`s ([#23](https://github.com/dtrammell/dmud/issues/23)) can independently recompute and audit that generated `Area`/`Gate` topology obeys the `Realm`'s generator rules.

```mermaid
flowchart LR
    Seed["Inputs:<br/>(realm_rules_hash, region_seed, depth)"]
    Push["1. Virtual AABB Spawn<br/>& Separation Push"]
    Main["2. Promote Primary Rooms<br/>(leave minor boxes dormant)"]
    Delaunay["3. Delaunay Triangulation<br/>(planar neighbor mesh)"]
    MST["4. MST + ~10-15% Chords<br/>(guaranteed reachability + loops)"]
    Corridors["5. L-Corridors Wake<br/>Intersected Minor Rooms"]
    Lazy["Phase 2: Lazy Hydration on Traversal<br/>Primary -> Landmark Areas<br/>Minor -> Interstitial Areas"]

    Seed --> Push --> Main --> Delaunay --> MST --> Corridors --> Lazy
```

---

## 6. World-Building API Direction & Open Design Questions

### Ruby gem DSL first

World authoring targets a **clean Ruby gem DSL first** — developers compose worlds directly in Ruby scripts that `require 'dmud'` (evolving from `examples/example_world.rb`). Any visual GUI world-builder or external code-generator is deferred until the Ruby constructor/DSL ergonomics and distributed runtime are settled.

### Still-open design questions

The items below are **explicitly not settled yet**. Keep them separate from the architectural rulings in Sections 1–5 when planning implementation work:

| Topic | Issue(s) | What remains open |
| --- | --- | --- |
| **Developer tutorial & generated API docs** | [#10](https://github.com/dtrammell/dmud/issues/10) | Writing the hands-on *"Build your first world"* guide and API reference (unblocked now that Milestone 1's keyword-argument DSL, [#11](https://github.com/dtrammell/dmud/issues/11), has landed). |
| **Built-in `say`, `look`, and `inventory`** | [#15](https://github.com/dtrammell/dmud/issues/15) | Concrete output formatting and behavior for room-scoped speech (`say`/`yell`), room/target inspection (`look`), and recursive `Container` display (`inventory`). |
| **Installer config format & `bin/` wrappers** | [#25](https://github.com/dtrammell/dmud/issues/25) | The two-directory convention is set — user-chosen visible install path (default `~/dmud/` for `<install>/gems`, worlds, logs) plus fixed hidden `~/.dmud/` for persistent config, `Ed25519` keys ([#23](https://github.com/dtrammell/dmud/issues/23), [#27](https://github.com/dtrammell/dmud/issues/27)), and display preferences ([#19](https://github.com/dtrammell/dmud/issues/19)) — while the `~/.dmud/config` file format (YAML, TOML, or Ruby), `bin/` wrapper scripts (`dmud`, `dmud-node`), and interaction with standalone `gem install dmud` remain open. |
| **Generative persistence & stratum caps** | [#26](https://github.com/dtrammell/dmud/issues/26) | On-disk persistence format for permanently materialized `Area`s, template DSL syntax, and hard caps on `Area`s per `Region`/depth (sealing dead ends vs. closing frontiers with 1-area loop `Gate`s). |
