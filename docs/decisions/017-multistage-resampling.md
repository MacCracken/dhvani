# ADR 017: Large-ratio resampling is planned as halfband stages plus one fractional stage, to a stated spec

## Status
**Accepted** (2026-12-01, 2.6.1). **Amended in 2.8.0:** the plan streamed, `DhResampler`. **Amended in 2.8.1:** a
low-latency plan, IIR halfbands around a short fractional stage. This is the second item of the 2.6.x "Formats and sample
rates" line (`roadmap.md`): validated 44.1 kHz ↔ 768 kHz paths, and multi-stage
resampling for large ratios. rust-old has no multi-stage resampler, so there is no
oracle. The references are standard multirate design:
- halfband decimation and interpolation;
- the Kaiser window and its length and β estimates;
- polyphase interpolation of a windowed-sinc kernel.

The checks are measurements against the spec this ADR states.

## Context

dhvani's `dhvani_resample_sinc` is the port of rust-old's resampler: one stage, a
Blackman-Harris windowed sinc of 4 / 16 / 64 points (DRAFT / GOOD / BEST), widened by
1/ratio when downsampling. Measured at the ends of the supported range, before 2.6.1:

| conversion | GOOD | BEST |
|------------|-----:|-----:|
| 768 → 44.1 kHz, alias of a 30 kHz tone | −31.5 dB | −63.2 dB |
| 768 → 44.1 kHz, gain at 21 kHz | −1.2 dB | |
| 44.1 → 768 kHz, image of a 20 kHz tone (at 24.1 kHz) | −12.0 dB | −56.3 dB |

Two things limit it:
- **The window does not match the kernel when downsampling.** The kernel's argument is
  scaled by the ratio into output-rate units, but the window is sized in source samples.
  At 768 → 44.1 kHz the window covers only its flat middle (t from 0.47 to 0.53), so the
  kernel is close to a truncated sinc.
- **The cost grows with the ratio.** Every output frame evaluates its whole kernel with
  one sin and three cos per tap: 281 taps at GOOD for 768 → 44.1 kHz, 1,117 at BEST.

Both behaviours are rust-old's, so `dhvani_resample_sinc` keeps them (parity). *The window
was fixed in 2.6.3 (ADR 005).*

## Decision

1. **A new function, `dhvani_resample_multistage(buf, target_rate, quality)`.** It has
   `dhvani_resample_sinc`'s contract:
   - the same refusals (rates outside 1 .. 768 kHz, no channels, a short vec);
   - same rate gives a clone, and no frames gives silence;
   - output frame j is source time j / target, and the result is a new buffer.

   The oracle path is unchanged.
2. **The plan.** At most one fractional stage, whose ratio stays in (1/2, 2), plus k
   halfband stages, each halving or doubling the rate.
   - **Down:** halve while the rate stays at or above the target, then the fractional
     stage, so it runs at the lowest rates. 768 → 44.1 kHz is 768 → 384 → 192 → 96 →
     48 → 44.1.
   - **Up:** the fractional stage first, to target / 2^k, then k doublings. 44.1 → 768 kHz
     is 44.1 → 48 → 96 → … → 768.
   - **An exact power of two** has no fractional stage, and doubling keeps every source
     sample: y[2^k j] = x[j] exactly.
   - `dhvani_resample_hq_stages(src, target)` reports k.
3. **A spec per quality, stated and tested.** Aliases, images and passband error must
   all be at least A dB down, with the response flat to P of the lower Nyquist:

   | quality | A | P |
   |---------|--:|--:|
   | DRAFT | 60 dB | 0.80 |
   | GOOD | 100 dB | 0.90 |
   | BEST | 130 dB | 0.95 |

   The stopband starts at the lower Nyquist, so nothing above it aliases (down) or
   images (up) by more than the spec. Between P and the Nyquist is the transition band,
   which the spec does not cover.
