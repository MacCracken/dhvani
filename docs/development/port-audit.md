# dhvani — Rust → Cyrius Port Audit

Per-module parity ledger for the **2.0.0** port. The Rust oracle is frozen at
`rust-old/` (23,695 lines, 64 modules, ~660 `#[test]` blocks); every Cyrius
module must match it function-for-function. Update the relevant row whenever a
module's status changes. This file is the **per-module reference**; the port's waves are
recorded in the progress log below, and open work is in [`roadmap.md`](roadmap.md).

**Status:** ✅ ported & tested · 🟡 partial · ⬜ pending · ⛔ blocked
**LOC** = Rust lines (incl. tests) at `rust-old/src/`. **T** = `#[test]` count.

---

## Conventions established (apply to every module)

Same discipline naad/svara used (they are the parity model — both are audio
libraries dhvani consumes):

- **f32 → f64** everywhere. The audio-stack math (`hisab`/`ganita`, and abaco)
  is f64-only; widening is forced and improves precision. Loosen f32-oracle
  test tolerances where bit-exactness isn't meaningful.
- **Float literals**: integer variables via `f64_from(n)`; constants as decimal literals, which
  parse to the nearest f64. The older modules hold many as module-top `var`s with the IEEE-754
  hex bit pattern (decimal in a comment), from when a long literal did not parse exactly.
- **`enum` → integer `var` codes.** dhvani has many: `SampleFormat`, `Layout`,
  `CrossfadeType`, `FadeCurve`, `ResampleQuality`, `FilterType`, `SvfMode`,
  `BandType`, `Waveform`, MIDI message kinds, graph node kinds, … all become
  integer const codes + `if/else` dispatch (no `match`-on-variant).
  - **Data-carrying variants** (`FilterType::Peaking{gain_db}`, LowShelf,
    HighShelf) can't ride an i64 code → thread `gain_db` as a **separate field/
    param** through `BiquadCoeffs::design` and every call site.
- **`enum` errors → integer codes.** `NadaError` collapses to `ERR_*` codes in
  `src/error.cyr`; validators return `ERR_NONE` (0) or a negative code. Rich
  struct-variant context (`String expected/actual`) can't ride an i64 — drop it
  or route through a last-error buffer.
