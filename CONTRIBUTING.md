# Contributing to Dhvani

Thank you for considering contributing to dhvani. This guide will help you get started.

## Getting started

```bash
git clone https://github.com/MacCracken/dhvani
cd dhvani
cyrius deps    # resolve/vendor deps into lib/
cyrius audit   # full local gate: format, lint, vet, doc comments, tests, benchmarks
```

## Development workflow

| Command | What it does |
|---------|-------------|
| `cyrius audit` | Everything a release has to pass: format, lint, vet, doc comments, tests, benchmarks |
| `cyrius fmt --check <files>` | Check formatting (`cyrius fmt <files>` rewrites them) |
| `cyrius lint <files>` | Lint |
| `cyrius build src/main.cyr build/dhvani` | Compile the smoke binary (the tests compile the modules) |
| `cyrius test` | Run every suite under `tests/` (what CI runs) |
| `cyrius bench tests/hotpath.bcyr` | Run hot-path benchmarks |
| `cyrius distlib --all` | (Re)build the consumer bundles, `dist/dhvani.cyr` and `dist/dhvani-core.cyr` |
| `bash scripts/bundle-gate.sh` | Both bundles are current, and the core works with abaco alone, without a warning, on x86_64, aarch64 and Windows (CI runs it) |
| `./scripts/check-notices.sh` | `LICENSE-THIRD-PARTY` is that of the shravan in `lib/` (CI runs it); `--write` takes its text after a bump |

## What to contribute

- Bug fixes with regression tests
- New DSP effects (biquad-based, reverb variants, dynamics processing)
- Platform support (audio device I/O via vani, OS-specific features)
- Documentation improvements and examples
- Benchmark improvements

## Code style

- `cyrius fmt --check` clean — required (run locally before pushing)
- `cyrius lint` — zero warnings
- Explicit types on public API boundaries
- Doc comments on all public types and functions
- Minimal dependencies — prefer Cyrius-native code over FFI
- Cross-check ported behavior against the `rust-old/` parity oracle
- Keep hot paths alloc-free (the bump allocator never frees within a render)

## Project layout

The modules, layer by layer, are in
[`docs/architecture/overview.md`](docs/architecture/overview.md). The folders:

```
src/            # one flat .cyr file per module; main.cyr is a smoke binary that includes none
tests/          # *.tcyr suites (unit + property-based) and *.bcyr benchmarks
tests/hw/       # hardware tests (they skip by name without a sound card)
dist/           # dhvani.cyr and dhvani-core.cyr, the consumer bundles (written by `cyrius distlib --all`)
lib/            # the dependencies, vendored by `cyrius deps`
docs/           # guides, architecture, ADRs (docs/decisions/), development notes
rust-old/       # the Rust original, the parity oracle (not to be changed)
```

> **SIMD** goes through the row helpers in `simd.cyr`, on Cyrius's packed verbs (SSE2 /
> AVX2 / NEON). Every packed kernel keeps its `_scalar` form as the oracle; see
> `docs/guides/simd.md`.

> **No FFI.** Cyrius consumers link the native `dist/dhvani.cyr` bundle; there is
> no C-ABI surface. Device I/O goes through vani (raw `/dev/snd` ALSA PCM via
> ioctls), not PipeWire — see ADR 004.

## Adding a new DSP effect

1. Create `src/your_effect.cyr` with the effect struct and a `dhvani_your_effect_process` function over an `AudioBuffer`
2. Add the module to `[lib].modules` and `[lib.core].modules` in `cyrius.cyml` (in dependency order; only to the first if it calls a sibling other than abaco) and rebuild the bundles with `cyrius distlib --all`
3. Add unit tests in `tests/your_effect.tcyr` (silence passthrough, known-signal verification, parameter edge cases)
4. Add a benchmark case to `tests/hotpath.bcyr`
5. Keep the process loop alloc-free — reuse scratch owned by the processor struct

## Commit messages

- Use imperative mood: "add reverb effect" not "added reverb effect"
- Keep subject under 72 characters
- Reference issues where applicable: "fix #42: handle zero-length buffers"

## Pull requests

- One logical change per PR
- Include tests for new functionality
- Update docs if the public API changes
- CI must pass (`cyrius build` + `cyrius test`); run `cyrius audit` locally first

## Versioning

Dhvani uses SemVer. Version bumps are managed by maintainers.

## License

By contributing, you agree that your contributions will be licensed under GPL-3.0-only.