4. **Every stage is a Kaiser-windowed linear-phase FIR**, designed A + 20 dB deep.
   - The length comes from Kaiser's estimate, (A − 7.95) / (2.285 · 2π · Δf), and
     β = 0.1102 (A − 8.7).
   - **Why 20 dB beyond the spec.** Passband ripple adds deterministically across
     stages: up to 6 between 768 and 22.05 kHz. With a 10 dB margin, BEST's error at
     20.5 kHz was −125.6 dB, against a spec of 130.
   - **A halfband stage protects only the final passband.** Its transition runs from
     the final passband edge f_p to (its lower rate − f_p). So the early stages, at high
     rates, are short: 768 → 384 kHz needs 5 non-zero taps a side at GOOD (offsets 1, 3,
     5, 7, 9).
   - **Halfband taps** at even offsets are exactly 0, the centre is exactly 1/2, and the
     odd taps are scaled so the filter sums to 1.
5. **The fractional stage is a polyphase sinc over a kernel table.**
   - **Positions are exact.** The stage's ratio is reduced to p / q in integers, and
     output frame j sits at source position j·q / p, tracked as an integer over p, so
     nothing drifts over a long buffer.
   - **When p ≤ 2048**, which covers every pair of standard rates (44.1 ↔ 48 kHz is
     147 / 160), the table holds every phase exactly.
   - **Otherwise** (44.1 → 44.101 kHz, say) it holds 2048 points per source sample, and
     weights are interpolated linearly. That stays below the BEST spec: −139.8 dB
     measured. At 1024 points it was −128 dB, which failed BEST.
6. **Every stage is linear and time-invariant.** The signal is taken as silent outside
   the buffer, and no per-frame normalization reshapes the edges, unlike
   `dhvani_resample_sinc`. Shifting the input by one phase period shifts the output
   exactly, bit for bit.
7. **The length is ceil(frames · target / source), in integers.** The oracle path's
   `ceil(frames × (target / source))` in f64 gives 48001 frames for one second of 44.1 →
   48 kHz, since 48000 / 44100 is inexact. The multistage path gives 48000. *Since 2.6.3 the
   oracle path does too (ADR 005).*

## Verification

`tests/resample_hq.tcyr` measures the spec on tones. A passband tone must come out as the
same tone at the new rate, so the rms of (output − ideal sine) is the whole error. A
stopband tone must come out A dB down. It covers:
- 768 ↔ 44.1 kHz at all three qualities;
- 48 ↔ 44.1 and 8 ↔ 44.1 kHz;
- 44.1 → 44.101 kHz, the interpolated table;
- 96 ↔ 768 kHz, exact powers of two;
- 705.6 → 22.05 kHz, five halvings.

**Mutation check:** 34 mutants. Three survived the first pass and are caught by tests
added for them:
- **The fractional stage's last tap dropped.** It is about 10⁻⁷, inside the spec. The
  response to an impulse that an output frame lands on exactly must mirror bit for bit,
  and dropping the tap breaks that.
- **The Kaiser window's |x| > 1 guard removed.** Its NaN entries are only read near the
  start of the 44.1 → 44.101 kHz output, which the spec tests exclude. Every sample of the
  whole output must be finite.

The one that remains is equivalent: the halving stage's `lo >= 0` against `lo > 0`, where
`lo = 2j − (2t + 1)` is always odd and never 0.

## The rest of the range

`tests/high_rate.tcyr` pins the rate-dependent core across 44.1 – 768 kHz:
- **EBU R128 loudness** of a −20 dBFS 997 Hz sine reads the same, within 0.01 LU, at
  44.1, 48, 96, 192, 384, 705.6 and 768 kHz. Its K-weighting is two biquads designed at
  the buffer's rate.
- **At 768 kHz the filters match their designs:**
  - a 38 Hz Q 0.5 biquad high-pass is −6.02 dB at its corner and flat at 1 kHz;
  - a 1 kHz low-pass is −3.01 dB at its corner and −40 dB a decade up;
  - the SVF agrees with the biquad.

  A 38 Hz corner at 768 kHz is 5·10⁻⁵ of the rate, and f64 coefficients carry it.

## Consequences

