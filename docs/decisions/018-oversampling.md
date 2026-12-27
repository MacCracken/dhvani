# ADR 018: Nonlinear stages run inside a streaming 2× / 4× halfband oversampler with a whole-frame latency

## Status
**Accepted** (2026-12-01, 2.6.2). **Amended in 2.8.1:** a minimum-phase (IIR allpass) chain,
`new_min_phase()`. **Amended in 2.8.2:** graph nodes for the oversampler and the saturator. This is the third item of the 2.6.x "Formats and sample
rates" line (`roadmap.md`): a 2× / 4× oversampling wrapper for the nonlinear stages
(limiter, saturation). rust-old has no oversampling, so there is no oracle. The filters
are ADR 017's halfbands; the checks measure what oversampling is for.

## Context

A nonlinear stage makes harmonics. At the base rate, any harmonic above the Nyquist
frequency folds back into the band as an inharmonic alias. Clipping a full-scale 9 kHz
tone at 44.1 kHz puts its 3rd harmonic (27 kHz) at 17.1 kHz, only 17 dB down. dhvani has
three such stages:
- **`dhvani_dsp_hard_limiter`**, a clamp.
- **The envelope limiter (`dhvani_lim_process`).** Its attack is instant and its
  safety net is a hard clamp.
- **A saturator**, which the roadmap names but dhvani did not have.

Running a stage at 2× or 4× the rate leaves room above the base band for its harmonics,
and the filter coming back down removes them before they can fold. The wrapper has to:
- run in real time, with state across blocks of any size and no allocation per block;
- hand the stage a normal buffer, so the existing processors run unchanged;
- report its latency as a whole number of frames, for the graph's delay compensation.

## Decision

1. **`DhOversampler`**, a streaming processor (`dhvani_oversampler_new(factor, channels,
   max_block, quality)`, factor 2 or 4).
   - `up(buf)` returns the block at factor × the rate, in a buffer the oversampler owns
     and reuses. Its vec length is set to exactly the block, so processors that walk the
     vec (`dhvani_dsp_hard_limiter`) see only it.
   - `down(buf)` filters and decimates that buffer back into `buf`. It refuses a block
     whose frame count, or a top buffer whose frame count, no longer matches the
     `up()`.
   - `process(buf, fp, state)` runs up, `fp(state, top)` and down, in chunks of
     max_block, so any block length goes. `fp` has the signature of
     `dhvani_lim_process(self, buf)`, so the limiter, the saturator and any processor
     with that shape plug in directly. A null `fp` runs the filters alone.
2. **The filters are ADR 017's halfbands**, to the same spec per quality (60 / 100 /
   130 dB, flat to 0.80 / 0.90 / 0.95 of the base Nyquist), designed 20 dB beyond it.
   - **2×** is one halfband pair. Its transition runs from P to (2 − P) of the base
     Nyquist, so a harmonic folding into the passband is at least A dB down.
   - **4×** adds an inner pair between 2× and 4×. Its transition runs from P to (4 − P),
     which is wide, so the pair is short: half-length 15 at GOOD (8 non-zero taps a side),
     against 79 for the outer pair (40).
3. **The streaming stages.**
   - **Up:** an output pair m is emitted (hl + 1) / 2 inputs after x[m] arrives. The even
     output is x[m] itself, and the odd one is the halfband interpolation.
   - **Down:** an output is the halfband centred hl samples before the newest input of
     each pair. Pairs start on even samples, so that centre is always even.
   - **State:** each stage keeps only its input history, per channel, sized at `new()`.
4. **Latency is a whole number of base frames**, reported by `latency_frames()`.
   - **2×:** the up and down delays add to 2·hl at the 2× rate, which is hl base frames
     (79 at GOOD).
   - **4×:** the delays add to 4·hl1 + 2·hl2 at the 4× rate. hl2 is odd, so that is half a
     base frame short of whole, and a 2-sample delay at the 4× rate rounds it up. The
     latency is hl1 + (hl2 + 1) / 2 (87 at GOOD).
   - **With nothing in the middle**, the chain is a pure delay of exactly that many
     frames, within the spec, up to the passband edge.
5. **`DhSaturator`:** y = tanh(drive · x), with drive in (0, 100]. Output stays in
   (−1, 1). A non-finite sample comes out as 0, per CLAUDE.md's rule that a bad sample
   must not persist. It is a processor with the same signature, for use alone or inside
   the oversampler.

## Verification (`tests/oversample.tcyr`)

**Aliasing**, measured on a full-scale 9 kHz tone at 44.1 kHz, GOOD:

| stage | alias | 1× | 2× | 4× |
|-------|-------|---:|---:|---:|
| clip at 0.5 | 3rd harmonic → 17.1 kHz | −17.2 dB | −155 dB | −192 dB |
| clip at 0.5 | 9th harmonic → 7.2 kHz | −37.2 dB | −37.2 dB | −156 dB |
| tanh, drive 8 | 3rd harmonic → 17.1 kHz | −7.9 dB | −139 dB | −149 dB |

