# A streaming resampler can't begin in the middle of its input

**Status:** repaired in 2.12.9, 2026-12-31 (see *Repaired* at the end).
**Placement:** 2.12.9, `src/resample_rt.cyr`, beside `dhvani_resampler_reset`.
**Discovered:** 2026-12-31, in the audit of kiran before 2.0.0.
**Severity:** Low: there is a way around it.
**Affects:** dhvani 2.12.8.
**Needed by:** kiran, which brings a sound to the engine's rate page by page, each when somebody first hears it, and in any order: a loop that is slowed down reads its last frame before its second, and a second listener may be far ahead.

## Summary

`dhvani_resampler_reset` goes back to frame 0. From another frame on, the output has the same bits as in one run only where that frame has a whole number in both rates, which for 44,099 and 48,000 Hz is once in a second. So whoever wants a piece from the middle has to work out all before it.

The resampler counts its frames from the beginning of the stream, though, and an output frame only depends on the few input frames around it. It is enough to tell it how far it is.

## What kiran does

`_kiran_rate_seek` in `src/mix.cyr` sets the private counters: `DhResampler_set_in_total`, the base of each stage's FIFO and its `j`, and the base of the output. `tests/audio/rates.tcyr` holds it to the bits of a whole run, for 16 pairs of rates and pages in any order.

## What would do

`dhvani_resampler_seek(self, frame)`: go on as if all input before `frame` had been pushed and pulled, and return the number of the first output frame that only depends on input from there on.

## Repaired

In **2.12.9**, as proposed ([ADR 017](../../decisions/017-multistage-resampling.md), amended): `dhvani_resampler_seek(self, frame)`. What it
gives from there has the bits of one whole run, for any rates and seeks in any order, also backwards and past the end.

**For kiran:** `_kiran_rate_seek` can go. Both set the same positions in 99,890 seeks over 20 pairs of rates. Three things differ:

- It returns an error, below 0, for a frame below 0 or past the instance's limit, and for any but 0 on a low-latency resampler,
  whose filters remember all their input. kiran makes none of those.
- `dhvani_resampler_frames_out` counts the frames in front too, so `dhvani_resampler_process` keeps to its schedule after it.
- It is right past output frame 2^33, where the stand-in's search ends.

One seek is enough for a page that begins with output frame j: to floor(j * src / target) - `dhvani_resampler_latency_frames`, or 0. It
returns j at the most.