- **Cost** (`BENCHMARKS.md`, 2.6.1): 1 s of mono at 768 → 44.1 kHz, GOOD, takes 125–132 ms
  against 2.49–2.94 s on the single-stage sinc path, about 20× less. 1 s of stereo at
  44.1 → 48 kHz takes 98–121 ms against the sinc path's 162–267 ms, while meeting a
  100 dB spec. Measured at a load average near 7, so these are ranges over three runs.
- **Found in passing, not changed** (oracle parity; each would be its own ADR 005
  divergence):
  - `dhvani_resample_sinc`'s window mismatch when downsampling;
  - its f64 output length.

  *Both fixed in 2.6.3 (ADR 005).*
- **Next:** 2.6.2's oversampling wrapper needs streaming ×2 / ÷2 halfband stages, which
  this module designs (`dh_rsm_halfband`). Only the offline form exists here.
- **Not done, demand-gated:**
  - a streaming, stateful resampler for live rate conversion; *done in 2.8.0, see below;*
  - minimum-phase or intermediate-phase designs (lower latency, at the cost of a
    non-linear phase); *done in 2.8.1.*

## Amended in 2.6.3 (the 2.6.x close-out sweep)

- **The last doubling writes only the frames kept.** It wrote all 2n frames and then
  copied the nout it kept. For a non-power-of-two channel count, 2n × channels could pass
  the vec cap while nout × channels did not; `dh_vec_zeros` then gave an empty vec, and
  the stage wrote past it (58 s of 5.1 at 44.1 → 768 kHz). Now:
  - the last stage asks for exactly nout frames, which also drops the copy;
  - every stage checks its allocation and returns 0 on failure.
- **The two items "Found in passing" listed are fixed,** in `dhvani_resample_sinc` itself:
  its window when downsampling, and its output length (ADR 005, "Added in 2.6.3").

## Amended in 2.8.0 (the streaming resampler)

The "Not done" list above had "a streaming, stateful resampler for live rate conversion".
2.8.0 builds it, as the first item of the 2.8.x live-path line (`roadmap.md`), in
`src/resample_rt.cyr`.

### Decision

1. **`DhResampler` streams the offline plan.** `dhvani_resampler_new(src, target,
   channels, quality, max_block)` builds the same stages as `dhvani_resample_multistage`:
   - **one plan for both paths.** `dh_rsm_plan` now builds every stage's filter (the
     halfband taps, the fractional stage's p / q and kernel table), and both paths run it.
     The offline path was checked bit for bit against its 2.7.2 form over 700 random
     calls: rate pairs of every plan shape, 1–3 channels, lengths 0–1200, the three
     qualities, NaN / Inf / −0 samples;
   - **the per-frame arithmetic is written again, frame by frame**, so the offline stage
     functions stay an independent oracle. Each stage has a FIFO of its input, indexed by
     absolute frame number. A stage computes output frame j once every input frame j
     reads has arrived. It uses the offline stage's loop for that frame (the interior
     loop where every tap is inside the input, the edge loop otherwise) and sums in the
     same order.
2. **`finish()` reproduces the offline ends.** It gives each stage the input and output
   lengths the offline path gives it:
   - a halving's input n gives ceil(n / 2);
   - the fractional stage gives the final ceil(N · target / source) going down, or
     ceil(that / 2^k) going up;
   - a doubling gives 2n, and the last one stops at the final length.

   Frames past a stage's input length read as silence, as offline.
   - **So the whole stream is the offline output, bit for bit,** for any push and pull
     block sizes. Before `finish()` no stage can compute a frame past those lengths: each
     waits for its last tap, which lies past the frame's own position.
3. **Output frame 0 is input frame 0; the price is lookahead.**
   - `latency_frames()`: output frame j is ready once the input reaches frame
     floor(j · source / target) + latency. It is composed stage by stage from each
     stage's furthest tap: 2·nt − 1 input frames for a halving, nt − ½ for a doubling, and
     the half-length floor(hl · p) / p for the fractional stage, each scaled to source
     frames. 85 frames at 48 → 44.1 kHz
     GOOD, 1,827 at 768 → 44.1 kHz.
   - `prime()` instead puts `delay_frames()` = ceil((latency + 1) · target / source)
     frames of silence in front of the output. After N frames in, ceil(N · target /
     source) frames can then always be pulled in all. So `process(in, out)` writes
     exactly `output_frames(n)` = ceil((N + n) · target / source) − ceil(N · target /
     source) frames per block: 480 for every 441 at 44.1 → 48 kHz.
   - **The primed output is a pure delay of the offline output.** The silence is
     emitted, not computed, so it needs no alignment of the delay to the plan's phase
     period. That period is 44,100 source frames at 44.1 → 44.101 kHz.
