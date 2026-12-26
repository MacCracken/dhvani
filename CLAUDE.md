# dhvani — Claude Code Instructions

> **Core rule**: this file is **preferences, process, and procedures** —
> durable rules that change rarely. Volatile state (current version,
> module line counts, port progress, test counts, consumers) lives in
> [`docs/development/state.md`](docs/development/state.md).
> Do not inline state here.

## Project Identity

**dhvani** — Cyrius port of a Rust project (23695 lines preserved at `rust-old/`).

- **Type**: Port (Rust → Cyrius)
- **License**: GPL-3.0-only
- **Language**: Cyrius (toolchain pinned in `cyrius.cyml [package].cyrius`)
- **Version**: `VERSION` at the project root is the source of truth — do not inline the number here
- **Standards**: [First-Party Standards](https://github.com/MacCracken/agnosticos/blob/main/docs/development/applications/first-party-standards.md) · [First-Party Documentation](https://github.com/MacCracken/agnosticos/blob/main/docs/development/applications/first-party-documentation.md)

## Goal

dhvani (ध्वनि — "sound") **owns the core audio engine for AGNOS**: sample
buffers, format conversion (i16/i24/i32/f32/f64/u8), mixing, resampling, DSP
effects (biquad/SVF/EQ/dynamics/reverb/delay/…), MIDI (v1/v2, voice, routing),
spectral & temporal analysis (FFT/STFT/chroma/key/beat/onset/loudness), a
processing graph, metering, and ALSA device I/O via vani. Feature-gated layers wrap the
sibling synthesis engines — naad (synthesis), svara (voice), prani (creature),
garjan (environment), ghurni (mechanical), nidhi (sampler), goonj (acoustics).
Consumers: **shruti** (DAW), **jalwa** (media player), **aethersafta**
(compositor audio), **kiran** (game audio).

## Current State

> Volatile state lives in [`docs/development/state.md`](docs/development/state.md) —
> port progress, surface parity, in-flight work. Refreshed every release.

This file (`CLAUDE.md`) is durable rules.

## Scaffolding

Project was scaffolded with `cyrius port`. Original Rust at `rust-old/` is the reference oracle — do not modify it; cross-check the port against it.

## Quick Start

```sh
cyrius deps                              # resolve dependencies
cyrius build src/main.cyr build/dhvani    # compile
cyrius test                              # run every suite under tests/ (CI does this)
cyrius test tests/hw/device.tcyr         # one suite (without a sound card this one skips by name)
```

**Hardware tests live in `tests/hw/`.** As of Cyrius **6.5.x** bare `cyrius test`
(what CI runs) **recurses into `tests/` subdirectories**, so `tests/hw/` is NO
longer excluded from CI — the pre-6.5 "top-level only" split is gone. Those suites
need real audio hardware (`/dev/snd`, e.g. device enumeration), so each one
**self-gates at runtime**: the hardware group prints a named SKIP when the
capability is missing, while hardware-free groups in the same file still assert,
keeping headless CI green while a box with a sound card still runs the real
assertions. Follow that pattern for any new `tests/hw/` suite — a runtime check on
the actual result, never an `#ifdef`/CI env flag.

**Never skip by exiting early.** Since Cyrius 6.6.11 a `.tcyr` whose source calls
`assert_summary(` passes only if it exits 0 **and** its last `N passed, M failed`
line has N ≥ 1, M = 0 — so a `syscall(60, 0)` before the summary, or a run that
asserts nothing, is a CI FAIL (this broke CI on the 6.6.20 bump). A dev box with a
sound card never takes the skip path, so exercise it headless before pushing:

```sh
unshare -r -m sh -c 'mount -t tmpfs none /dev/snd && cyrius test tests/hw/device.tcyr'
```

## Key Principles

- **Cross-check against `rust-old/`** — the port's correctness bar is "matches what Rust did". Diverge only with an ADR.
- **Correctness over cleverness** — if the Cyrius behavior diverges silently from Rust, the bugs win
- Test after every change, not after the feature is "done"
- ONE change at a time — never bundle unrelated changes
- Build with `cyrius build`, not raw `cat file | cycc` — the manifest auto-resolves deps
- Source files only need project includes — stdlib auto-resolves from `cyrius.cyml`
- `var buf[N]` = N **bytes** in a function, N 8-byte slots at module scope; `var buf: u64[N]` =
  N slots in both

## Port Conventions (audio engine)

Full per-module ledger + established conventions live in
[`docs/development/port-audit.md`](docs/development/port-audit.md). The load-bearing ones:

- **A green `cyrius test` does NOT clear a dependency bump.** These are flat
  concatenated bundles in one namespace, so a *deleted* upstream symbol silently
  rebinds to a same-named cycc builtin or another bundle's copy and still
  compiles. Diff the bundle's exported symbols and grep for every removed name.
  (2.2.2 shipped a rounding-parity bug exactly this way.)
- **Alloc-free hot paths.** Cyrius runs a **free-less bump allocator** — a
  per-sample or per-block heap allocation leaks unboundedly across a render.
  Every process loop must allocate zero bytes/sample; reuse scratch owned by the
  processor struct. (See naad 2.1.0: 4 hot paths fixed to 0 bytes/sample.)
- **What a global keeps comes from `dh_keep_alloc`** (error.cyr), never `alloc()`: a caller
  can route `alloc()` to an arena of its own and take it back (`alloc_push`, cyrius
  6.7.19), and a table built inside such a scope went with it (2.11.4).
- **Bounds checks must reject NaN.** Write every `validate()` range with
  `dh_in_range(x, lo, hi)` (error.cyr), the form of Rust's `(lo..=hi).contains`. The
  negated `f64_lt(x, lo) || f64_gt(x, hi)` lets NaN through, since both compares are
  false. Integer indices need `>= 0` as well as `< len`: Rust's `usize` gave the lower
  bound for free.
- **A bad sample must not persist in state.** Filter state, delay/reverb rings and meter
  sums must not keep a NaN/Inf past the sample or block it arrived in (ADR 005). Where
  the oracle panics, define the behaviour (refuse, pass through, clamp) and record it
  in ADR 005. Never let a public entry point reach `vec_get`'s `exit(1)`.
- **f32 → f64** throughout (the hisab/ganita math is f64-only; widening is
  forced and improves precision). Loosen f32-oracle test tolerances where
  bit-exactness isn't meaningful.
- **Packed SIMD verbs only through the row helpers.** `f64v_*` steps 2 lanes and
  `f64v256_*` 4 (below cyrius 6.7.19 an odd `n` wrote past `dst`). Call them through the
  `dh_simd_row_*` helpers in `src/simd.cyr`, gate the 256-bit verbs on
  `simd_has_avx2()` (SIGILL otherwise), and keep every accelerated kernel's
  `_scalar` form as its parity oracle. Element-wise kernels must be bit-identical
  to it; test every size around a lane boundary, with canary slots past `len`.
- **enums → integer `var` codes**; **`Result`/`Option` → sentinel/error-code
  returns** (`ERR_*`, NaN, `-1`, null) — payloads via `lib/tagged.cyr`. No
  unwinding, no `panic`.
- **closures → fn-ptr** (`fnptr`/`callback`); **`Vec`/`SmallVec` → stdlib `vec`**;
  free fns get a `<module>_` prefix (one flat bundle namespace).
- **serde round-trip + Display-string tests dropped** (no serde; integer codes).
  All other `#[test]` blocks ported one-for-one into `tests/<mod>.tcyr`.
- **Never skip benchmarks** — hot-path `.bcyr` numbers are the proof a port
  didn't regress. Capture before claiming a win.
- **Parallel-porting concurrency**: every `cyrius build/test/deps` call
  re-resolves deps and races on `cyrius.lock` (concurrent runs corrupt it).
  Serialize toolchain calls behind a file lock:
  `flock <scratch>/dhvani-build.lock cyrius test …`.

## Rules (Hard Constraints)

- **Do not commit or push** — the user handles all git operations
- **Never use `gh` CLI** — use `curl` to the GitHub API if needed
- Do not modify `rust-old/` — it's the parity oracle
- Do not skip tests before claiming changes work
- Do not hand-edit `lib/` — as of 2.2.3 every bundle there is resolved by
  `cyrius deps` from a `[deps.X]` entry in `cyrius.cyml` and hash-locked in
  `cyrius.lock`. To change a dependency, bump its `tag` in the manifest and
  re-run `cyrius deps`; a manual edit is silently overwritten on the next
  `cyrius build/test` (which both re-resolve).
- Do not hardcode toolchain versions in CI YAML — `cyrius = "X.Y.Z"` in `cyrius.cyml` is the source of truth

## Documentation

- [`docs/adr/`](docs/adr/) — Architecture Decision Records (*why X over Y?*)
- [`docs/architecture/`](docs/architecture/) — Non-obvious constraints
- [`docs/guides/`](docs/guides/) — Task-oriented how-tos
- [`docs/examples/`](docs/examples/) — Runnable examples
- [`docs/development/state.md`](docs/development/state.md) — Live state
- [`docs/development/roadmap.md`](docs/development/roadmap.md) — Open work by release line, scheduled and demand-gated; shipped work is in the CHANGELOG

