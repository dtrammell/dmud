# Known Issues

This is a plain-language summary of remaining limitations, quirks, and planned
design work in DMUD, grouped by area. Every item links to its tracked issue on
the [issue tracker](https://github.com/dtrammell/dmud/issues); read the issue
for the full discussion. Everything here was checked against branch
`feature/issue-32-milestone-1-core-dsl` at implementation commit
`a5dde347a782bf0f6b7028f6286396ba12582cc7` (SE run #1697, `rake test`: 215
runs, 13603 assertions, 0 failures, 0 errors) and by running
`examples/example_world.rb` directly.

SE run #1697 ([#32](https://github.com/dtrammell/dmud/issues/32) and
[#33](https://github.com/dtrammell/dmud/issues/33)) resolved
[#11](https://github.com/dtrammell/dmud/issues/11) (strict keyword-argument
DSL), [#12](https://github.com/dtrammell/dmud/issues/12) (stateless `Gate`
traversal), [#13](https://github.com/dtrammell/dmud/issues/13)
(`default_start` `Area` and per-endpoint `visible:`/`enterable:` flags),
[#14](https://github.com/dtrammell/dmud/issues/14) (atomic `Gate` pre-flight
and `>2`-area destination menu), and
[#17](https://github.com/dtrammell/dmud/issues/17) (runtime
`visible`/`traversable`/`locked`/`movable`/`carryable` flags and
removal of unused `Area@proximity`), building on SE run #1502
([#21](https://github.com/dtrammell/dmud/issues/21), which fixed #1–#9 and
packaged the gem in [#20](https://github.com/dtrammell/dmud/issues/20)). Those
resolved entries have been removed from this document rather than kept as
"fixed" trivia.

## Current limitations and quirks

### Commands

- **`say`, `look`, and `inventory` are recognized but still do nothing**
  ([#15](https://github.com/dtrammell/dmud/issues/15), open).
  `DMUD::Player#command` has explicit `:say`/`:look`/`:inventory` branches,
  but each one just returns `true` — none of them produce any player-visible
  output yet.

### Session lifecycle

- **`Session.new` still defaults to a blocking single-player loop**
  ([#16](https://github.com/dtrammell/dmud/issues/16), open).
  `Session.new` now accepts `autostart: false` so callers can construct and
  inspect a session (or run automated tests) without blocking, and both
  non-TTY pipe EOF and interactive TTY Ctrl-D exit cleanly
  ([#33](https://github.com/dtrammell/dmud/issues/33), fixed). However,
  `autostart:` still defaults to `true`, entering a blocking single-player
  loop with `sleep 1` between turns until Milestone 2's `Client`/`Node`
  split lands.

### Documentation

- **There is still no "Build your first world" tutorial or generated API
  reference** ([#10](https://github.com/dtrammell/dmud/issues/10), open).
  This README/ARCHITECTURE/KNOWN_ISSUES set covers what exists today; the
  hands-on tutorial is now unblocked following Milestone 1's keyword-argument
  DSL ([#11](https://github.com/dtrammell/dmud/issues/11), resolved).

## Planned design work (not yet implemented)

These are forward-looking proposals, not bugs in the current code — listed
separately from the quirks above so a reader doesn't mistake "not built
yet" for "broken." See **[docs/DESIGN.md](DESIGN.md)** for the full record
of settled architectural decisions across these items and the remaining
open design questions.

- **Per-player display settings** ([#19](https://github.com/dtrammell/dmud/issues/19), open).
  Letting a player choose classic (no screen clears) vs. modern (clear on
  entering an Area) display, and ANSI color vs. monochrome, handled by the
  `Client` and carried in the cross-node handoff envelope outside the
  gameplay Merkle hash ([docs/DESIGN.md](DESIGN.md#4-recursive-container-model-merkle-manifests--three-party-handoff)).
  `Gate#enter` still clears the screen at the start of traversal as the
  hardcoded interim default.
- **Designer-registered custom commands with scope**
  ([#22](https://github.com/dtrammell/dmud/issues/22), open). A proposed
  API for world builders to register commands (e.g. `"pull lever"`) with
  scope-aware tab completion. Scope lookup precedence
  (`Area -> Region -> Realm -> Node -> built-ins`), controlled in-world
  shadowing (with protected `Client` commands non-shadowable),
  `Client`-side player macros (the legacy `:custom` stub), and the
  `Node` consensus sandbox are settled — see
  [docs/DESIGN.md](DESIGN.md#2-client--node-split-non-blocking-sessions--concurrency).
- **Cryptographic cross-node rule enforcement & anti-collusion provenance**
  ([#23](https://github.com/dtrammell/dmud/issues/23), open). Milestone 1 laid
  the non-cryptographic `DMUD::Realm` + Option A schema-bounded tier
  settings foundation in `lib/dmud/realm.rb`, `region.rb`, and `area.rb`
  (deep-frozen `rules` and `setting_schema`, `effective_setting`,
  cross-`Realm` `Gate` rejection). Versioned ruleset hashes, three-party
  integrity with `Player` `Client` participation, per-`Player`
  `player_seq` hash-chained provenance logs, `Realm` faucet/rate budgets,
  and signed fraud proofs remain unimplemented — see
  [docs/DESIGN.md](DESIGN.md#4-recursive-container-model-merkle-manifests--three-party-handoff).
- **Interactive/unattended installer and `~/.dmud/` layout**
  ([#25](https://github.com/dtrammell/dmud/issues/25), open). An installer
  that prompts for a visible install directory (default `~/dmud/`, for
  `<install>/gems`, worlds, and logs, with `--prefix` / `-y` flags for
  unattended runs) while storing persistent config and keys in `~/.dmud/`.
- **Generative `Area`s mode with depth-scaled difficulty**
  ([#26](https://github.com/dtrammell/dmud/issues/26), open). Lazy frontier
  `Area` generation that persists permanently once explored, scaling
  difficulty across depth-changing `Gate`s using a deterministic two-phase
  TinyKeep graph-skeleton adaptation
  ([docs/DESIGN.md](DESIGN.md#5-generative-areas-mode)).
- **Recursive `Container` Merkle manifests, Treap stat rollups, and atomic cross-node handoff**
  ([#27](https://github.com/dtrammell/dmud/issues/27), open). Unifying
  `Player`, container `Item`, and `Area` containment under a bottom-up
  `SHA-256` Merkle manifest tree, augmented-Treap stat modifier rollups
  over exact affine transformations, and a lease-bounded `PREPARE -> ACCEPT
  -> COMMIT` handoff handshake co-signed by the `Player`'s `Ed25519`
  `Client` keypair
  ([docs/DESIGN.md](DESIGN.md#4-recursive-container-model-merkle-manifests--three-party-handoff)).
- **Cooperative `Client` + `Node` verifiable RNG**
  ([#29](https://github.com/dtrammell/dmud/issues/29), open). Pipelined
  reverse hash-chain commit-reveal RNG (`N_K`, `C_K`, `HMAC-SHA256`
  with rejection sampling) folded into command packets with zero extra RTT,
  mixing `peer_epoch_entropy` on portable loot mints and `C1 || C2 || N`
  for PvP
  ([docs/DESIGN.md](DESIGN.md#4-recursive-container-model-merkle-manifests--three-party-handoff)).
- **Internal Rust `libp2p` sidecar daemon (`dmud-p2p`), remote `Gate` addressing, and RFC 8785 JCS encoding**
  ([#30](https://github.com/dtrammell/dmud/issues/30), open). Bundled
  Rust `libp2p` sidecar talking to Ruby `Node`/`Client` over
  `~/.dmud/p2p.sock` (with zero-Rust local dev mode), authoritative
  `peer_id` remote `Gate` addressing, and RFC 8785 JCS canonical JSON
  serialization across signed envelopes, manifests, provenance events, and
  RNG commitments
  ([docs/DESIGN.md](DESIGN.md#2-client--node-split-non-blocking-sessions--concurrency)).
