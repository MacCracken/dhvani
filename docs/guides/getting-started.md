# Getting started with dhvani

## Build

```sh
cyrius deps                              # resolve dependencies
cyrius build src/main.cyr build/dhvani    # compile the smoke binary (the tests compile the modules)
cyrius test                              # run every suite under tests/
```

## Layout

- `src/<module>.cyr` — the engine, one flat file per module. `[lib].modules` in `cyrius.cyml` orders them.
- `src/main.cyr` — a smoke binary: it prints "dhvani ready" and includes no module.
- `tests/` — test suite (`.tcyr` files, auto-discovered by `cyrius test`).
- `rust-old/` — original Rust source preserved for parity checks. Do not modify; it's the reference oracle.

## Adding a feature

1. Add `src/<module>.cyr`, list it in `[lib].modules` in `cyrius.cyml` in dependency order, and
   run `cyrius distlib`. After a change to an existing module, only the `cyrius distlib`.
2. Cross-check parity against `rust-old/`.
3. Add `tests/<module>.tcyr`, or a group to the module's suite.
4. Run `cyrius test`.
5. Add a CHANGELOG entry. Maintainers bump `VERSION` ([CONTRIBUTING.md](../../CONTRIBUTING.md)).

## Usage example

The dist bundle (`dist/dhvani.cyr`, rebuilt with `cyrius distlib`) exposes a
flat `dhvani_*` surface. A few reads and writes exist only as the structs' derived
accessors: `DhSpectrum_magnitude_db`, `DhSpectrum_peak_magnitude_db`, `DhSpectrum_fft_size`,
`DhSpectrum_sample_rate`, `DhCompressorParams_set_ratio`. A minimal buffer + DSP pass:

```cyr
# 1 second of stereo silence at 48 kHz
var buf = dhvani_buffer_silence(2, 48000, 48000);

# apply -6 dB of gain, then clamp to [-1, 1]
dhvani_buffer_apply_gain(buf, 0.5);
dhvani_buffer_clamp(buf);

# read back levels
var peak = dhvani_buffer_peak(buf);
var rms  = dhvani_buffer_rms(buf);
```

Wrapping an existing interleaved f64 block (no `Result`: the answer is a buffer or 0):

```cyr
var buf = dhvani_buffer_from_interleaved(samples, 2, 48000);
if (buf == 0) { return 0 - 1; }   # 0 for channels, a rate or a length it cannot use
```

When a non-trivial design choice deserves an ADR, add it to [`docs/decisions/`](../decisions/);
[`../adr/template.md`](../adr/template.md) lists the sections.