4. **Memory is fixed in `new()`.** Each stage's FIFO holds twice its taps' span plus one
   max_block's worth at its rate; the output FIFO holds two blocks' worth.
   - A push is taken in part only when the output, waiting for a pull, backs the stages
     up. A max_block push after a full pull is always taken whole.
   - push, pull, process, prime, finish and reset allocate nothing.
5. **The same rate has no stages:** the input passes through, with latency 0 and delay 0.
6. **No non-finite scrubbing.** Every stage is an FIR, so a NaN or Inf sample reaches the
   output frames whose taps cover it and nothing later. That matches the offline path,
   and ADR 005's persistence rule holds without a guard.

### Verification

`tests/resample_rt.tcyr`, 65 assertions:
- **Equality with offline.** Every plan shape streamed and compared with
  `dhvani_resample_multistage` bit for bit, unprimed and primed (then after the delay's
  silence). The cases:
  - one fractional stage each way;
  - halvings and doublings with and without one;
  - exact powers of two;
  - the interpolated table (44.1 → 44.101 kHz);
  - the same rate.

  They run at all three qualities, with 1–3 channels and lengths 0–20,001, the odd
  lengths included. They have NaN / −Inf / −0 samples, pushes of 1 frame up, and pulls
  of any size.

  A scratch run of 240 random streams, at rate pairs up to 64× apart, also matched bit
  for bit.
- **The schedule.** `process()` writes exactly `output_frames(n)` frames per block,
  however large `out` is, and the concatenated output is the delayed offline output.
- **The latency bound**, checked one input frame at a time.
- **Blocks.** max_block pushes are taken whole after a pull, and an unpulled stream backs
  up.
- **0 bytes per call, arguments, `reset()`.**

**Mutation check:** 28 mutants.
- 24 were caught on the first pass.
- Two were caught by tests added for them:
  - `finish()`'s halving length taken as floor(n / 2): every down-path test length had
    stayed even through every halving;
  - `process()` pulling one frame past the schedule: every test sized `out` to exactly
    the schedule.
- One was redundant and is gone: chunking pushes by max_block inside `push`, which the
  FIFO's room already does.
- One is equivalent: the FIFO drop's clamp to the frames stored. No stage asks to drop
  past them, and the clamp stays as a guard.

### Cost

`BENCHMARKS.md`, 2.8.0, at a load average of 4–6:
- One second of stereo at 44.1 → 48 kHz GOOD, as 86 blocks of 512, takes 79–81 ms. The
  offline call takes 98–103 ms in the same run: no output-long buffers to allocate and
  fill.
- One 512-frame stereo block takes 0.91 ms, 8% of the 11.6 ms it carries.
- One 4,096-frame mono block at 768 → 44.1 kHz takes 0.63 ms, 12% of real time.

## Amended in 2.8.1 (the low-latency plan)

The roadmap's 2.8.1 asked for "a minimum-phase design for 2.8.0's resampler".

**What sets the linear-phase plan's latency.**
- The fractional stage band-limits at the lowest rate with a long Kaiser kernel: 78
  source samples a side at GOOD.
- The FIR halfbands add their half-lengths.
- So it looks 85 frames ahead at 48 → 44.1 kHz GOOD, and 1,827 source frames at
  768 → 44.1 kHz.

### What was tried first: a minimum-phase fractional kernel (dropped)

- **The method:** the kernel's minimum-phase form, from its real cepstrum. It was
  designed at 64 points per sample, with log|H| floored 10 dB above the stopband and 16×
  zero padding, then Lagrange-interpolated onto the table.