The 9th harmonic (81 kHz) is past the 2× Nyquist, so it still folds at 2×: that is the
case for 4×. A symmetric clip has only odd harmonics, and none of them aliases onto 17.1
or 7.2 kHz at the 2× or 4× rate, so the two frequencies isolate the folds being measured.

**The rest:**
- an impulse peaks exactly `latency_frames()` later, at every factor and quality;
- the identity chain matches the input delayed by that latency, within the spec;
- random block sizes, a block past max_block, and empty blocks in the stream all give
  the same bits as one block;
- reset gives a new oversampler's state;
- stereo is bit for bit each channel alone;
- 0 bytes per block;
- the limiter at 4×, built at the top rate, holds a full-scale tone to its −6 dB
  ceiling.

**Mutation check:** 32 mutants, all caught. 28 fail assertions. The other 4 crash the
test process (segfault or divide-by-zero): they remove the guards that exist to prevent
that crash (the factor and channel checks, the frames-to-storage hold, and `up`'s
max_block check).

## Consequences

- **Cost** (`BENCHMARKS.md`, 2.6.2): 512 stereo frames through the 2× GOOD oversampler
  with a saturator take about 0.4 ms, against 13 µs for the saturator alone. That is
  about 4% of one core at 48 kHz; at 4×, about 0.63 ms. DRAFT's shorter filters cost
  less.
