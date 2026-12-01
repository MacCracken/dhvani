# dhvani — Roadmap

> What is left after 2.3.4, in release order. What shipped is in
> [`CHANGELOG.md`](../../CHANGELOG.md); live state in [`state.md`](state.md); per-module
> parity in [`port-audit.md`](port-audit.md).
>
> The Rust → Cyrius port is complete as of 2.0.0, with every portable module ported and
> tested against `rust-old/`. 2.1–2.3 added device I/O, g2p, SIMD, two hardening sweeps
> and the multiband compressor.
>
> Rules for the work below:
> - **No oracle.** None of it exists in `rust-old/`, so each new module gets an ADR that
>   names its reference, as ADR 007 does for the multiband compressor.
> - **Reorderable.** The versions are targets. A consumer's demand can reorder the 2.5 and
>   2.6 lines, and each release's scope is fixed when it starts.
> - **One change at a time.** Every bullet is its own change, tested and benched before
>   the next.

## 2.4.x — Advanced DSP: time, pitch, noise

- **2.4.0 — Offline time stretch and pitch shift, and the AVX2 gate's OS check.**
  - **AVX2 gate.** `dh_simd_wide_len` checks OSXSAVE, XCR0 and the maximum CPUID leaf
    itself, until the stdlib fix lands.
    - The stdlib bug is filed as cyrius
      `docs/development/issues/2026-11-19-simd-has-avx2-skips-the-os-check.md`.
    - Until then, a CPU that reports AVX2 on an OS that has not enabled the ymm state
      gets SIGILL from the first 256-bit kernel.
    - This is the last open item from the 2.3.3 sweep.
  - **Time stretch and pitch shift.** A phase vocoder working buffer to buffer (ADR 008):
    - `dhvani_time_stretch(buf, ratio)` for ratios 0.25–4×;
    - `dhvani_pitch_shift(buf, semitones)` for ±24 semitones, keeping the length.

    It is checked against analytic references:
    - ratio 1 rebuilds the input;
    - a stationary sine keeps its frequency and level when stretched;
    - shifting by a factor p moves it to f·p at the same length.
- **2.4.1 — Real-time time stretch and pitch shift.**
  - A streaming processor: the caller pushes input blocks and pulls output, and the ratio
    and pitch can change while it runs. It allocates nothing per block and reports its
    latency.
  - Identity phase locking, for a cleaner sound on music.
  - The use cases are a player's speed control (jalwa) and a DAW's warp (shruti).
- **2.4.2 — Noise suppression.**
  - A streaming suppressor that tracks the noise floor online (minimum statistics) and
    applies a smoothed Wiener-style gain. It allocates nothing per block and reports its
    latency.
  - The 2.0 `noise_reduction` port is different: it needs the whole buffer to estimate
    its floor.
- **2.4.3 — Multiband extras** (demand-gated; ADR 007 lists them): a sidechain input,
  band solo and mute, a graph-node wrapper, and a linear-phase (FIR) crossover with its
  latency reported.

## 2.5.x — MIDI advanced

- **2.5.0 — Standard MIDI File read/write.**
  - Formats 0 and 1, running status and meta events.
  - The tempo map converts ticks to sample time.
  - A bounded parser, hardened against malformed and truncated files.
- **2.5.1 — Sync.** MIDI clock, Song Position Pointer and MIDI Time Code (quarter-frame
  and full-frame), driven from and checked against `AudioClock`.
- **2.5.2 — SysEx.** MIDI 1.0 SysEx framing and MIDI 2.0 UMP SysEx7 / SysEx8 across
  packets, with size limits.
- **2.5.3 — MPE.** Zone configuration, plus per-note pitch bend, pressure and timbre fed
  into voice management.

## 2.6.x — Formats and sample rates

- **2.6.0 — G.711 a-law / µ-law and i8 conversions**, bit-exact against the ITU-T
  reference tables, with round-trip tests.
- **2.6.1 — High sample rates.** Validated 44.1 kHz ↔ 768 kHz paths, and multi-stage
  resampling for large ratios.
- **2.6.2 — Oversampled DSP.** A 2× / 4× oversampling wrapper for the nonlinear stages
  (limiter, saturation).
- Later, demand-gated: DSD (DoP) and ambisonic channel layouts.

## 2.x.x — waiting on something outside dhvani

| Item | Waits on | Then |
|------|----------|------|
| `voice_synth/bhava_bridge` (881 LOC, 38 oracle tests): the `bhava-voice` feature | bhava porting to Cyrius (it is still Rust) | port it one-for-one. It is the last `rust-old` module that can port. |
| AVX2 gate in the stdlib | cyrius fixing the issue filed 2026-11-19 | bump the toolchain and drop dhvani's local check (2.4.0). |
| Packed `peak_abs` / `clamp` / `noise_gate` | cyrius packed min / max / compare verbs | vectorize them, keeping each `_scalar` form as the oracle (`docs/guides/simd.md`). |
| f32 lane path (`f32v8_*`, 8 lanes) | a consumer that wants f32 throughput over f64 precision | add it beside the f64 kernels. |
| JACK backend | a Cyrius JACK client (its socket protocol) or FFI | a device backend beside vani. |
| CoreAudio / WASAPI / WASM | Cyrius FFI and those targets | backends beside vani. |
| Consumers on the bundle | each consumer's own port | see below. |

Consumers on the bundle:
- **jalwa** pins dhvani 2.2.4. Moving it to 2.3.4 or later means bumping its pins to cyrius
  6.7.18 and abaco 2.8.0; that is jalwa-side work.
- **shruti**, **aethersafta** and **kiran** are still Rust.

dhvani keeps the consumer surface stable: `state.md` lists jalwa's calls, so grep a
consumer before changing one.

## Not planned

- **`ffi` (C ABI).** Consumers are Cyrius-native, and the free-less allocator breaks the
  `*_free` model. Re-architect it as an in-language handle table only if a C boundary is
  ever needed.
- **`capture/pw` (PipeWire capture).** It is superseded by vani's device I/O (ADR 004).
- **Out of scope, as in the Rust project:**
  - audio file I/O (shravan / tarang);
  - plugin hosting, composition / sequencing / timeline and the DAW UI (shruti);
  - streaming protocols (aethersafta);
  - neural TTS and text-to-phoneme ML models (hoosh).
