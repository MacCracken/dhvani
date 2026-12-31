# The streaming resampler works out its weights anew for each frame

**Status:** repaired in 2.12.8, 2026-12-31 (see *Repaired* at the end).
**Placement:** 2.12.8.
**Discovered:** 2026-12-30, films in kiran (phase 7.4).
**Severity:** Low. It is right, and takes 7 % of a core for one stereo stream.
**Affects:** dhvani 2.12.5 (tag `2.12.5`), `dist/dhvani-core.cyr`, `dh_rsr_frac_frame`.
**Needed by:** kiran, for films whose sound has 44,100 frames a second. Nothing waits for it.

## Summary

A block of 1,024 frames of a film at 48,000 frames a second takes kiran 0.28 ms with everything. When the film has 44,100 the same block takes 1.7 ms, and up to 2.3. A game has 16 ms for all of a frame. `perf` finds 81 % of the time in `dh_rsr_frac_frame`, and some 6 % in the decoder. `BENCHMARKS.md` has the same cost under 2.8.0: 0.91 to 0.94 ms for 512 frames in stereo.

For each output frame it walks over the taps, takes the distance of each to the frame, and copies its weight out of the table. From 44,100 to 48,000 there are 160 such frames, and then the same weights come again.

`dhvani_resampler_new` for these two rates takes some 5 ms besides, once for each film.

## What would do

A row of weights for each of the `p` phases, made once by `dhvani_resampler_new`, where `p` is small enough. For 44,100 to 48,000 at `DH_RESAMPLE_GOOD` that is about 200 KB. Then a frame is one sum of products for each channel. This hasn't been tried, so how much it saves isn't known.

Two things have to stay as they are, as kiran builds on both:

- the output of the stream is that of `dhvani_resample_multistage` to the last bit;
- it is the same on x86_64 and aarch64. `f64v_dot` sums with a fused operation on the second (hisab's `src` says so), so it can't take the place of the scalar sum.

## Repaired

In **2.12.8**, as proposed ([ADR 017](../../decisions/017-multistage-resampling.md), amended). `dhvani_resampler_new` makes a row of
weights for each phase, where they are at most 1 MB. For 44,100 to 48,000 at `DH_RESAMPLE_GOOD` that is 200 KB. The sums were
shortened as well. A block of 1,024 frames in stereo takes 1.51 million cycles where it took 6.41, about 0.4 ms from 1.6.

Both conditions hold: the stream is `dhvani_resample_multistage`'s to the last bit, and the sums are scalar, so it is the same on
x86_64, Windows and aarch64.

`dhvani_resampler_new` itself takes no less: 11.6 million cycles, from 10.9. That is the table of the filter, a window
and a sine for each of its entries.