- **The stage runs at the top rate.** A processor with rate-dependent settings
  (the limiter's release, a filter) must be built at factor × the base rate.
- **Latency:** 79 frames at 2× GOOD, 1.8 ms at 44.1 kHz. A graph using the wrapper
  compensates it like any node's latency.
- **Not done, demand-gated:**
  - minimum-phase (IIR allpass) halfbands for near-zero latency, at the cost of phase
    distortion; *done in 2.8.1, see below;*
  - 8× and beyond;
  - a graph-node form of the wrapper (built in 2.8.2, below).

## Amended in 2.6.3 (the 2.6.x close-out sweep)

- **A NaN does not outlive its block in the stage histories.** Each stage keeps its last
  inputs, so one NaN stayed for hl samples, which was 9 later blocks at 2× and 10 at 4×.
  A non-finite history value is now cleared at the end of the block, as ADR 005's rule
  has it for filter state.
- **`up()` re-attaches the top buffer's own storage, channel count and rate.** A
  processor that put another vec into the top buffer made the next `up()` write past
  its end.
  - `down()` refuses a top buffer whose storage or channels changed, and refuses a second
    call for one `up()`.
- **`new()` checks every allocation and the channel count.** A `max_block` past the
  2 GB allocation limit, or 2^62 channels (4 × channels wrapped to 0), crashed. Both now
  return 0.

## Amended in 2.8.1 (minimum-phase halfbands)

The "Not done" list above had "minimum-phase (IIR allpass) halfbands for near-zero
latency". 2.8.1 builds them, as an item of the 2.8.x live-path line.

### Decision

1. **`dhvani_oversampler_new_min_phase(factor, channels, max_block, quality)`** builds
   the same 2× / 4× chain from minimum-phase halfbands, with the same arguments,
   refusals and buffers as `new()`. `new()` is unchanged: an A/B against the 2.8.0 module,
   compiled beside it under other names, gave the same bits over 720 random blocks.
2. **The halfband is the polyphase elliptic IIR** (Valenzuela & Constantinides, 1983):
   - H(z) = (A0(z²) + z⁻¹ A1(z²)) / 2, where A0 and A1 are chains of first-order allpass
     sections (c + z⁻¹) / (1 + c z⁻¹) at the lower rate.
   - `dh_rsm_iir_halfband(a, t)` (in `src/resample_hq.cyr`) gives the order and the
     coefficients for a transition t and an attenuation of a dB, from the Jacobi theta
     series. Coefficient i goes to A0 for even i and to A1 for odd i.
   - The design is checked against an independent Python prototype of the same series,
     bit for bit (last-ULP differences at 150 dB). Its response, evaluated from the
     sections, meets a dB over the whole stopband, and the passband is flat to about
     1e-13.
3. **The same spec, from the same transitions:** P to (2 − P) of the base Nyquist for the
   outer stage, P to (4 − P) for the inner, designed 20 dB beyond A.
   - That needs 5 / 10 / 14 sections for the outer stage (DRAFT / GOOD / BEST) and
     3 / 4 / 6 for the inner. The FIR halfbands need 14 / 40 / 100 taps a side.
4. **The stages.**
   - **Up:** y[2m] = A0(x)[m] and y[2m + 1] = A1(x)[m].
   - **Down:** y[m] = (A0(x[2m + 1]) + A1(x[2m])) / 2.
   - Each section keeps its last input and output per channel. A non-finite one is
     cleared at the end of its block (ADR 005). 4× needs no top-rate pad.
5. **The delay depends on frequency.**
   - At 0 Hz it is 2τ0 − ½ base frames at 2× and 2τ0₁ + τ0₂ − ¾ at 4×, where τ0 is the A0
     branch's delay, Σ (1 − c) / (1 + c) over its sections. `dc_delay()` returns it as an
     f64, and `latency_frames()` reports it rounded.
   - It rises toward the passband edge, which is the phase distortion the mode trades for
     latency.

### Measured (`tests/oversample.tcyr`, +36 assertions)

| | linear phase (`new`) | minimum phase (`new_min_phase`) |
|---|---:|---:|
| latency, 2× DRAFT / GOOD / BEST | 27 / 79 / 199 frames | 2 / 4 / 5 frames |
| latency, 4× DRAFT / GOOD / BEST | — / 87 / — | 3 / 5 / 7 frames |
| clipped 9 kHz tone, 17.1 kHz alias, 2× GOOD | −155 dB | −146 dB |
| the same at 2× DRAFT / BEST | | −98 / −157 dB |
| group delay at P of the Nyquist, 2× GOOD | 79 frames | 20.7 frames |

- **The passband is flat** to about 1e-8 dB, which is the measurement's floor.
- **At low frequencies the delay is `dc_delay()`:** a 50 Hz tone matches the input
  delayed by it, to −143 dB at GOOD.
- **Streaming and state:** blocks of any size give the same bits; stereo is each channel
  alone; a NaN reaches no later block; `reset()` gives a fresh chain; 0 bytes per block.
- **Mutation check:** 21 mutants, all caught. Five needed new tests:
  - the latency's rounding, which only 4× BEST (6.73) exercises;
  - two transitions changed, which gave filters that still met every spec, so the
    section counts are now pinned;
  - two changes in the series terms, now pinned by the golden coefficients.

### Cost

`BENCHMARKS.md`, 2.8.1: the IIR chain costs less than the FIR one at both factors.

## Amended in 2.8.2 (graph nodes)

ADR 019 has the detail.
- **`dhvani_oversampler_graph_node(os, fp, state)`** runs each block through the
  oversampler with fp(state, top) in the middle, as `dhvani_oversampler_process()` does.
  Its latency is the chain's `latency_frames()`, linear or minimum phase.
- **`dhvani_saturator_graph_node(sat)`** is the saturator alone, latency 0. At the base
  rate it aliases, so the usual form is the saturator inside the oversampler node.
- Both are checked against the processors run directly, bit for bit: 2× and 4×, linear
  and minimum phase, with a saturator inside. Through the 2× linear chain an impulse comes
  out 79 frames late, the latency the node reports.

## Amended in 2.8.3 (the 2.8.x close-out sweep)

- **A buffer rate above 768 kHz is refused.** `up()` returns 0 and `process()` −1, with
  the buffer and the state untouched. factor × rate used to wrap: a 2^62 Hz buffer handed
  the stage a top rate of 0 at 4× and INT64_MIN at 2× (ADR 005). Since 2.6.2.
- **A negative frames field** is refused the same way, as it has been since 2.6.2. The
  docs now say so. The multiband compressor reads one as 0 frames instead (2.6.3).
- **The minimum-phase latency is the DC delay rounded,** as item 7 says. An impulse peaks
  one frame after it at every factor and quality (2 / 4 / 5 frames reported at 2× DRAFT /
  GOOD / BEST, peaks at 3 / 5 / 6), because the chain's group delay rises above DC. The
  node's compensation is right for low frequencies.
- **The oversampler node counts the chain's latency, not the stage's** (ADR 019). The
  saturator and the limiter add none.
- **Checked clean by the sweep:**
  - the minimum-phase chain's NaN handling, reset, refusals, odd blocks and 0 bytes;
  - the linear chain, bit for bit against the 2.8.0 module over 12 configurations.
- **Tests:** `tests/oversample.tcyr` +11. The new refusals fail on the 2.8.2 sources;
  the negative-frames asserts pin the existing behaviour.
- **The minimum-phase chain reads a bad sample as 0** (replacing item 4 of the 2.8.1
  amendment, which cleared non-finite state at the end of a block).
  - Through 2.8.2 one NaN at frame 0 made all 512 frames of a block non-finite, and a
    finite burst near ±1e308 overflowed the sections.
  - Now, as in the low-latency resampler (ADR 017, 2.8.3), every IIR halfband stage reads
    a sample as 0 when it is not finite or its magnitude is at least 2^512 (1.3e154): one
    integer test on the exponent field at the stage's entry. That covers the up stages
    and the down stages, including what the stage in the middle leaves at the top rate.
  - ADR 017 gives the bound. The state and the output are always finite, and a NaN, an
    Inf or a burst gives exactly the output of a 0 there.
  - The end-of-block scrub is gone, and every real sample keeps its bits: 18 hashed
    configurations match 2.8.2.
  - **Cost** (`BENCHMARKS.md`, 2.8.3): +2.6% at 2× and +4.4% at 4×, for the screens on the
    input and on the top-rate block. A first per-branch scheme cost up to 12.5%.
  - Tests: `tests/oversample.tcyr` +5 this round:
    - NaN and ±Inf at the start, middle and end of a block, at 2× and 4× and every
      quality, at the input and at the top rate;
    - bursts at ±1e308 and ±DBL_MAX;
    - the threshold.

    Each equals a 0 there, bit for bit. All 7 oversampler mutants are caught.

