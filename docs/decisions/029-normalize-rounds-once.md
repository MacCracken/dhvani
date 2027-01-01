# ADR 029: `normalize` rounds once

## Status
**Accepted** (2027-01-01, 2.12.11; the maintainer, as gap G15 of salai's port)

## Context

`dhvani_dsp_normalize` scales a buffer so that its peak is the target. Like the oracle it worked out the gain, `target / peak`, and
multiplied each sample by it. That rounds twice, and the peak could miss the target by a unit in the last place. salai holds every
value to one unit of the exact result, found 71 of 4,000 samples outside, and carried a loop of its own in place of this function.

Of 27,000 samples in 3,000 buffers, from 2^-630 to 2^400, held against fractions:

| | 2.12.10 | 2.12.11 |
|---|---:|---:|
| not the f64 nearest to `sample * target / peak` | 6,706 | 0 |
| off by a unit in the last place or more | 707 | 0 |
| peaks that are not the target | 406 of 3,000 | 0 |

## Decision

- **The quotient is kept in two f64s**, `h = target / peak` and `l`, what its rounding left out: `-fma(h, peak, -target) / peak`.
- **Each sample is `fma(x, h, x * l)`**, rounded once: off by less than 2^-50 of a unit more than half a unit. The peak comes out as the
  target, to the last bit.
- **`f64_fma` is the stdlib's** (cyrius 6.7.23): the instruction where the processor has it, whole numbers where not, and the same
  bits everywhere. `src/simd.cyr` includes `lib/math.cyr` for it, so `dist/dhvani.deps` and `dist/dhvani-core.deps` name one leaf more.
- **What it leaves alone stays as it is** (ADR 005): a buffer with a peak of 0, or with no finite gain to the target.
- **`dhvani_ops_normalize_to_lufs` stays too.** Its gain is a power of ten of a measured loudness, which is no quotient to keep.

## Consequences

- **Positive:** a normalized buffer has exactly the peak that was asked for, so a test for it needs no tolerance.
- **Negative:** it takes 17 ns a sample in place of 4, on a busy host: 1.7 ms for a second of stereo at 48 kHz, in an offline call. On an
  x86_64 processor without FMA3 it takes longer.
- **Negative:** samples move by a unit in the last place against 2.12.10 and the oracle, a quarter of them here. The oracle works in f32s, and its
  comparison has a tolerance far above that.
- **Neutral:** a NaN in the buffer stays a NaN, and its bits become the stdlib's.

## Alternatives considered

- **Setting the peak to the target after the multiplication.** The other samples would still be rounded twice, and a second sample with
  the same peak would have to be found too.
- **Dekker's splitting in place of the fused multiply-add.** It was tried: 27 ns a sample, and results below 2^-960 need a case of their own.