- **The kernel itself was right.** It matched a numpy prototype to 1.6e-11, peaked 3–8
  samples in, and its stopband held within 1–3 dB of the linear design.
- **The resampler fell short anyway:** about −53 / −93 / −122 dB against 60 / 100 /
  130, at every frequency.
  - The floor that keeps the cepstrum well-conditioned leaves a flat plateau 110 dB down,
    all the way to 32 cycles per sample.
  - A polyphase resampler folds every integer-frequency component of its kernel onto
    DC. 31 copies of the plateau summed: the polyphase branches' DC gains spread by
    2.4e-4 (−72 dB).
  - With the floor lowered instead, the design was erratic. BEST sat on an f64 floor of
    about −131 dB, whatever the design margin.
  - Before this was understood, BEST was going to be stated at 120 dB (a user decision).
    The plan below meets 130, so that compromise is not needed.

### Decision

1. **`dh_rsm_plan_mp` moves all the band-limiting to minimum-phase IIR halfbands** (ADR
   018's design, `dh_rsm_iir_halfband`). The fractional stage runs between two
   oversampled rates, where its transition is wide and its linear-phase kernel short.
   - **Down:** a doubling first when src < 2·target, else halvings while the rate stays
     ≥ 4·target. Then the fractional stage to 2·target (none if already there), then one
     halving. 48 → 44.1 kHz is 48 → 96 → 88.2 → 44.1.
   - **Up:** a doubling of the source. Then the fractional stage to 2·target and a halving
     when target < 2·src; otherwise to target / 2^m in [2·src, 4·src), then m doublings.
     44.1 → 768 kHz is 44.1 → 88.2 → 96 → 192 → 384 → 768.
   - **An exact power of two** is halvings or doublings only.
   - **Every stage protects the final passband [0, fp]**, fp = P × the lower Nyquist.
     A halfband between rates hi and lo has its transition from fp to lo − fp. The
     fractional kernel cuts at the lower of its two rates' Nyquist, with its transition
     from fp to (that rate − fp): 8 taps a side at GOOD for 96 → 88.2 kHz.
2. **The spec is the oversampler's** (ADR 018): the passband flat to A dB, and every alias
   or image that folds into it at least A dB down, with A = 60 / 100 / 130.
   - Unlike the linear-phase plan's stopband, which starts at the lower Nyquist, a
     halfband lets through what lands in the transition band, between P and (2 − P) of the
     lower Nyquist. Input between 22.05 and 24 kHz at 48 → 44.1 kHz folds there.
   - That is the price of the minimum-phase halfband, which is symmetric about a quarter
     of its rate.
3. **Stage lengths, in general form:** each stage's natural length, the last cut to
   ceil(frames · target / source).
   - A halving gives ceil(n / 2), a doubling 2n, the fractional stage ceil(n · p / q).
   - These are the linear plan's lengths, so `finish()` now uses this one rule for both
     plans. The linear suite, offline equality included, is unchanged.
4. **Bad samples.** A non-finite sample entering an IIR stage is read as 0, so a NaN or
   Inf cannot persist in the recursion (ADR 005). The rule is per sample, so the offline
   and streaming paths keep the same bits. The fractional stage passes one only to the
   frames its taps cover.
5. **The API.**
   - Offline: `dhvani_resample_multistage_min_phase(buf, target, quality)`, the
     streaming form's oracle.
   - Streaming: `dhvani_resampler_new_min_phase(...)`, with `is_min_phase()` and
     `dc_delay()`, the signal's delay at 0 Hz in output frames: the IIR stages' sum.
   - **The streaming stages.**
     - An IIR halving reads frames 2j and 2j + 1.
     - An IIR doubling runs both branches on an even frame and keeps the odd output for
       the next frame, so each input passes through the recursion once, in order.
     - Before `finish()`, an odd doubling frame also waits for the next input. That keeps
       every frame made before the end inside the signal. In the current plans the
       fractional stage's lookahead already does this (the mutation check finds the wait
       equivalent). It stays as a guard for a predecessor with no lookahead.

### Measured

