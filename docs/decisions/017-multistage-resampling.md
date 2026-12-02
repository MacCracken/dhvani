# ADR 017: Large-ratio resampling is planned as halfband stages plus one fractional stage, to a stated spec

## Status
**Accepted** (2026-12-01, 2.6.1). This is the second item of the 2.6.x "Formats and sample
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

Both behaviours are rust-old's, so `dhvani_resample_sinc` keeps them (parity).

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
   48 kHz, since 48000 / 44100 is inexact. The multistage path gives 48000.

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
- **Next:** 2.6.2's oversampling wrapper needs streaming ×2 / ÷2 halfband stages, which
  this module designs (`dh_rsm_halfband`). Only the offline form exists here.
- **Not done, demand-gated:**
  - a streaming, stateful resampler for live rate conversion;
  - minimum-phase or intermediate-phase designs (lower latency, at the cost of a
    non-linear phase).

## Amended in 2.6.3 (the 2.6.x close-out sweep)

- **The last doubling writes only the frames kept.** It wrote all 2n frames and then
  copied the nout it kept. For a non-power-of-two channel count, 2n × channels could pass
  the vec cap while nout × channels did not; `dh_vec_zeros` then gave an empty vec, and
  the stage wrote past it (58 s of 5.1 at 44.1 → 768 kHz). Now:
  - the last stage asks for exactly nout frames, which also drops the copy;
  - every stage checks its allocation and returns 0 on failure.
