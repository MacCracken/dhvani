# Testing Guide

## Running tests

```sh
# All tests — every .tcyr under tests/, tests/hw/ included
cyrius test

# A specific suite
cyrius test tests/dsp.tcyr
cyrius test tests/biquad.tcyr
cyrius test tests/midi.tcyr
```

Every `#[test]` block of a ported module was ported one-for-one into
`tests/<mod>.tcyr` (the serde round-trip and Display-string tests were dropped —
there is no serde, and values are integer codes). Three modules are not ported, nor are
their tests: `ffi`, `capture/pw` and `voice_synth/bhava_bridge`. Cross-check behavior against
`rust-old/` — the port's correctness bar is "matches what Rust did".

> **Concurrency**: every `cyrius test`/`build`/`deps` call re-resolves deps and
> races on `cyrius.lock`. Serialize toolchain calls behind a file lock:
> `flock <scratch>/dhvani-build.lock cyrius test …`.

## Test categories

| Category | Location | What it tests |
|----------|----------|---------------|
| Unit tests | `tests/<mod>.tcyr` | Individual functions, edge cases, error paths |
| Integration | `tests/integration.tcyr`, `tests/integration_advanced.tcyr` | Multi-module workflows (DSP chains, format pipelines) |
| Bundle tests | `tests/bundle.tcyr`, `tests/bundle_synth.tcyr`, `tests/bundle_g2p.tcyr` | The `dist/dhvani.cyr` consumer surface |
| Core bundle | `tests/bundle_core.tcyr` (2.12.5) | `dist/dhvani-core.cyr` passes the checks of `bundle.tcyr`: both include `tests/bundle_surface.cyr` |
| Property tests | `tests/proptest.tcyr` | Each invariant, on fixed representative inputs. The `smf` and `sysex` suites add seeded random input |
| Refused memory | `tests/refused_memory.tcyr` (2.12.4) | Every call that says what it answers for a refused allocation: refused each one it makes, alone and with all after it |
| Reference/parity | `tests/dsp_reference.tcyr` | Parity against `rust-old/` oracle values |
| Fuzz | `tests/dhvani.fcyr` | Parsers on malformed bytes, processors on bad samples and settings, buffer functions on headers that lie (2.11.7), mixes against a sum worked out one sample at a time (2.12.0), random mixing desks of graph nodes against a model of them (2.12.1), random noise gates against a model (2.12.2), compensated graphs that change while they play (2.12.3); since 2.12.4 with nodes made anew or moved, blocks marked with other formats, and memory refused at any point |
| Benchmarks | `tests/*.bcyr` | Performance regression detection |
| Hardware | `tests/hw/*.tcyr` | Enumeration of the machine's real PCM endpoints |

## The bundles

```sh
bash scripts/bundle-gate.sh              # all of it
bash scripts/bundle-gate.sh lists win    # some parts: current lists x86_64 aarch64 win
```

It checks that `dist/` is current, that `[lib.core]` is `[lib]` less the nine modules it leaves out, and that
`tests/bundle_core.tcyr` compiles and passes in a project of its own on each target: with abaco alone, where any warning
fails, and beside a game's sound libraries, where the core may add none to theirs. In this repo `cyrius test` puts every
`[deps]` bundle in front of a suite, so it can't show that. The run needs qemu-aarch64 and wine for the other two targets;
without one it says so by name, and compiles for that target all the same.

## Fuzzing

```sh
cyrius fuzz                              # tests/dhvani.fcyr, 40 rounds
cyrius fuzz --poison                     # freed memory poisoned as well
```

The harness includes the bundle, so run `cyrius distlib` first. It is seeded, and repeats
exactly: a failure prints the part, the round and the seed that round began with. To go
further, raise `rounds` or change `fz_seed` in a copy. CI does not run it; a release does.

## Hardware tests

`tests/hw/device.tcyr` enumerates the machine's PCM endpoints. `cyrius test` runs it with
the rest, in CI too. Without a sound card the groups that need one print a SKIP line and the
others still assert, so run it on a machine that has one:

```sh
cyrius test tests/hw/device.tcyr
```

No suite opens a real device: play or record through one before trusting device code. The
pure format bridges (PCM pack/unpack) are unit-tested without hardware in the other suites.

## Benchmarks

```sh
cyrius bench                             # run tests/*.bcyr
cyrius bench tests/hotpath.bcyr          # per-sample hot-path inner loops
```

`tests/hotpath.bcyr` and `tests/bench_compare.bcyr` are the hot-path proof a
port didn't regress; `tests/bench_compare.bcyr` is the matched-size Rust-vs-
Cyrius comparison (see `docs/benchmarks-rust-v-cyrius.md`). Capture numbers
before claiming a win.

## CI

CI runs `cyrius deps`, `scripts/check-notices.sh`, a build of `src/main.cyr`, `cyrius test` and `scripts/bundle-gate.sh` on push/PR. The gate
runs its aarch64 programs under qemu there, and only compiles those for Windows. CI runs no benchmarks. The toolchain version is pinned by
`cyrius = "X.Y.Z"` in `cyrius.cyml` — not hardcoded in CI YAML.