| conversion, GOOD | linear lookahead | low-latency lookahead | delay at 0 Hz |
|---|---:|---:|---:|
| 48 → 44.1 kHz | 85 frames | 5 frames | 3.7 output frames |
| 44.1 → 48 kHz | 79 | 5 | 4.1 |
| 768 → 44.1 kHz | 1,827 | 78 | 2.4 |
| 96 → 48 kHz | 79 | 1 | 1.8 |
| 48 → 44.1 kHz BEST | 216 | 7 | 4.7 |

- **`tests/resample_mp.tcyr`** (45 assertions) measures the spec on tones.
  - **Passband tones** fit a sinusoid by least squares (the phase is the plan's) and take
    the larger of the residual and the amplitude error:
    - GOOD −118 to −125 dB;
    - BEST −145 to −151;
    - DRAFT −80.
  - **Stop tones** take the largest component in [0, fp] of a 65,536-point Kaiser-β-20
    spectrum:
    - GOOD −123 to −140 dB;
    - BEST −152 to −165;
    - DRAFT −87.
  - It also checks the plan shapes, the DC delay against a 100 Hz tone (−100 dB), NaN
    and Inf read as 0, and the lengths.
- **`tests/resample_rt.tcyr`** (+28) streams every shape against the offline path bit for
  bit, unprimed and primed. It checks:
  - lengths 0–20,001, 999–1,009 included;
  - 1-frame pushes;
  - the schedule;
  - the latency bound, the exact lookahead and the DC delay;
  - 0 bytes per call;
  - reset after a NaN.

  A scratch run of 120 random streams also matched.
- **Mutation check:** 21 mutants. 20 are caught, 6 of them by tests added for them:
  - the 2× shapes;
  - the stored length;
  - the exact lookahead and DC delay;
  - doubling-heavy lengths.

  The odd-frame wait above is the equivalent one.

## Amended in 2.8.3 (the 2.8.x close-out sweep)

Each fix has a regression test that fails on the 2.8.2 sources.

### The spec's wording (item 3)

"Nothing above [the lower Nyquist] aliases (down) or images (up) by more than the spec"
overstates it.
- A tone in the transition band, or one that lands in it, can fold through a halfband's
  own transition:
  - a 27 kHz tone aliases to 21 kHz at −63 dB (192 → 44.1 kHz GOOD);
  - a 21.5 kHz tone images to 26.5 kHz at −70 dB (44.1 → 96 kHz GOOD).
- What holds: a tone above the lower Nyquist reaches the passband at least A dB down,
  and a passband tone's images are A dB down wherever they land. Measured: −174 dB and
  −151 dB at those two conversions.

`resample_hq.cyr`'s header says this now.

### The low-latency plan (2.8.1)

- **The halfband design gave NaN near half the rate.**
  - The nome took 1 − kk, where kk = (1 − k²)^¼, and that lost its digits as k → 0, at a
    transition approaching half the rate.
  - From about k = 1e−8 the coefficient was NaN. Nearer 1e−6 it was 0 or wrong.
  - It is reachable between a high rate and one under about 300 Hz:
    - 768 kHz → 1 Hz came out silent;
    - 50 Hz → 768 kHz came out half NaN, with `dc_delay()` NaN;
    - 768 kHz → 80 Hz BEST aliased at −84 dB.
  - Below k = 1e−3, 1 − kk is now k² / ((1 + kk)(1 + kk²)), which has no cancellation.
  - At or above 1e−3 the operations are unchanged, so those coefficients keep their bits.
    That covers every oversampler design (k ≥ 0.1) and 635 of the 675 plans between the
    15 standard rates. The other 40 change in the last bits.
  - Every transition to within 3e−8 of half the rate now meets its depth. No plan comes
    nearer than 1e−6.
  - A plan with a non-finite coefficient is refused (`new_min_phase()` returns 0), rather
    than built.
- **An overflowed section kept its NaN.** A finite sample near ±1e308 could drive an
  allpass section to Inf, and the NaN then stayed in the recursion for the rest of the
  stream (item 4 of the 2.8.1 amendment said it could not). A halving's sum could
  overflow too.
  - Now every IIR halfband stage reads a sample as 0 when it is not finite or its
    magnitude is at least 2^512 (1.3e154): one integer test on the exponent field at the
    stage's entry.
  - 2^512 is far beyond any real signal, so every real sample keeps its bits.
  - Below it no section can overflow. A first-order allpass section's l1 gain is 1 + 2|c|,
    at most (1 + |c|)/(1 − |c|). The largest |c| any design reaches is 0.979 (BEST,
    t = 0.025), and the deepest branch has 7 sections. So a branch's gain is under
    94.2^7, about 2^46 (2^7.3 exactly), and every value a section forms, and a halving's
    sum, stays under 2^560.
  - So the state and the output are always finite with no test inside the recursion. A
    NaN, an Inf or a burst near 1e308 gives exactly the output of 0s there (ADR 005).
  - The rule is one test a sample, shared by the offline and streaming paths. A first
    2.8.3 scheme tested every branch output and cleared the state per sample. It was
    correct, but it cost up to 12% on the oversampler bench; the bound makes it
    unnecessary.
- **Refusals.** The low-latency path refuses, beyond the linear plan's refusals, any stage
  longer than a vec holds. Its stages run at up to twice the higher rate, so 48 → 44.1 kHz
  takes up to 2^27 / channels frames, against the linear plan's 2^28.
- **Figures corrected in `resample_mp.cyr`:**
  - the lookahead: for the linear plan, 85 frames at 48 → 44.1 kHz, 79 at 44.1 → 48 and
    1,827 at 768 → 44.1; for the low-latency one, 5 at 48 ↔ 44.1 kHz GOOD, 7 at 48 → 44.1
    BEST and 78 at 768 → 44.1;
  - the halfband's passband error: about half the square of its stopband level, 5e−9 at
    DRAFT, 5e−13 at GOOD and the f64 floor at BEST.

### The streaming resampler (2.8.0)

- **`process()` takes all of its input or none of it.**
  - With output left unpulled after `push()`, the output FIFO could fill before
    `process()` pulled. It then took part of its input, or none, and returned the frames
    written, so the caller could not tell input was lost.
  - Now it checks up front. Before `finish()` at most ceil(N · target / src) frames exist
    after N in, so the FIFO cannot hold more than that less what was pulled.
  - A block that could not be taken whole is refused with `DHVANI_ERR_LENGTH_MISMATCH`,
    and the resampler and `out` are left untouched. Pull the pending output, then call
    again. `process()` alone never meets this.
- **The stage FIFOs no longer hold the lookahead.**
  - Each holds twice its taps' span plus one max_block's worth at its rate, as item 4 of
    the 2.8.0 amendment said. They held the lookahead's worth too.
  - Only the output FIFO needs that, since `prime()`'s delay waits there.
  - 768 kHz → 1 Hz at max_block 1 takes 95 KB, not 784 MB. The output, the schedule and
    "a max_block push after a full pull is taken whole" are unchanged.
- **A refused `new()` keeps only its plan.** Every FIFO is sized and checked against a
  vec's capacity before any is allocated. 8 kHz → 768 kHz, stereo, max_block 2^20 used to
  leave 3.2 GB behind; it now uses 2 KB.
- **A frame limit replaces overflow.** Positions are absolute frame counts, and products
  such as N · target overflowed i64 after about 1.2e13 frames at 768 kHz.
  - `new()` now fixes a limit of (2^63 − 2^44) / m input frames, where m is the largest of
    the target rate and each fractional stage's (rate / src) · p. The 2^44 covers the
    rounding terms.
  - That is 181 days at 768 kHz, 138 years at 48 kHz, and 90 days for the low-latency
    767.999 → 768 kHz plan, whose fractional stage runs at doubled rates.
  - Past the limit, `push()` and `process()` refuse with `DHVANI_ERR_DSP` until `reset()`.
- **Tests:**
  - `tests/resample_rt.tcyr` +15:
    - all-or-nothing, including 60 random mixes of prime, push, pull and process,
      checked bit for bit against offline;
    - the refused build's memory, including a build whose only oversized FIFO is a later
      stage (low-latency 48 → 44.1 kHz at 5 million channels);
    - the FIFO sizes;
    - the frame limit, set up through the counters, and `output_frames()` refusing a
      negative count and one past the limit.
  - `tests/resample_mp.tcyr` +20:
    - the extreme pairs and the plan sweep;
    - bursts at ±1e308 and ±DBL_MAX, offline and streamed, each equal bit for bit to 0s
      there;
    - the threshold: 2^511.9 passes and scales exactly, 2^512 reads as 0;
    - the guard, white-box;
    - a bit pin of noise through three plans, which matches 2.8.2.
- **`output_frames()` refuses what `process()` would:** a negative count
  (`DHVANI_ERR_INVALID_PARAMETER`) or one past the frame limit (`DHVANI_ERR_DSP`). It no
  longer overflows on an absurd count.
  - `tests/resample_hq.tcyr` +3: the design near half the rate.

## Amended in 2.12.8 (a row of weights for each phase)

kiran found the streaming resampler at 81 % of the time that a film's sound took. The fractional stage walked over its taps for
each output frame, took the distance of each to the frame, and looked its weight up in the table.

- **A tap's weight depends on that distance alone,** and the distance on the frame's phase, j · q modulo p. So the weights come again
  every p frames, 160 of them from 44.1 to 48 kHz. `new()` now works out a row for each phase, and a frame is one sum of
  products for each channel. At the ends of the signal, where taps are missing, a frame takes the part of its row that is there.
- **Only where they fit:** up to 131,072 weights (1 MB) for a stage. From 44.1 to 48 kHz GOOD that is 200 KB. A ratio with more
  phases, 44,100 to 47,999, works its weights out for each frame as before.
- **The sums are the same operations in the same order,** so the output is still `dhvani_resample_multistage`'s to the last bit, and
  the same on x86_64, Windows and aarch64. `f64v_dot` would add up in another order, and with a fused operation on aarch64.
- **Four taps to a statement.** A sum that leaves its statement goes through memory on cyrius 6.7.24. Writing four in one gave a
  quarter to a half of the gain.
- **The offline resampler is as it was.** It works each weight out where it needs it, and is what the stream is checked against.

`tests/allocator.tcyr` compares both, over signals shorter than the kernel and longer, with one, two and three channels.

## Amended in 2.12.9 (a stream that begins anywhere)

kiran brings a sound to the engine's rate page by page, each when somebody first hears it, in any order
([issue](../development/issues/2026-12-31-a-resampler-that-begins-in-the-middle.md)). `reset()` goes back to frame 0 alone. kiran set the
private counters itself.

- **`dhvani_resampler_seek(self, frame)`** goes on as if all input before `frame` had been pushed and its output pulled. An output
  frame reads the input frames around it and nothing else, and every position is counted from the stream's start, so only
  the counts have to be set. No history has to be run through the filters first.
- **It returns the first output frame that only depends on input from `frame` on,** and so do all after it. Each stage has one, from its
  kernel's reach: (at + reach) / 2 for a halving, 2 (at + nt - 1) for a doubling, ((at - 1) p + hlp + 1) / q for the fractional
  stage, rounded up, with `at` the one of the stage before. At `frame` 0 that is frame 0: what lies in front of the stream is silence.
- **How far back a caller has to go** is what the stream looks ahead: for output frame j, to floor(j * src / target) less
  `latency_frames()`. The kernels are symmetric.
- **Not for the low-latency plan,** but for frame 0 and the same rate. Its halfbands are recursive, so each output frame depends on
  all input before it, and no such frame exists. It answers `DHVANI_ERR_INVALID_PARAMETER`. Running some input through first would
  come close, but not to the bit, and a caller who is content with that can do it with `reset()`.
- **`prime()` refuses after it,** as it does once output was pulled: its silence belongs in front of a stream.

`tests/resample_seek.tcyr` compares 477 seeks over 26 pairs of rates with the offline output, and far out, up to the instance's
limit, with the same frames near the start.