- **`Result<T>` / `Option<T>` → sentinel returns** (error code, NaN, `-1`, null
  handle) unless a real payload is needed (then `lib/tagged.cyr`). No unwinding,
  no `panic`. `clock::position_beats`/`samples_per_beat` `Option<f64>` → NaN
  sentinel (matches abaco's NEG_INF convention).
- **closures → fn-ptr** (`fnptr`/`callback`) or inline loops. Every
  `.iter().map()/.fold()/.collect()` closure becomes an explicit index loop.
- **tuple returns → out-params.** Cyrius has multi-value returns (vani's calls use them:
  `src/playback.cyr`), but dhvani's own API keeps out-pointers. `abaco::dsp` ports the
  DSP helpers to that form: `equal_power_crossfade(t, &out_a, &out_b)`,
  `constant_power_pan(pan, &out_l, &out_r)` — return 0, store f64 via `store64`.
  Same for `weighted_sum`/`simd` `(f32,f32)` returns.
- **`Vec<T>` / `SmallVec<T>` → stdlib `vec`**; f64 elements store directly in
  the 8-byte slots. **`Vec<Vec<T>>` → a flat `vec` arena** indexed `out*N+in`
  (routing matrix, planar buffers) — Vec-arena-over-nested.
- **structs** via `#derive(accessors)` + `alloc(sizeof(T))`; methods →
  free functions `TypeName_verb(self, …)`. **Free fns get a `<module>_` prefix**
  — the bundle is one flat namespace; front-load collision avoidance.
- **u32 xorshift RNG** (oscillator, dither, noise) → i64 slot with explicit
  `& 0xFFFF_FFFF` mask after each shift/xor, or the sequence diverges from the
  oracle. `u32::MAX` normalization → `4294967295.0` divisor.
- **Module files do NOT `include` each other** — the build/test entry includes
  them in dependency order; stdlib auto-prepends; deps via `include "lib/…"`.
- **serde round-trip + Display-string tests dropped** (no serde; integer codes).
  All other `#[test]` blocks ported one-for-one into `tests/<mod>.tcyr`.
- **Alloc-free hot paths** (see the dedicated section below).
- **Cross-check every module against `rust-old/`** — the correctness bar is
  "matches what Rust did".

### Alloc-free hot paths (free-less bump allocator)

Cyrius's allocator never frees; a per-sample/per-block heap allocation leaks
monotonically across a render. The audit found these **hot allocations** that
must become struct-owned scratch or caller-supplied out-buffers **before** the
render loop is ported:

| Module | Hot allocation | Fix |
|--------|----------------|-----|
| `buffer/mod` | `mix()`, `resample_linear()`, `silence()` alloc fresh output `Vec` | caller-out-buffer / `BufferPool` acquire-release (already present). **2.12.0:** `mix_into()`, `add_into()`, `copy_into()` (ADR 023) |
| `buffer/convert` | every converter + `interleaved↔planar` allocs `samples.len()` | in-place / caller-out-slice |
| `buffer/resample` | `resample_sinc()` output `Vec` | caller-out-buffer |
| `buffer/ops`, `buffer/dither` | `crossfade`, `tpdf/noise_shaped` `collect()` | out-slice |
| `dsp/eq` | `process()` `buf.samples.clone()` for dry/wet (mix<1) | struct-owned dry scratch. 2.11.6: `set_params` with the same band count rewrites in place, 0 bytes. |
| `dsp/graphic_eq` | `rebuild()` allocs a whole new `ParametricEq` per set_band | in-place `set_params`. 2.11.6: `set_band(NaN)` answers its error and rebuilds nothing. |
| `dsp/routing` | `apply()` allocs output `Vec` + new `AudioBuffer` per call | caller-out-buffer. 2.11.6: a gain that is not finite is refused. |
| `analysis/*`, `graph`, `meter` | per-frame scratch (STFT frames, graph node bufs) | preallocate in constructor |

`BufferPool` (`buffer/mod.rs`) is the model mitigation — acquire/release from a
pre-sized arena; port it early and make it the universal convention.

---

### Hot paths: parity with `rust-old` is the WRONG bar for allocation

`rust-old` allocates per-block scratch and lets scope drop it. Cyrius's allocator
**never frees**, so a line-for-line port of that shape is an unbounded leak. Two
shipped this way and were fixed in 2.2.3: convolution's partition accumulators
(measured **130,240 bytes per `process` call**) and the graph processor's per-node
input-gather vec — the latter especially avoidable, since Rust *did* hold it as an
`input_scratch` field and the port simply dropped it.

**Rule:** any `vec_new` / `dh_vec_zeros` / `alloc` reachable from a per-sample or
per-block loop becomes a struct-owned field, zeroed or truncated in place. Assert
it: `alloc_used()` before/after a steady-state call, `assert_eq(delta, 0, ...)`.
Warm up first — the first calls legitimately allocate.

### `f64_max`/`f64_min` were ASYMMETRIC on NaN — Rust's `max`/`min` are not

*Since cyrius 6.7.21 both ignore a NaN on either side, as Rust's do. What follows is how
they were when these folds were ported.*

`f64_max(x, NaN)` returned **NaN**; `f64_max(NaN, x)` returned **x**. Rust's
`f32::max`/`f64::max` **ignore** NaN and return the non-NaN operand. So the
idiomatic Rust fold `acc = acc.max(v)` (or `.fold(0.0f32, f32::max)`) does NOT
port to `acc = f64_max(acc, v)`: one NaN first poisons the accumulator and then
**resets** it to the value after the NaN, silently under-reporting the result.

Measured on `[0.8, NaN, 0.2]`: peak came out **0.2** instead of 0.8, and
`dhvani_dsp_normalize` divides by that peak — so it over-amplified 4×. Six folds
carried this (simd/limiter/compressor/deesser/analysis/chroma). The threat model
treats samples as untrusted and expects NaN, so it was reachable from the public
API.

**Rule:** every ported `.max()`/`.min()` accumulator goes through
`dh_max_ignore_nan` (`src/simd.cyr`) or makes its test inline (`f64_gt` is 0 for a NaN), as
the peak kernel, the compressor and the limiter do. So the NaN rule is dhvani's own and
tested here whatever the toolchain. Same shape as the
`f64_round` trap below: the Cyrius primitive is *nearly* the Rust one, and the
difference only shows on an input the tests do not carry.

### Rounding: always `f64_round_half_away`, never bare `f64_round`

Rust's `f32::round()`/`f64::round()` round **half away from zero**. Cyrius has a
cycc **builtin** `f64_round` that rounds **ties-to-even**, and abaco exports
`f64_round_half_away` for the Rust semantics. abaco used to also export
`f64_round`; 2.4.x **deleted** it.

⚠ **This is a silent-divergence trap.** A bare `f64_round(x)` call still compiles
after the deletion — it just rebinds to the builtin — so the tests stay green
while the numbers quietly stop matching the oracle. dhvani 2.2.2 shipped this bug
in `reverb`, `dither` and `chroma` before it was caught by symbol-diffing the
abaco bundle. Measured: `0.5 → 0` (want 1), `2.5 → 2` (want 3), `4.5 → 4` (want 5).

**Rule:** every ported `.round()` becomes `f64_round_half_away`. The oracle has
exactly three `.round()` call sites, and dhvani has exactly three — keep them 1:1.
More generally: on any bundle bump, diff the exported symbols and grep for every
removed name, because a flat namespace turns a deletion into a rebind, not an error.

### Accepted divergences from `rust-old/` (dependency-imposed)

These come from hardened upstream siblings, not from the port. Each is a
deliberate deviation from "matches what Rust did":

- **SSML nesting depth is capped** at `SHABDA_SSML_MAX_DEPTH = 256` (shabda
  3.0.2+). shabda's own Rust original (its `ssml.rs`) had no cap and would SIGSEGV on
  deeper nesting; the Cyrius path returns a parse error instead.
- **Pre-built phoneme inventories are shared singletons** (varna 2.4.1). Rust
  rebuilt them per call. They are now **read-only** — use `phoneme_clone` for a
  mutable copy. This was required, not cosmetic: rebuilding the 47-entry English
  inventory on every `dhvani_g2p_*` call leaked unboundedly under the free-less
  bump allocator.
- **Constructors range-check their arguments** and return
  `*_ERR_INVALID_PARAMETER` (naad 2.2.2, garjan 2.4.0, ghurni 2.5.0, prani 2.0.6)
  where Rust fell through to the last enum variant.
- **`ganita_f64_pow` fixed `0^0` / `0^-n` / negative-base-integral-exponent**
  (ganita 1.1.4). The guard in `src/automation.cyr` still matches the oracle and stays.

---

## Toolchain & commands

- cycc pin: `[package].cyrius` in `cyrius.cyml`, the only place that holds it.
- Build: `cyrius build src/main.cyr build/dhvani`
- Test ONE suite: `cyrius test tests/<mod>.tcyr`.
- ⚠ **Discovery is RECURSIVE as of 6.5.x** — bare `cyrius test` walks `tests/`
  subdirectories, so `tests/hw/` reaches CI. HW suites self-gate at runtime
  (a named SKIP per group; the summary still runs, with at least one assertion passed).
- **Concurrency**: `cyrius build/test/deps` re-resolve deps and race on
  `cyrius.lock`. Parallel-porting agents MUST serialize every `cyrius …` call
  behind a shared file lock: `flock <scratch>/dhvani-build.lock cyrius …`.

## Math dependency — decided: abaco (ADR 006)

> **Decided at Wave B and recorded in
> [`docs/decisions/006-math-base-abaco.md`](../decisions/006-math-base-abaco.md).**
> abaco is dhvani's math base. hisab stays, because the siblings depend on it. dhvani's
> own use is `hvec3_new`. The text below is the original question, kept for the record.

Rust dhvani used `abaco::dsp` (`amplitude_to_db`, `db_to_amplitude`, `poly_blep`,
`constant_power_pan`, `equal_power_crossfade`, `angular_frequency`,
`db_gain_factor`, `time_constant`, `sanitize_sample`). Every audio sibling
dhvani consumes (naad/svara/goonj/…) pulls **`hisab`** instead, so dhvani pulls
hisab transitively regardless. **Decide when the Foundation wave lands** whether
dhvani's own math stays on abaco or standardizes on hisab; record an ADR and
prune the loser from `cyrius.cyml`. Transcendentals (`f64_sin/cos/tan/sqrt/pow`)
come from `ganita` (already in the stdlib list), **not** `dist/abaco.cyr` —
confirm the link.

**Sibling-API gaps found** (must be handled, not blockers):
- `midi/voice.rs` re-exports `abaco::dsp::{A4_FREQUENCY, A4_MIDI_NOTE,
  SEMITONES_PER_OCTAVE}` — these are **internal** `var DSP_*` in abaco, not
  public. Define them locally in the midi port.
- `analysis/loudness.rs` K-weighting needs biquad coeff design not in abaco →
  satisfied by dhvani's **own** ported `dsp::biquad`; gates loudness on the DSP
  wave, not on abaco.

---

## Ledger

### L0 — foundation leaves (no non-error internal deps)

| Module | LOC | Wave | T | Notes |
|--------|----:|:----:|--:|-------|
| `error` | 108 | A | 2 | `NadaError` → `ERR_*` codes, finite checks, EPSILON/INF consts. Universal base — every entry includes it first. Folds `lib.rs` crate-root helpers. |
| `clock` | 209 | A | 9 | `AudioClock`; `Option<f64>` → NaN sentinels; u64→i64; drop serde. 2.11.6: `with_tempo` checks as `set_tempo` does; the position is never negative. |
| `simd` | 739 | A | 18 | Through 2.3.1: **only the scalar fallbacks** (`*_scalar`), as the public kernels. **2.3.2:** both forms, as in the oracle, with the accelerated kernel on Cyrius packed verbs and `*_scalar` kept as its parity oracle. `(f32,f32)` returns → out-params. All 18 oracle tests ported (the 5 SIMD-vs-scalar ones restored in 2.3.2). 2.11.6: `biquad_stereo` clears a state gone non-finite, and its scalar form checks its lengths. **2.12.0, not a port:** `add_scaled` and its scalar form (ADR 023). 2.12.4: `dh_simd_row_copy` (2.12.1) and `dh_simd_row_peak`, which the graph and the buffers use on rows. |
| `dsp/oscillator` | 245 | B | 8 | Cleanest hot path — no alloc, register-only. `Waveform`→codes; `poly_blep` (abaco); u32 xorshift mask. Doesn't even use `buffer`. 2.11.6: the triangle is stable at a negative frequency and past the sample rate (ADR 005 divergence). 2.11.7: so are the edges of the saw and the square. |
| `dsp/gain_smoother` | 207 | B | 7 | Scalar EMA. Drop serde (has a serde_roundtrip test → remove). 2.11.6: a step with a non-finite result keeps `current`. |
| `dsp/envelope` | 324 | B | 7 | ADSR; `Result` only in `set_params`. 2.11.6: `new` answers 0 for what `validate` rejects. |
| `dsp/lfo` | 268 | B | 8 | LFO shapes → codes. 2.11.6: `new` answers 0 for a NaN depth. |
| `dsp/automation` | 349 | B | 10 | Automation curves; closures → loops. 2.11.7: a lane copies its breakpoints, and `value_at` jumps at a Step's own frame, as `render_fast` does (ADR 005 divergence). 2.12.4: `new` and `add` answer for a refused allocation. |
| `analysis/waveform` | 155 | D | 5 | Peak/RMS envelope; out-slice. |
| `analysis/zcr` | 121 | D | 4 | Zero-crossing rate. |
| `midi/mod` | 642 | E | 16 | Message/status enums → codes; parser; 5 alloc scratch to preallocate (2.3.3: the clip queries' `_into` forms). 2.9.0 extends the clip past rust-old: pitch bend, pressure and program change kept as `messages` (ADR 012). 2.9.5: `clip_merge` is one linear merge (was O(n·m)); merged CCs and messages leave the duration alone. 2.11.7: "until stopped" notes are active wherever they start; `quantize` and `transpose` take any count (ADR 005). |
| `midi/voice` | 413 | E | 11 | Voice alloc/steal; **3 abaco const gaps → define locally**. 2.11.7: a count under 1 is a pool of none. |
| `capture/mod` | 162 | E | 4 | Config + capture trait; portable (no FFI). |
| `capture/record` | 319 | E | 12 | In-memory recorder, a list of fixed-size chunks; portable (no PipeWire). |

### L1 — depend on L0

| Module | LOC | Wave | T | Deps | Notes |
|--------|----:|:----:|--:|------|-------|
| `buffer/mod` | 561 | A | 13 | error, simd | `SampleFormat`/`Layout`→codes; `BufferPool` (port early). 5 alloc hot paths. 2.11.5: a refused allocation is 0, never a header over an empty vec (`dh_buffer_make`, `dh_vec_empty`); `mix` clamps a frames field past the storage; `pool_new` answers 0 for a shape or allocation `silence` refuses. 2.11.7: at most `DH_MAX_CHANNELS` channels and `DH_MAX_SAMPLE_RATE`; `resample_linear` refuses what its siblings do (ADR 005 divergences). **2.12.0, not a port:** `clear`, `copy_into`, `add_into`, `mix_into` and the three gain ramps write into a buffer the caller owns, at 0 bytes (ADR 023; reference: `clone`, `apply_gain` and `mix`, bit for bit). 2.12.0 (ADR 023): mixing, copying and gain ramps into a caller's buffer. 2.12.4: `mix`, the peak and the RMS go by the frames a header claims, `mix` refuses channels and rates outside the limits, and `pool_new` / `pool_release` answer for every refused allocation (ADR 005 divergences). |
| `buffer/convert` | 499 | A | 20 | error, buffer, simd | i16/i24/i32/u8↔f32 sign-extend + saturating casts in i64; every converter allocs → out-slice. 2.6.0 adds i8↔f32 (ADR 016; not in the oracle). 2.11.5: each converter makes one allocation of its exact size, and answers 0 past the vec cap or for a refused one (they aborted on long recordings). 2.12.4: `mono_to_stereo` goes by the frames claimed; the channel maps refuse a rate before they allocate; `interleaved_to_planar` answers 0 for any refused allocation. |
| `g711` (new) | — | 2.6.0 | — | simd, error | **Not a port**: ADR 016 (reference: ITU-T G.711, 16-bit scale and decision-value convention as G.191). A-law / µ-law encode / decode, i16 and f32 buffer forms; checked against a model of Tables 1a / 2a over all 256 octets and 65,536 inputs, plus the Recommendation's milliwatt and §3.2 anchors; 93 assertions. **2.11.2** (ADR 016 amended; references add Tables 3 / 4 and Appendix I, with the STL's `g711iplc/lowcfe.c`): µ-law ↔ A-law transcoding by Tables 3 / 4, checked over every octet against the transcribed tables, the nearest-level rule at the load capacities' 1.985 ratio and Note 2; §3.2 zero suppression; Appendix I packet-loss concealment, bit for bit against a double-precision transcription of `lowcfe.c` on five signals, plus the Appendix's delay, pitch-range and fade statements; 213 assertions, plus 2 in bundle; 82 mutants, 73 caught, 9 equivalent. **2.11.3 sweep** (ADR 016 amended): no defect (concealment = `lowcfe.c` on 7,300 random scenarios); text corrected (the clamp claim, comparisons, knots). |
| `dop` (new) | — | 2.11.0 | — | none (playback glue: vani) | **Not a port**: ADR 021 (reference: the DoP open standard v1.1; MPD's `DsdToDop` and squeezelite as cross-checks). DSD over PCM: a packer that keeps the marker phase and partial frames across calls (STD 0x05 / 0xFA and the channel-pair PAIR 0x06 / 0xF9, into (24, 3), S24_LE or S32_LE words), 0x69 idle frames, a 32-frame detector and an unpacker that stops at the first missing marker; `dhvani_playback_write_dop` / `_idle_dop` check the packer against the device first. Frame vectors hand-written from the standard; 134 assertions, plus 24 in playback and 2 in bundle; 86 mutants, 83 caught, 3 equivalent. **2.11.3 sweep** (ADR 021 amended): the device writers refuse a null source and divide before sizing their scratch (a refused call allocated up to 2 GiB); detect checks the channel count before its first read; 141 assertions, playback +9; 7 mutants, all caught. |
| `ambisonics` (new) | — | 2.11.1 | — | error, buffer, simd | **Not a port**: ADR 022 (references: the AmbiX paper for ACN / SN3D; Zotter and Frank, *Ambisonics* (2019) for the sampling decoder and max-rE; Ivanic and Ruedenberg (1996, corrected 1998) for rotation; goonj and Resonance Audio as cross-checks). Orders 0–7: trig-free harmonics, a ramped encoder, a ramped Ivanic–Ruedenberg rotator (matrix, yaw / pitch / roll, head compensation), sampling decoders (basic / max-rE / in-phase), SN3D ↔ N3D and first-order FuMa. Checked by the addition theorem, exact quadrature orthogonality, rotate(Y(d)) = Y(R d) at every order and t-design energy / r_E; 192 assertions, plus 3 in acoustics (goonj) and 2 in bundle; 120 mutants, 116 caught, 2 equivalent, 2 found dead code. **2.11.3 sweep** (ADR 022 amended): any finite nonzero direction vector, 5e-324 to 1.8e308, now normalizes exactly (it underflowed to wrong gains under ~1e-154 and refused valid vectors at the extremes); the decoder is safe in place; 208 assertions; 15 mutants, 13 caught, 2 equivalent. |
| `buffer/resample` | 287 | A | 8 | error, buffer, simd, (analysis) | linear + windowed-sinc; scalar path only. Spectrum-DFT test gated on analysis. 2.11.5: both sinc paths check every allocation (the default one stored its output past an empty vec). 2.11.7: the scratch is as long as the taps in reach. 2.12.4: at most `DH_MAX_CHANNELS` channels, and the linear path checks before it copies. |
| `oversample` (new) | — | 2.6.2 | — | resample_hq, buffer, simd | **Not a port**: ADR 018. Streaming 2× / 4× halfband oversampler (up / down / process with an fp(state, buf) stage), whole-frame latency, plus a tanh `DhSaturator`; aliasing measured on a clipped 9 kHz tone (−17 dB → −155 dB at 2×); 92 assertions. 2.8.1: a minimum-phase chain from elliptic IIR halfbands (`new_min_phase`), 4 frames of delay at 2× GOOD against 79, the same spec; +36 assertions. 2.8.3: a buffer rate above 768 kHz refused (factor × rate wrapped); the min-phase chain reads a non-finite sample, or one ≥ 2^512, as 0 at every IIR entry (one NaN spread over its block before); +16 assertions. |
| `resample_hq` (new) | — | 2.6.1 | — | resample, buffer, simd | **Not a port**: ADR 017. Multi-stage resampling: halfband ÷2 / ×2 stages plus one exact-phase polyphase stage, Kaiser-designed to a spec per quality (60 / 100 / 130 dB) and measured on tones across 8 – 768 kHz; 84 assertions. `tests/high_rate.tcyr` (17) pins loudness, biquad and SVF at up to 768 kHz. 2.12.4: at most `DH_MAX_CHANNELS` channels; a refused allocation is always 0. |
| `resample_mp` (new) | — | 2.8.1 | — | resample_hq, resample, buffer, simd | **Not a port**: ADR 017 (amended in 2.8.1). The low-latency plan: elliptic IIR halfbands (`dh_rsm_iir_halfband`) around a short linear-phase fractional stage between oversampled rates; `dhvani_resample_multistage_min_phase`, the streaming form's oracle. The passband spec of ADR 018 (60 / 100 / 130 dB); lookahead 5 frames at 48 → 44.1 kHz GOOD against 85; 45 assertions. 2.8.3: the halfband design without cancellation near half the rate (NaN before, between a high rate and one under ~300 Hz); a non-finite plan refused; every IIR entry reads a non-finite sample, or one ≥ 2^512, as 0, so no section can overflow. 2.12.4: a refused allocation is always 0 (one refused row gave wrong samples). |
| `resample_rt` (new) | — | 2.8.0 | — | resample_hq, resample, buffer, simd | **Not a port**: ADR 017 (amended in 2.8.0). `DhResampler`: the multi-stage plan streamed, one FIFO per stage, push / pull / process / prime / finish, 0 bytes per call. Its whole output is `dhvani_resample_multistage`'s bit for bit at any block sizes; primed, a pure delay of it on a fixed ceil(N · target / source) schedule; 65 assertions. 2.8.3: `process()` all or nothing, a refused `new()` keeps only its plan, stage FIFOs without the lookahead (784 MB → 95 KB at 768 kHz → 1 Hz), a per-instance frame limit in place of i64 overflow. 2.12.4: `new()` and `new_min_phase()` answer 0 for any refused allocation. |
| `buffer/dither` | 114 | A | 5 | — | TPDF + noise-shaped; u32 xorshift mask; out-slice. 2.11.6: a sample with no finite error feeds back 0 (one NaN spoiled the rest of the buffer; ADR 005 divergence). 2.11.7: `target_bits` outside 1 .. 64 is refused (the oracle panics). |
| `dsp/mod` | 335 | B | 19 | buffer, simd, clock | facade re-exports → flat namespace; `soft_knee_gain`; scalar path only. 2.11.6: `normalize` leaves the buffer alone where no finite gain reaches the target. |
| `dsp/biquad` | 512 | B | 15 | buffer, simd | RBJ design; `FilterType` payload (`gain_db`) threaded separately. States alloc at ctor only. 2.8.3: leaving the bypass clears the filter state (ADR 005 divergence). 2.11.6: a channel a block does not carry is reset; `process_sample` clears a state gone non-finite; a design with no damping (Q of +Inf) is a pass-through (ADR 005 divergences). 2.12.4: 0 for a refused allocation. |
| `dsp/svf` | 515 | B | 16 | buffer | TPT SVF; `SvfMode`→codes; cleanest after pan. 2.8.3: leaving the bypass clears the integrator state (ADR 005 divergence). 2.11.6: as the biquad; and a pass-through keeps no state, a² is part of the design test, and a gain the mode does not use is not (ADR 005 divergences). |
| `dsp/pan` | 119 | B | 6 | buffer | `constant_power_pan` → out-params. No alloc. 2.11.6: a NaN position is refused. |
| `dsp/routing` | 232 | B | 8 | buffer, error | `Vec<Vec>`→flat arena; `apply()` → caller-out-buffer. 2.11.5: `apply()` answers 0 past the vec cap or for a refused allocation. 2.12.4: a rate past the maximum is refused before the output is allocated. |
| `dsp/compressor` | 381 | C | 6 | buffer, dsp/mod, error | `time_constant`/dB (abaco); alloc-free loop. 2.8.3: leaving the bypass resets the envelope (ADR 005 divergence). 2.11.6: a ratio of 1 puts the detector at rest (ADR 005 divergence). 2.12.4: 0 for null params or a refused allocation. |
| `dsp/limiter` | 349 | C | 8 | buffer, dsp/mod, error | peak detect + clamp; alloc-free. 2.8.3: leaving the bypass resets the envelope (ADR 005 divergence). |
| `gate` (new) | — | 2.12.2 | — | buffer, error, abaco | **Not a port**: ADR 025. A noise gate with attack, hold, release, hysteresis and range, one gain for all channels; at zero times and hysteresis, `noise_gate`'s bits on a mono buffer. `dsp/mod`'s `noise_gate` stays as rust-old has it. 2.12.4: the parity needs a range of +Inf and finite samples; a time past 1e7 frames can end a frame off. |
| `dsp/delay` | 384 | C | 6 | buffer | delay line / ring buffer. 2.8.3: leaving the bypass silences the rings, the modulated delay's LFO restarting at phase 0 (ADR 005 divergence). 2.11.5: a delay under one sample uses the input, not the oldest slot of the ring (ADR 005 divergence). 2.11.6: a channel a block does not carry has its ring silenced (ADR 005 divergence); the modulated delay's `set_params` refuses what `validate` does, but for the feedback and mix it clamps. **2.12.0, not a port:** `set_feedback` and `set_mix`, clamped as `new()` clamps (ADR 005). |
| `dsp/reverb` | 492 | C | 6 | buffer, error | Schroeder/FDN combs. 2.8.3: leaving the bypass clears every comb and allpass (ADR 005 divergence). 2.11.6: a mono block silences the right path (ADR 005 divergence). 2.12.4: a block stays dry when its scratch row is refused (it was written past an empty vec). |
| `analysis/mod` | 434 | D | 14 | buffer, error, dsp | spectrum/DFT facade. 2.11.5: `spectrum_dft` takes the mean of the channels (ADR 005 divergence). 2.11.6: `suggest_gain` always answers a gain; a bin whose squares overflow takes `hypot`, in all three spectra. 2.11.7: `spectrum_dft` refuses a window under 1. 2.12.4: a mono spectrum and the loudness go by the frames claimed; a refused allocation is 0. |
| `analysis/fft` | 198 | D | 5 | analysis, buffer, error | `fft_in_place` (needed by convolution/noise_reduction). 2.10.3 (not a port): the real-input transforms `dh_fft_real_fwd` / `_inv` and `dh_fft_real_prepare`, for the phase vocoder's frames (half the butterflies). 2.11.5: `fft_spectrum`, and so chroma and key, take the mean of the channels (ADR 005 divergence). 2.12.4: as `spectrum_dft`. |
| `analysis/loudness` | 313 | D | 4 | buffer, **dsp/biquad**, error | R128 K-weighting — gated on DSP wave (biquad). 2.11.5: EBU R128 as the standard has it, checked on Tech 3341's cases 1, 2, 3, 5 and 6 (one offset, channels summed by weight, the shelf at 1500 Hz); a bad sample is read as 0 (ADR 005 divergence). 2.11.7: the range is EBU Tech 3342's, checked on its cases 1 to 4 (ADR 005 divergence). 2.12.4: a refused allocation is always 0, and −1.0 from `compute_lra`. |
| `analysis/dynamics` | 363 | D | 10 | buffer, dsp(amplitude_to_db) | crest/loudness-range. 2.11.6: a bad sample is read as silence; the dynamic range leaves silent channels out (ADR 005 divergences). |
| `midi/routing` | 315 | E | 11 | midi | channel routing. 2.11.7: a fixed velocity is held to 0 .. 127. |
| `midi/v2` | 194 | E | 5 | midi | MIDI 2.0 UMP. |
| `meter` | 589 | E | 17 | buffer | level/loudness meters; preallocate scratch. 2.11.6: the LUFS blocks are reserved in `new()`; a sample ≥ 2^480 counts as non-finite; the peak hold is never under the peak (ADR 005 divergences). 2.11.7: a bank takes 24 bytes a slot, and answers 0 when it does not fit. |
| `synthesis/mod` | 238 | F | 7 | buffer, **naad** | synthesis facade over naad. 2.11.5: `render_to_buffer` refuses more samples than a vec holds, a product that wraps included. |
| `sampler` | 114 | F | 3 | buffer, **nidhi** | sample playback over nidhi. 2.11.5: the same check as `synthesis`. |
| `creature` | 157 | F | 6 | buffer, error, **prani** | creature vocal over prani. |
| `environment` | 316 | F | 6 | buffer, error, **garjan** | nature sound over garjan. |
| `mechanical` | 193 | F | 5 | buffer, error, **ghurni** | mechanical sound over ghurni. |
| `voice_synth/mod` | 463 | F | 21 | buffer, error, **svara** | glottal/formant/tract over svara. |

### L2 — depend on L1

| Module | LOC | Wave | T | Deps | Notes |
|--------|----:|:----:|--:|------|-------|
| `buffer/ops` | 236 | B | 7 | buffer, error, (analysis) | crossfade → out-slice; `normalize_to_lufs` gated on analysis (defer that fn). 2.11.5: `crossfade` checks its allocation; `normalize_to_lufs` follows the corrected loudness. 2.11.6: `normalize_to_lufs` applies no gain that is not finite. 2.11.7: `fade_out` clamps a header that claims too many frames, as `fade_in` does. 2.12.4: `crossfade` refuses channels and rates outside the limits before it allocates. |
| `dsp/eq` | 465 | C | 14 | buffer, dsp/biquad | `BandType`→codes; `process()` dry clone → struct scratch. 2.8.3: leaving the bypass clears every band; a band switched back on starts from zero state (ADR 005 divergence). 2.12.4: `new`, `add_band` and `set_params` answer for a refused allocation, the bands as they were; a refused scratch row leaves the block dry. |
| `dsp/deesser` | 323 | C | 7 | buffer, dsp/biquad | `mem::take` swap → explicit reuse; needs `FilterType::BandPass` code. 2.8.3: leaving the bypass clears the detector filter (ADR 005 divergence). 2.11.6: `validate` requires a finite threshold and Q. 2.12.4: it listens to the channels it was made for and no others (the oracle panics on more), and leaves the block alone when its sidechain cannot grow (ADR 005 divergences). |
| `dsp/multiband` (new) | — | 2.3.4 | — | buffer, dsp/biquad, dsp/compressor, resample, convolution, graph | **Not a port**: rust-old has no multiband compressor, so ADR 007 is the reference. LR4 tree crossover with allpass compensation, one `DhCompressor` per band; 256-frame internal chunks, 0 bytes per call. 2.4.3 (ADR 011): linear-phase FIR crossover, sidechain (`dhvani_comp_process_keyed`), band solo / mute, graph node; IIR path bit-identical to 2.4.2. 2.8.1 (ADR 011 amended): low-delay FIR crossover (`new_low_delay`), the bands still summing to a pure delay. 185 assertions. 2.8.3: the node asks its latency live (0 under the own bypass); leaving the own bypass clears the crossovers. 2.12.4: every constructor and `enable_sidechain` answer for a refused allocation; its node goes by the frames claimed, and on with silence when nothing is connected. |
| `dsp/convolution` | 424 | D | 8 | analysis/fft, buffer | partitioned convolution; needs fft. 2.11.6: a sample ≥ 2^512, in the stream or the IR, is read as 0. 2.12.4: `ensure_channels` and `set_ir` answer `DHVANI_ERR_OTHER` for a refused allocation, the stream and the IR as they were; a new channel is one allocation, so a refusal takes nothing (ADR 005 divergence). |
| `dsp/noise_reduction` | 283 | D | 6 | analysis/fft, buffer | spectral subtraction; needs fft. 2.11.5: the overlap-add runs a hop past each end, so no sample is divided by one window alone (ADR 005 divergence); the interior keeps its bits. |
| `midi_ci` (new) | — | 2.9.4 | — | sysex, mpe, error | **Not a port**: ADR 020 (references: MMA / AMEI M2-101-UM v1.2, M2-102-U v1.1, M2-120-UM v2.0.3). MIDI-CI payload codec: discovery, endpoint, invalidate MUID, ACK / NAK, every profile configuration message; version 1 / later rules; the MPE Profile answered for a `DhMpeRx` (profile inquiry, details: channels and features, set on / off). 225 assertions. 2.9.5 (ADR 020 amended): the MPE Profile at level 7F; Set On over an enabled profile disables it first (two reports); `ci_read` reads the header before the body's bytes; 7E / 7F addresses carry 0 channels. 265 assertions. |
| `mpe` (new) | — | 2.5.3 | — | voice, midi, error | **Not a port**: ADR 015 (reference: MMA RP-053). Zones from the MCM with the spec's overlap / reset rules; RPN 0 zone-wide on members; per-channel bend / pressure / CC74 written into the voices held on each channel, manager bend added per note; a §3.2 member-channel allocator and byte writers; 349 assertions incl. an independent allocator model. 2.9.1 (ADR 015 amended): MIDI Modes 3 / 4 on the basic channel (a zone's lowest member; a non-MPE channel on its own), mono note-ons retrigger or legato, program change / bank select pass on a Mode 4 member; CC96 / 97 step RPN 0 a semitone (TiMidity++'s rule). 476 assertions. 2.9.4 (ADR 015 amended): the MIDI-CI MPE Profile's zone (`rx_profile_on`, manager channel 1, sensitivity 48 set on the manager, MCM and mode messages ignored, `rx_set_mono`). 526 assertions. 2.9.5 (ADR 015 amended): enabling the profile starts its zone fresh; CC120 passes on profile members; an upper zone's MCM beside the profile; `rx_set_mono` and `rx_set_zone` stop the zone's notes; a Mode 4 retrigger takes the held note's voice when none is idle (about 40% cheaper). 574 assertions. |
| `sysex` (new) | — | 2.5.2 | — | midi_v2, error | **Not a port**: ADR 014. MIDI 1.0 SysEx receiver / writer / manufacturer IDs; UMP SysEx7 / SysEx8 encoders and a fixed-slot assembler keyed by (kind, group, stream); 96 assertions. 2.9.3 (ADR 014 amended): the UMP Mixed Data Set (encoder; the assembler takes data sets by (group, MDS ID), chunked, with abort), the universal SysEx catalogue (header reader, the MMA table's names), device inquiry, 16-bit MfrIDs. 252 assertions. 2.9.5 (ADR 014 amended): a SysEx8 end with byte count 15 aborts its message; another UMP on a SysEx7 message's group ends it (`ump_sysex_rx_other` for the UMPs the assembler does not see). 296 assertions. |
| `midi_sync` (new) | — | 2.5.1 | — | clock, error | **Not a port**: ADR 013. MIDI clock / SPP generated from an AudioClock, a byte-level clock follower, MTC timecodes (drop-frame), quarter-frame and full-frame generation and decoding; 94 assertions. 2.9.1 (ADR 013 amended): reverse-play quarter frames (the forward grid walked down) and a follower for both directions; MTC user bits; cueing set-up / real-time messages with `cue_to_samples`; the full-frame writer refuses a device past 7 bits. 250 assertions. 2.9.2 (ADR 013 amended): the system messages as UMP words (message type 1), group-filtered UMP followers on the byte path, and the SysEx readers' payload forms for both SysEx assemblers. 326 assertions. 2.9.5 (ADR 013 amended): MTC sample rates 1 .. 768,000 (a rate of 2^62 divided by zero); the follower refuses non-data bytes; a Time Code Offset's time is checked; reserved Special events not written; generators refuse a block past `VEC_CAP_MAX` messages. 359 assertions. 2.11.5 (ADR 013 amended): `spp_from_clock` answers on the tick grid; the follower counts intervals of 0. 379 assertions. 2.11.7: `spp_to_samples` answers on the tick grid; the timeline ends at 2^62 (ADR 013). |
| `smf` (new) | — | 2.5.0 | — | midi, error, stdlib str | **Not a port**: ADR 012. Standard MIDI File reader (strict, bounded, per-fault codes), canonical writer, merged tempo map, clip conversion; 137 assertions incl. every-prefix truncation and 3,000 mutants. 2.9.0: a lenient reader with repair flags, per-track tempo maps for format 2, `track_to_clip`, clips with bend / pressure / program. 2.9.5 (ADR 012 amended): the event cap counts the events `write()` emits, so whatever parses writes; `from_clip` refuses out-of-range fields and negative positions / durations; the merged tempo map by one sort (was O(T²)); `to_clip`'s key tables kept per file. 383 assertions. |
| `denoise` (new) | — | 2.4.2 | — | buffer, analysis/fft | **Not a port**: ADR 010. Streaming suppressor (minimum-statistics floor, decision-directed Wiener gain, sine-window STFT at hop N/2, latency N − 1); the 2.0 `noise_reduction` port stays for whole-buffer cleanup; 56 assertions. 2.8.3: leaving the own bypass empties the stream, keeping the noise estimate. 2.11.6 (ADR 010 amended): the tracker counts a bin's power for at most 100 times the smoothed, so a click is not taken for the noise floor; 69 assertions. |
| `stretch_rt` (new) | — | 2.4.1 | — | stretch, analysis/fft, buffer | **Not a port**: ADR 009. The 2.4.0 vocoder streamed (push / pull, two FIFOs, alloc-free after `new()`); equals the offline vocoder bit for bit at fixed settings; 76 assertions. 2.8.3: a pitch raise the input in hand cannot cover glides in instead of leaving silence; `latency_frames()` counts the read-back taps at pitch 1 (1,041 at window 1024); `output_delay()`. 2.10.0 (ADRs 008, 009 amended): `set_channel_lock`, an opt-in lock of the channels' phases (off by default: the output is 2.9.5's bit for bit), and the locked offline calls `time_stretch_locked_win` / `pitch_shift_ratio_locked_win`. 2.10.1: `set_transients` (opt-in): a streaming detector, a phase reset, the frame moved onto the grid (the onset in two looks), a 4-frame ratio-1 hold and its payback (`dh_str_tpos`, `_hold_len`, `_tstep`, `_repay`); latency + 1.5 windows while on; the `*_opts` offline calls. 2.10.2: `set_formants` (opt-in): the frame's magnitudes take the formant gain between the phase step and the synthesis, at the pitch set when the frame is made; no latency, no state, 0 bytes a block; `DH_PV_OPT_FORMANTS`. 2.10.3 (the sweep): the transient engine rebuilt: the gap between attacks, the move counting tdev (`dh_str_place`, `dh_str_behind`), moves up to 1.5 windows back with the FIFO keeping two windows always, holds while the frames hold the attack, every move and setting change re-planning the payback (`dh_str_replan`), none after `finish()`, the detector's ring of past frames (`dh_str_ring_push` / `_pick`); `process()` feeds its whole block. 2.12.4: `new()` answers 0 for any refused allocation. |
| `stretch` (new) | — | 2.4.0 | — | buffer, analysis/fft, buffer/resample | **Not a port**: rust-old has no time stretch or pitch shift, so ADR 008 is the reference. Phase vocoder with identity phase locking; pitch = stretch + windowed-sinc read-back; offline (buffer → buffer); 66 assertions against analytic references. 2.10.0: the frame code split into analysis, the lock (`dh_pv_lock_all`: one rotation per peak region, shared by every channel) and resynthesis; one channel alone runs the old code in its old order, bit for bit. 2.10.1: the transient detector (`dh_pv_rose`, `dh_pv_onset`, `dh_pv_transient`), the attack's two estimates (`dh_pv_onset_offset`, `dh_pv_onset_at`) and one phase step for every case (`dh_pv_phase_step`). 2.10.2: formant preservation (`dh_pv_formant_lift`, `dh_pv_formant_env`, `dh_pv_formant_apply`, `dh_pv_formants`): Rubber Band R3's cepstral envelope (lifter sr / 650), bin k scaled by A(p k) / A(k) within 1/60 .. 60; locked channels share their summed magnitudes' envelope. 2.10.3: the phase step's transient mode (reset what rose, carry the rest at the last frequency: `wfreq`, `mprev`), the SuperFlux maximum filter on the rise tests (`dh_pv_rise_width`, `dh_pv_row_max`), and real-input transforms in every frame. 2.12.4: at most `DH_MAX_CHANNELS` channels; a refused allocation is always 0 (one refused row gave wrong samples). |
| `analysis/stft` | 262 | D | 4 | analysis, buffer, error | 4 per-frame scratch → preallocate. |
| `analysis/chroma` | 139 | D | 4 | analysis, buffer | chromagram. |
| `midi/translate` | 210 | E | 10 | midi | note/CC translation; no alloc. Up-scaling is min-center-max, not the oracle's bit replication (ADR 005). |
| `graph` | 1174 | E | 21 | buffer | RT-safe node graph (largest module); 5 scratch to preallocate. See `docs/decisions/003-rt-safe-graph-design.md`. 2.8.2 (ADR 019): latency / finished asked live through optional query fns, a bypassed node reports latency 0 (ADR 005 divergence), `dhvani_plan_is_stale`. 2.8.3: a node's latency reads as at most `VEC_CAP_MAX`; the compensation delays are reported for the host to apply, as in rust-old. 2.11.5: a cycle that cannot make an output buffer answers 0. 2.11.7: `proc_new` refuses a format no buffer can have. 2.12.3 (ADR 026): `dhvani_plan_connection_delay`, and a processor that applies it with `dhvani_graph_proc_set_compensation`, off by default. 2.12.4 (ADR 026's and ADR 024's amendments): held paths go on by node or by id over a rebuild, and carry their source's marks; the processor's header and samples are on every output, every cycle; no node runs in a cycle that is refused memory; building a graph answers for a refused allocation (compile does not). |
| `graph_nodes` (new) | — | 2.8.2 | — | graph, compressor, limiter, gate, oversample, convolution, denoise, stretch_rt, pan, delay, reverb, eq, graphic_eq, deesser, meter | **Not a port**: ADR 019. Node forms of the compressor (plain, keyed), limiter, saturator, convolution, denoiser, oversampler with its stage and the real-time pitch shift; each equals its processor run directly, bit for bit; 0 bytes per cycle. 2.8.3: the pitch node reports `output_delay()` (a pitch change moves it), 0 at stretch ≠ 1, held through the drain; node latencies read as at most `VEC_CAP_MAX`. 2.11.6: the pitch node resets its stretcher while it passes the input through. 2.12.1 (ADR 024): a mixer's nodes, namely input (a queue), gain, pan, both EQs, de-esser, delay, reverb, mixer and both meters. 2.12.2 (ADR 025): the gate. 2.12.4: gain, pan and mixer nodes start at the gain set wherever nothing was heard before, and back in a plan; every node goes by the frames an input claims. |
| `acoustics` | 467 | F | 9 | buffer, error, dsp, **goonj** | convolution reverb / FDN / ambisonics over goonj. 2.11.5: `convolve_multiband` refuses a NaN mix; `process_fdn` checks its storage by division. 2.11.6: `process_fdn` feeds the network 0 for a bad frame, and refuses a NaN mix. |

### L3 — depend on L2

| Module | LOC | Wave | T | Deps | Notes |
|--------|----:|:----:|--:|------|-------|
| `dsp/graphic_eq` | 377 | C | 13 | buffer, dsp/eq | 10-band ISO; preset string table; in-place rebuild. 2.8.3: the first block after skipped ones (disabled, flat) restarts every band (ADR 005 divergence). 2.12.4: 0 for a refused allocation. |
| `analysis/key` | 213 | D | 5 | analysis/chroma | Krumhansl key detection. |
| `analysis/onset` | 183 | D | 5 | analysis | spectral-flux onset. |

### L4 — top of the graph

| Module | LOC | Wave | T | Deps | Notes |
|--------|----:|:----:|--:|------|-------|
| `analysis/beat` | 284 | D | 4 | analysis/onset,key | tempo/beat tracking. 2.11.7: the confidence is measured (the oracle's is always 1), and a tempo has a period of a hop at least (ADR 005 divergences). |
| `lib` (crate root) | 348 | G | 3 | (all) | facade → `[lib] modules` order; drop trait assertions/doctests. |
| `tests/mod` | 1102 | G | 47 | (all) | integration parity suite → `tests/*.tcyr`. |
| `tests/proptest_tests` | 232 | G | 20 | (all) | property tests → deterministic Cyrius equivalents. |

---

## Blocked / deferred

### Waited on a sibling's port

| Module | LOC | T | Waited on | Feature |
|--------|----:|--:|-----------|---------|
| `voice_synth/bhava_bridge` | 881 | 38 | **bhava** (energy/mood/stress/traits), in Cyrius since its 3.0.0 (2026-12-11) | `bhava-voice` |

Nothing blocks the bridge any more, and it is not ported yet: see [`roadmap.md`](roadmap.md).
Its other upstream dep (svara for voice) is ported too.

**✅ `g2p/mod` (269 LOC, 14 tests) — UNBLOCKED + ported 2.2.0** (2026-07-06), once
**shabda 3.0.0** landed. `src/g2p.cyr` = the two `dhvani_g2p_text_to_phonemes` /
`dhvani_g2p_speak` bridges (the Rust module is otherwise `pub use` re-exports —
no-ops in Cyrius's flat namespace). shabda 3.0.1 + its subtree (shabdakosh 3.0.2
dictionary, varna 2.0.0 phoneme inventories) are vendored into `lib/` and included
in dependency order (`… svara → varna → shabdakosh → shabda`), like the Wave F
siblings — the wrapper externalizes them from the dist (unused refs DCE-prune).
Reachable stdlib leaf added: `hashmap` (dict `map_*`); `mmap` (dead `shbdk_lazy_open`
loader) and `bayan` stay out — unreachable, they DCE-prune like the json/http refs.
Parity: `tests/g2p.tcyr` (14 tests one-for-one) +
`tests/bundle_g2p.tcyr` (dist-externalization check).
2.3.2: the two `heteronym_select_variant_*` tests assert the rule's own
`default_variant` / `context_variant` instead of the oracle's literal 0 / 1. shabda 3.1.3
fixed seven rules whose indices assumed the default pronunciation is listed first; the
dictionary lists `read` as [/riːd/, /rɛd/], so its default is now index 1. The oracle's
numbers encoded that bug ("I will read" said /rɛd/).

### Platform-blocked — no Cyrius primitive exists

| Module | LOC | T | Reason | Path forward |
|--------|----:|--:|--------|--------------|
| `simd/x86` | 1002 | 0 | SSE2/AVX2 `std::arch` intrinsics + `#[target_feature]` unsafe + `is_x86_feature_detected!` | **Superseded in 2.3.2.** The intrinsics do not port; the kernels they accelerate run on `f64v_*` (SSE2) / `f64v256_*` (AVX2, CPUID-gated by `simd_has_avx2`) in `src/simd.cyr`. See `docs/guides/simd.md`. |
| `simd/aarch64` | 482 | 0 | NEON intrinsics, same class | **Superseded in 2.3.2.** `f64v_*` lowers to NEON on aarch64. |
| `ffi` | 417 | 13 | C-ABI `extern "C"` / `#[no_mangle]` / raw-pointer opaque handles / `CString`; free-less allocator also makes `*_free` no-ops (breaks the C ownership model) | **Deferred.** Consumers link the bundle once they are ported (jalwa has). Re-architect as an in-language handle-table API only if a C boundary is ever needed. |
| `capture/pw` | 788 | 9 | PipeWire/`spa` unsafe FFI (RT client, POD serialization) | **Superseded** by vani (ADR 004, `docs/decisions/004-pipewire-feature-gated.md`). `capture/mod` + `capture/record` ported without it. |

### Dropped (not ported)

- `tests/serde_tests` (206 LOC, 31 tests) — no serde in Cyrius; the whole suite
  is round-trip tests. Drop.

---

## Progress log of the 2.0.0 port (closed)

Kept as it was written, wave by wave: each count, "in flight" and "deferred" is that of its
day. Current state is in [`state.md`](state.md).

**8 / 64 modules ported — Wave A (Foundation) COMPLETE. 163 parity assertions green.**

| Module | Cyrius | Tests | Notes |
|--------|--------|------:|-------|
| ✅ `error` | `src/error.cyr` | 20 | 9 codes + names + finite/sentinel helpers |
| ✅ `clock` | `src/clock.cyr` | 14 | `AudioClock` struct; Option→NaN sentinel; int↔f64 |
| ✅ `simd` | `src/simd.cyr` | 34 | 14 scalar kernels; SIMD arms dropped (platform-blocked). 2.3.2: 14 packed/walked kernels + 14 `_scalar` oracles, 59 assertions |
| ✅ `buffer/mod` | `src/buffer.cyr` | 23 | `AudioBuffer` + `BufferPool`; mix/resample_linear |
| ✅ `buffer/dither` | `src/dither.cyr` | 6 | TPDF + noise-shaped; u32 xorshift masked |
| ✅ `buffer/convert` | `src/convert.cyr` | 44 | i32/planar/mono-stereo/i24-packed/downmix |
| ✅ `buffer/resample` | `src/resample.cyr` | 12 | windowed-sinc (scalar); Blackman-Harris window. 2.3.2: the oracle's default `simd` path (weights once per frame), with the `not(simd)` path kept as `dhvani_resample_sinc_scalar` |
| ✅ `buffer/ops` | `src/ops.cyr` | 10 | crossfade + fades (equal-power matched inline) |

**Deferred out of Wave A** (not blockers):
- `AudioBuffer::AudioBufferRef` (borrowed view — no tests; a "ref" is the same handle).
- `buffer/ops::normalize_to_lufs` + `resample::sine_frequency_preserved` test →
  Wave D (need `analysis::measure_r128` / `spectrum_dft`).
- `dither` defines `dh_xorshift32_next`; Wave B `oscillator`/`noise` must **reuse**
  it (share, don't redefine) to keep the dist bundle collision-free.

**Wave B (DSP core) — in flight** (9/64 total; 177 parity assertions):
- ✅ **abaco wired** — `[deps.abaco]` (`path=../abaco` + git/tag), vendored
  `lib/abaco.cyr`, `cyrius.lock` written. DSP helpers verified; abaco's unused
  json/http/net DCE-prune (benign warnings). No stdlib expansion needed.
- ✅ `oscillator` → `src/oscillator.cyr` — Waveform→codes; PolyBLEP via
  `abaco::poly_blep`; u32 xorshift inlined; `F64_TAU` exact. **14 green**.
- ✅ `pan` → `src/pan.cyr` — `abaco::constant_power_pan` (out-pointers). **11 green**.
- ✅ `gain_smoother` → `src/gain_smoother.cyr` — EMA attack/release; nested
  params struct; serde test dropped. **9 green**.
- ✅ `lfo` → `src/lfo.cyr` — 6 shapes; S&H xorshift; `F64_TAU`. **15 green**.
- ✅ `envelope` → `src/envelope.cyr` — ADSR state machine; params struct;
  set_params error code. **15 green**.
- ✅ `automation` → `src/automation.cyr` — breakpoint curves (step/linear/exp/
  smooth); `Exponential(f32)` payload → `exp` field; `f64_pow(0)` guarded. **22 green**.
- ✅ `svf` → `src/svf.cyr` — Cytomic SVF, 8 modes; per-channel state vec;
  `dhvani_tan` (added to error.cyr — no `f64_tan` in stdlib). **16 green**.
- ✅ `biquad` → `src/biquad.cyr` — RBJ cookbook, 8 types; data-carrying
  `FilterType{gain_db}` → code + separate field; `abaco::angular_frequency`/
  `db_gain_factor`; SIMD stereo fast-path dropped (scalar loop) — restored in 2.3.2 on
  `dh_simd_biquad_stereo_raw`. **16 green**.
- ✅ `dsp/mod` → `src/dsp.cyr` — facade free fns (noise_gate/hard_limiter/
  normalize) + `soft_knee_gain`; abaco db-math re-exports. **24 green** (12
  tests; 7 deferred to Wave C — need compressor/limiter/delay/eq).
- ✅ `routing` → `src/routing.cyr` — N×M matrix; `Vec<Vec>`→flat arena
  (`out*inputs+inp`); apply Result→null-handle. **19 green**.

**L1 layer complete.** Wave C (DSP dependents) — in flight:
- ✅ `compressor` → `src/compressor.cyr` — envelope follower; `dsp::soft_knee_gain`
  (slope=1/ratio−1); abaco `time_constant`/dB math. **8 green**.
- ✅ `limiter` → `src/limiter.cyr` — inf:1 (slope=−1), instant attack + hard-clamp
  safety net. **10 green**.
- ✅ `delay` → `src/delay.cyr` — delay line (per-channel ring buffers) + modulated
  delay (chorus/flanger, sine LFO, interpolated reads). **9 green**.
- ✅ `reverb` → `src/reverb.cyr` — Schroeder/Freeverb (4 combs → 2 allpass per
  channel; damped feedback; rate-scaled delays). **6 green**.
- ✅ `eq` → `src/eq.cyr` — parametric EQ; BandType→codes; parallel config/filter
  vecs; **struct-owned dry-scratch** (kills the per-call `.clone()` alloc). **18 green**.
- ✅ `deesser` → `src/deesser.cyr` — sidechain bandpass detector; struct-owned
  sidechain+scratch reuse (alloc-free). **9 green**.
- ✅ `graphic_eq` → `src/graphic_eq.cyr` — 10-band ISO; wraps eq; **in-place
  rebuild** (avoids per-preset eq realloc); preset tables via if-chains;
  hex consts for `1.4`/`0.01`. **19 green**.
- ✅ `dsp/mod` re-completed to **19/19 tests** (33 assertions) — the 7 deferred
  integration tests (compressor/limiter/delay/eq) re-enabled.

**Waves A+B+C COMPLETE — entire DSP surface ported (25/64, 412 assertions).**
Ported via a 4-agent workflow (eq+deesser parallel → graphic_eq → verify);
independently reviewed (hex constants, dry/wet blend, reduction formula) — parity holds.

**Wave D (analysis) — in flight (29/64, 453 assertions):**
- ✅ `zcr` → `src/zcr.cyr` — sign-change rate; ZcrResult. **6 green**.
- ✅ `waveform` → `src/waveform.cyr` — min/max peak windows (Vec<Vec<(f32,f32)>>
  → per-channel flat interleaved vecs). **10 green**.
- ✅ `analysis/mod` → `src/analysis.cyr` — `Spectrum` type + `spectrum_dft` +
  centroid/rolloff + loudness_lufs/is_silent/suggest_gain (`log10`=ln/F64_LN10). **19 green**.
- ✅ `fft` → `src/fft.cyr` — radix-2 Cooley-Tukey `fft_in_place` + Hann-windowed
  `spectrum_fft` (pow2 helpers; rounds window down). **6 green**.
- ✅ `dynamics`(30), `loudness`(5), `stft`(7), `chroma`(6), `convolution`(10),
  `noise_reduction`(8), `key`(7), `onset`(14), `beat`(7) — ported via a 10-agent
  workflow (6 parallel → key+onset → beat → verify). Independently reviewed:
  loudness K-weighting coeffs (`HighShelf 4dB/1681/0.707` + `HighPass 38/0.5`),
  convolution IFFT (conjugate trick, `real/N`), chroma pitch-mapping — parity holds.

**Waves A+B+C+D COMPLETE — DSP + analysis ported (38/64, 547 assertions).**

**Wave E (MIDI / meter / capture / graph) — COMPLETE (47/64, 1067 assertions):**
- ✅ `midi/mod` → `src/midi.cyr` — NoteEvent/CC/MidiEvent(kind-code + fat struct)/
  MidiClip; bubble-insert sorted add; range query by scan (the oracle's
  `partition_point` over note ends is unsound with varying durations; since 2.3.3 the scan
  starts from a sound lower bound and stops early). **51 green** (hand-ported). 2.9.0: the
  clip also holds pitch bend, channel / poly pressure and program change (`messages`), a
  dhvani extension for SMF import (ADR 012).
- ✅ `midi/voice`(25), `midi/routing`(28→`midi_routing.cyr`), `midi/v2`(4→`midi_v2.cyr`),
  `midi/translate`(273 — full 0..127 roundtrips→`translate.cyr`), `meter`(53,
  atomics→plain fields), `capture/mod`(26→`capture.cyr`), `capture/record`(21→
  `record.cyr`) — ported via a 7-agent workflow + independent review (voice A4
  const `0x407B800000000000`=440.0 defined locally per the abaco gap).
- ✅ `graph` → `src/graph.cyr` — RT-safe node graph, the largest module (1174 LOC).
  AudioNode trait → **fn-ptr dispatch** (`DhGraphNode{process_fp;state;flags}` +
  `fncall3`); NodeId atomic → module-level `var DH_GRAPH_NEXT_ID`; HashMap → parallel
  vecs + linear scan; Kahn topo sort (2.3.3: replicates rust-old's ready queue exactly,
  partition_point insert included; "max-ready-first" was not Rust's order);
  double-buffered plan swap → shared length-1 pending cell. Dropped
  `process_parallel` (`#[cfg(feature="parallel")]`, rayon). **37 green (20/21 tests)**.

**Wave G — assembly (in flight):**
- ✅ Re-enabled the two analysis-gated tests deferred from Wave D: ported
  `dhvani_ops_normalize_to_lufs` (measure_r128 → gain → apply; Err→NaN since a
  valid gain_db can be negative; added `DH_NAN` to error.cyr) with its
  `normalize_to_target_lufs` test, and `resample`'s `sine_frequency_preserved`
  (resample 44.1→48k → `spectrum_dft` → dominant bin within 2 freq-bins of 440 Hz).
  ops.tcyr/resample.tcyr gained the loudness/analysis include chains. **55 suites,
  1202 assertions.** In the dist bundle `ops` must follow `loudness` (new dep edge).
- ✅ `lib` facade + `dist/dhvani.cyr` bundle. `[lib].modules` populated with all 54
  modules in L0→L4 topological order (caught: `waveform`/`zcr` use `DhAudioBuffer`
  so follow `buffer`, not L0; `ops` follows `loudness`). `cyrius distlib` →
  `dist/dhvani.cyr` (9.4k lines / 340 KB) — **externalizes abaco + the 10 siblings**
  (dhvani ships only its own code; consumers link siblings for the features they
  use, unused refs DCE-prune). The Rust `lib.rs` `pub use` facade is a no-op in the
  flat namespace; its crate-root helpers were folded into `error.cyr` in Wave A.
  Validated by `tests/bundle.tcyr` (core consumer: abaco+dist, 6 layers; since 2.2.3 the
  build also adds every `[deps]` bundle to it) +
  `tests/bundle_synth.tcyr` (synthesis feature: naad chain+abaco+dist). NOTE: linking
  ALL 10 siblings + dist in one unit overflows the compiler's 16384 LEXID cap — an
  unrealistic "every feature at once" case; per-feature linking is well under it
  (dissolves under scoped modules, see the migration horizon).
- ✅ Integration + dsp-reference + proptest suites (`tests/mod` + `proptest_tests`,
  `serde_tests` dropped) — ported against the assembled `abaco + dist/dhvani.cyr`
  (doubles as bundle validation), via a port→adversarial-verify workflow:
  `integration`(21/41), `integration_advanced`(8/125, graph fn-ptr nodes + stress +
  EBU R128), `dsp_reference`(18/20, numerical parity), `proptest`(20/228, property
  tests → deterministic multi-input drivers). **67 tests / 414 assertions.**
- ✅ **abaco 2.3.2 dep bump** — the `db_conversion_roundtrip_accuracy` port caught
  abaco's `DB_SCALE`/`DB_EXP`/`DB_GAIN_EXP` encoding `ln(10)=2.303597` (should be
  2.302585): ~0.04%/dB drift inherited by 8 dhvani DSP modules (compressor, limiter,
  dynamics, deesser, analysis, biquad, ops, loudness). Fixed upstream, re-vendored;
  the dB tests now exercise abaco's real functions. Confirmed ripple-free (61 suites,
  1625 assertions green).
- ✅ Hot-path `.bcyr` benches (`tests/hotpath.bcyr`) + `BENCHMARKS.md` — 2.0.0
  scalar baseline: per-sample osc 63ns / biquad 51ns / svf 55ns; per-block SIMD
  kernels ~11–13ns/sample; radix-2 FFT-1024 713µs.
- ✅ CHANGELOG `[2.0.0]` finalized and 2.0.0 tagged (`VERSION`=2.0.0, deps pinned).

**Wave F (synthesis stack) — COMPLETE (54/64, 1200 assertions):**

*Sibling-bundle consumption — the hard part, solved this cycle.* The 7 wrapped
siblings each re-export a sibling engine; in Cyrius the `pub use` re-exports are
no-ops (flat namespace — consumers call the sibling's bare symbols), so only each
wrapper's adapter code + tests port. The bundles are **vendored into `lib/`
(committed) and `include`d in dependency order**, NOT wired as `[deps]` (until 2.2.3, which
made them `[deps]`):
- `[deps.X]` auto-includes transitive bundles in an order that breaks cross-bundle
  *type* refs — naad does `sizeof(CoupledRooms)` (a goonj type) → "sizeof: unknown
  type" unless goonj precedes naad. Only cross-bundle type edge: naad→goonj.
- `[deps]` also enforces sibling manifests' stdlib, which for prani/nidhi/garjan/
  ghurni includes `bayan` (136 KB). Force-including bayan overflows the compiler's
  16384-entry LEXID identifier table. Their `bayan_json_v_*` calls are unreachable
  in the ported tests → DCE-prune (like abaco's json helpers), so bayan isn't
  needed at all.
- **Order:** `sakshi → hisab → goonj → naad → shravan → svara → ghurni → garjan
  → prani`. sakshi (logging, called by goonj/garjan/ghurni/prani); hisab (HVec3,
  *reachable* from goonj's ray tracing — genuinely required); goonj (CoupledRooms
  for naad); shravan (WAV codec — nidhi externalizes its `STREAM_EVT_*`/`wav_*`).
  hisab compiles clean under this order on both 6.4.3 and 6.4.4 — the earlier
  "hisab:16026 array size" error was a mis-ordered-concat artifact, not a break.
- Symbol convention: bare `<module>_<fn>` (`osc_new`, `fm_engine_new`, `n_engine_*`,
  …). (naad 2.1.1 removed its `amplitude_to_db`/`db_to_amplitude`, clearing the
  former abaco↔naad duplicate-symbol warning.) Every dist externalizes its deps
  (naad→goonj, goonj→
  sakshi/hisab, nidhi→naad+shravan); the consumer assembles the full set.

Ported:
- ✅ `synthesis` → `src/synthesis.cyr` — ~90 lines of naad re-exports drop; the two
  closure bridges (`render_to_buffer`, `render_stereo_to_buffer`) port with
  `FnMut` → fn-ptr + state (`fncall1`/`fncall3`); naad's `*_next_sample(self)` fns
  are valid callbacks as-is. **7 tests / 11 assertions** driving naad oscillator/
  FM/subtractive/granular/karplus/drum-kick + pan.
- ✅ `sampler` → `src/sampler.cyr` — nidhi re-exports drop; `render_to_buffer`
  pulls `n_engine_next_sample`. **3 tests / 5 assertions** (bank→zone→instrument→
  engine, note_on/pitch-shift/note_off). Consumed via `…→naad→shravan→nidhi`
  (nidhi externalizes shravan for `STREAM_EVT_*`/`wav_*` — supplied by the chain,
  not a nidhi defect; keeping nidhi consistent with the ecosystem's dep model).

- ✅ `voice_synth`(svara) — 21 tests / 61 assertions. 3 render bridges
  (render_sequence/render_phoneme → null-sentinel on `svara_is_err`; render_vocal_tract
  → direct per-frame `svara_glottal_next_sample`+`svara_tract_process_sample`). The
  one real callback (batch_render_with_progress) → fn-ptr via `callptr`. Drops the
  dep-blocked `voice_synth/bhava_bridge` (bhava).
- ✅ `creature`(prani) — 6 tests / 12 assertions (wolf/cat/dragon/songbird + species
  + voice-builder). render_vocalization → sentinel on negative `PRANI_ERR_*`.
- ✅ `environment`(garjan) — 6 tests / 10 assertions. `render_environment<S>` +
  `render_block` → **trait→fn-ptr** (`fncall2(synth_fp, state, …)`), render_impact concrete.
- ✅ `mechanical`(ghurni) — 5 tests / 10 assertions. `render_mechanical<S>` /
  `render_mechanical_at_rpm` → fn-ptr (process_block + set_rpm), render_engine concrete.
- ✅ `acoustics`(goonj) — 9 tests / 24 assertions. Richest bridges: generate_ir
  (hvec3), goonj IR→dhvani `ConvolutionReverb`, convolve_multiband, real per-frame
  `process_fdn` (mono-sum→FDN→wet/dry), cardioid B-format decode (L=W+Y, R=W−Y),
  WAV export (RIFF-header byte-checked), 6 room presets (dims match oracle).

Ported via a 10-agent workflow (5 port → 5 adversarial-verify), then independently
re-swept (55 suites green on cycc 6.4.5) + spot-reviewed (acoustics bridges real,
preset dims match Rust, no weakened/tautological assertions).

Wave F blocked/deferred at the time: `voice_synth/bhava_bridge` + `g2p` (dep: bhava/shabda);
`ffi`, `simd/{x86,aarch64}`, `capture/pw` (platform).

### Cyrius idioms confirmed (this port)

- Symbol prefix `dhvani_` (public), `dh_` (internal), `DHVANI_`/`DH_` (constants) or `Dh`
  (structs) on every top-level name (flat-namespace coexistence with naad/svara/goonj
  bundles — verified against svara's `SVARA_*`).
- **Decimal float literals parse** (`1.0`, `2.5`, `0.001`) — use them; hex bit
  patterns only where clarity demands. **Gotcha**: an integer literal `120` is
  NOT `120.0` as an f64 (it's a denormal bit pattern) — f64-typed args must be
  decimals; integer-count args (sample_rate, frames) stay integer literals.
- int↔f64: `f64_from(i)` (int→f64), `f64_to(x)` (f64→int), `f64_trunc(x)`
  (truncate toward zero, matches Rust `as u64`). Compare: `f64_lt/le/gt/ge`,
  `f64_max/min/clamp`, `f64_abs`. `0` == `+0.0` bit pattern (fine for f64 compare).
- structs: `#derive(accessors)` + `struct T { a; b; }` → `T_a(self)` / `T_set_a`;
  construct `var s = alloc(sizeof(T)); T_set_a(s, v);`. Methods → `module_verb(self, …)`.
- test suite `.tcyr`: `include` deps in order → `alloc_init()` → `test_group()` +
  `assert`/`assert_eq`/`assert_streq` → `var rc = assert_summary(); syscall(SYS_EXIT, rc);`.
  Run: `flock <scratch>/dhvani-build.lock cyrius test tests/<mod>.tcyr`.
- **trait objects → fn-ptr dispatch** (graph's `AudioNode`): a "node" = a struct
  holding a `process_fp` (`&fn_name` — address-of the NAME) + opaque `state` ptr +
  the flags the trait's default methods carried; call via `fncall3(fp, state, …)`
  (integer/pointer args only). Concrete impls live in the test unit; `.tcyr` files
  can define top-level `fn`/`struct`. **Atomic counter → module-level `var`** (mutate
  across calls). `var` is per-name-once-per-function but **may sit inside a loop**.
