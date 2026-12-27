# B-dsp: audit of the DSP group, dhvani 2.11.4

Files: oscillator, gain_smoother, envelope, lfo, automation, svf, biquad, dsp, compressor, limiter,
delay, reverb, eq, graphic_eq, deesser, multiband, convolution, noise_reduction, denoise, ambisonics.
Probes: `probes/b1.cyr` .. `b7.cyr` (outputs quoted below; saved in `b2-shapes.txt`, `b3.txt` .. `b7.txt`).
"rust-old: same" means the oracle has the same behaviour, so a fix is an ADR 005 row, not a parity repair.

Counts: 2 P-1, 15 P-2, 9 P-3.

---

## P-1

### B-1 (P-1) The noise reducer turns quiet noise into samples of ±40 to ±115 at both ends of the buffer
- **Where:** src/noise_reduction.cyr:190-196 (`if (f64_gt(ws, 0.0000000001) == 1) { store64(sd + ni, od / ws) }`), reached from `dhvani_noise_reducer_process` and `dhvani_noise_reduce`.
- **What:** the first and last hop of the buffer are covered by one Hann window only. There the window sum is w², as small as 1e-10, and the overlap-add holds r·w. Once a bin has been gated, r is no longer x·w, so the quotient is error / w, up to about 5e4 times the error.
- **Smallest input:** 48,000 samples of white noise at 0.05 peak, strength 0.3 (the documented typical range is 0.3–0.7). By reading, any buffer long enough for two STFT frames that has something to gate.
- **Expected:** output no louder than the input. **Actual** (b6 `nr`):
  ```
  noise 0.05, strength 0.3: peak in 0.0500 out 39.8374, rms in 0.02888 out 0.22593, samples over 2x the input peak: 70 (3 .. 47100)
  noise 0.05, strength 0.5: peak in 0.0500 out 59.7257, rms in 0.02888 out 0.36590, samples over 2x the input peak: 120 (3 .. 47100)
    samples 0..7: -0.023 -0.035 -0.021 18.076 -30.731 11.290 -21.221 -3.763
  noise 0.05, strength 0.7: peak in 0.0500 out 114.7088, ...
  0.5 tone + noise, strength 0.5: peak in 0.5499 out 54.4125, rms in 0.35446 out 0.49603, ...
  ```
  A pure tone (nothing gated) is clean. Per-block use puts the burst at every block edge.
- **rust-old:** same code and threshold. Not in any doc or test: the suite asserts only finiteness and rms > 0.
- **Repair:** run the STFT over the signal padded with one hop of zeros on each side, so every real sample has a window sum of at least about 0.5. Or keep the input where the sum is under, say, 0.1. Add a test that the output peak stays near the input's.
- **Siblings checked:** denoise.cyr is sound (sine window pair, sum exactly 1, streamed).

### B-2 (P-1) A delay under one sample reads the oldest sample in the ring, so it is a delay of the whole ring
- **Where:** src/delay.cyr:101 (`process_sample`), :155 (`process`), :121 (`read_interpolated`), :371 (`moddelay_process`).
- **What:** the read happens before the write, so slot `wp - 0` still holds the sample written `max` frames ago, not the current one.
- **Fixed delay.** Smallest input: `dhvani_delay_new(0, 100.0, 0, 1.0, 48000, 1)`. The impulse should come out where it went in, and `latency_frames()` says 0. b3:
  ```
  delay_ms 0.000000000    latency_frames() 0    impulse in at 10, out at 4810
  delay_ms 0.010000000    latency_frames() 0    impulse in at 10, out at 4810
  set_delay_ms(NaN): latency_frames() 0         impulse in at 10, out at 4810
  ```
  ADR 005 maps negative, NaN and -Inf times to "0 samples", so each of those becomes a full-length echo too.
- **Modulated delay.** rust-old's own flanger recipe (base 1 ms, depth 1 ms) sweeps to 0. On a ramp input, which shows the delay read directly (b7), the delay swings back up to the 3 ms ring length at the trough:
  ```
  frame 70900: delay read 126.219 ... frame 72000: delay read 144.000 ... frame 73100: delay read 126.219   (wanted: 0 .. 1)
  ```
  b3, 440 Hz sine at 0.5, against the interpolated input: `frames with a delay under 1 sample, of 95000 6249`, `max error, delay >= 1 0.000000000`, `delay < 1 0.844197519`. With base 1 / depth 3 it is 37,841 of 95,000 frames.
- **rust-old:** same. It contradicts the doc comments here ("sweeps the read point over base +- depth", "the current delay in frames").
- **Repair:** where the integer delay is 0, use the current input for the `pos0` term (and for `delayed` in the fixed delay). Everything at 1 sample or more keeps its bits. Needs an ADR 005 row.
- **Siblings checked:** reverb combs / allpasses (length >= 1, read-then-write is the intended full length); multiband's FIR delay line (a fixed length); denoiser ring. All sound.

---

## P-2

### B-3 (P-2) `dhvani_conv_process` allocates for the header's channel count before it looks at the frames: SIGSEGV on an empty buffer
- **Where:** src/convolution.cyr:421-430. `dhvani_conv_ensure_channels(self, ch)` runs before `frames` is clamped to the storage.
- **Smallest input, public constructors only:** `dhvani_conv_process(conv, dhvani_buffer_silence(1 << 40, 0, 48000))`, or `from_interleaved(vec_new(), 1 << 20, 48000)`. Both constructors accept 0 frames at any channel count.
- **Expected:** a no-op, as the 17 other process forms do. **Actual** (b2 `convhuge`, `convhuge2`): `silence(2^40 channels, 0 frames) handle nonzero 1`, then `Segmentation fault`, `[exit 139]`; the same for 2^20. A smaller count does not crash, but by the buffer sizes it keeps about 78 KB per claimed channel for good (IR of 2,000 at the default block).
- **Repair:** compute `frames` first and return when it is < 1, before `ensure_channels`.
- **Siblings checked:** all 18 process forms of the group through 11 hostile shapes (b2 `shapes`); only this one fails. See B-4 for a slow one.

### B-4 (P-2) `dhvani_noise_reducer_process` loops over the header's channel count with no frames to process
- **Where:** src/noise_reduction.cyr:237. `frames` is clamped to `slen / ch` (0 here), but the `while (c < ch)` loop still runs `ch` times.
- **Smallest input:** an 8-sample buffer whose header claims 4,096 frames and 2^k channels.
- **Actual** (b4 `nr`): `channels 2^20: ms 28`, `2^24: ms 319`, `2^28: ms 8128`. Linear, so 2^40 is about 9 hours.
- **Repair:** return when the clamped `frames` is under the window (or < 1).

### B-5 (P-2) Constructors with a per-channel loop do not bound the channel count: SIGSEGV or abort
- **Where:** biquad.cyr:155, svf.cyr:47, delay.cyr:71, and through them moddelay_new, eq_new / add_band / set_params, geq_new, deesser_new.
- **Smallest input:** any of them with `channels = 1 << 40` (a finite count past memory).
- **Actual:** b2 `bqhuge` and b6 `svf`: `Segmentation fault`, `[exit 139]` (a store through a failed `alloc`). b6 `deesser`, `geq`: the same. b6 `delay`, `moddelay`: `vec: alloc failed`, `[exit 1]`. b6 `denoiser`: `returned 0`.
- `mbcomp_new*` and `denoiser_new` bound the count and return 0. rust-old's u32 count aborts too.
- **Repair:** refuse (0) a count above a stated maximum, or stop and return 0 when an allocation fails.
- **Siblings:** eq goes through `biquad_new` (read, not run on its own).

### B-6 (P-2) Four siblings of the 2.7.2 NaN refusals were missed: LFO constructor, gain-smoother params, envelope constructor
- **Where:** lfo.cyr:18 (`dhvani_lfo_new` clamps depth, which passes a NaN), gain_smoother.cyr:66 and :101 (`from_params`, `set_params`, and the live `dhvani_gs_params` handle), envelope.cyr:58 (`dhvani_env_new`).
- **Actual** (b1):
  ```
  lfo_new(NaN depth): handle nonzero 1, non-finite ticks of 1000 1000      (set_depth(NaN) rc -7)
  gs_from_params(NaN attack): after good set_params: non-finite of 1000 1000
  gs_set_params(NaN release) rc 0; current finite after good params + smooth(2.0) 0
  env_new(NaN sustain): non-finite ticks of 100 98                        (env_set_params rc -7)
  ```
  b7: `current finite after NaN attack through params(), then 0.3 again 0`.
- **The smoother is the bad one.** `current` stays NaN after the params are corrected, until `reset()`: the latch 2.7.2 closed for `gs_new` and for targets. Alphas outside 0..1 do the same with valid targets: `alpha 3.0, target 0.5: non-finite of 3000 1976`.
- **Documented?** `from_params` / `set_params` say "not clamped or validated". That records the missing check, not the permanent latch.
- **Repair:** `lfo_new` returns 0 for a NaN depth, as the other clamping constructors do. In `gs_smooth`, keep `current` when the new value is non-finite: one test covers every route here and B-7. `env_new` returns 0 when `adsr_validate` fails, or documents that it does not validate.
- **Siblings checked, sound:** delay_new, moddelay_new, conv_new, conv_set_mix, reverb_new / set_params, comp / lim new and set_params, biquad / svf / eq set_mix, denoiser_set_reduction_db, lfo_set_rate (NaN gives 0, documented), every ambisonic setter.

### B-7 (P-2) The gain smoother latches NaN from two finite targets
- **Where:** gain_smoother.cyr:77-85. 2.7.2 tests the target, not the result; `target - current` overflows.
- **Smallest input:** `gs_new(0.3, 0.05)`, `smooth(-1.7e308)`, `smooth(1.7e308)`.
- **Actual** (b1): `after -1.7e308 finite 1`, `after +1.7e308 finite 0`, `then smooth(1.0): non-finite of 1000 1000`.
- **Repair:** as B-6: do not store a non-finite result.

### B-8 (P-2) `process_sample` on the biquad and the SVF keeps a NaN for ever
- **Where:** biquad.cyr:252, svf.cyr:233. Only the block forms call `dh_biquad_state_sanitize` / `dh_svf_state_sanitize`.
- **Smallest input:** `process_sample(f, NaN, 0)` once, then 0.1.
- **Actual** (b1): `svf: one NaN, then 48000 x 0.1: non-finite 48000`, `biquad: ... non-finite 48000`.
- Both are `pub` in rust-old, and docs/guides/rt-safety.md lists the biquad's `process_sample()` for the RT path. ADR 005's rule speaks only of blocks, and neither function's comment warns.
- **Repair:** after the update, zero the channel's state when it is non-finite (one exponent test per state word), or keep a non-finite input out of the state.
- **Siblings checked:** `dhvani_delay_process_sample` is sound (its ring store is guarded).

### B-9 (P-2) Finite samples that overflow the FFT poison the convolver as a NaN did before 2.7.2; a finite huge IR does it for good
- **Where:** convolution.cyr:459 (input) and :101 (IR). Both guards test only for NaN / Inf. ADR 005's 2.8.3 rule for the IIR halfbands (treat |x| >= 2^512 as 0) was not applied here.
- **Actual** (b5, b3):
  ```
  4 samples of 1.7e308, IR 4096: non-finite output samples of 16384 4608, last at frame 5631      (4 Infs there: 0)
  one sample of 10^306.00: non-finite output samples of 16384: 5      10^308.00: 1024
  IR with two 1.7e308 samples: non-finite of 48000 47488                  (NaN, Inf there: 0)
  mbcomp linear phase, 4095 taps, 4 samples: output samples exactly 0 4352      (4 Infs: 4)
  ```
  The convolver's own output is NaN, with no output guard. The multiband FIR mode mutes for the FIR's length, although ADR 007 promises zeros only "at those samples".
- **Repair:** read a sample, and an IR sample, as 0 when its exponent is at or above 2^512's: the same one integer test, with a different constant.
- **Siblings checked (b2 `latch`, 5 bad patterns x 18 processors, 40 blocks):** every other processor is finite from the block after the bad one.

### B-10 (P-2) The denoiser's 2.6.3 spike fix starts at 1e15; a spike of about 1e7 to 1e14 still gates the stream for seconds
- **Where:** denoise.cyr:293. `bad` is set only when a bin's power reaches 1e30.
- **Smallest input:** one sample of 8388608 (a 24-bit integer sample in a float stream) in the test's own tone-burst signal.
- **Expected:** the ADR 010 amendment's "matches the clean stream's within 0.5 dB". **Actual** (b3, dB against the spike-free stream per 0.25 s window):
  ```
  spike 10^4.5:   -0.0 -0.1 -0.1 -0.3 -0.3 -0.1 -0.0 ...
  spike 10^6.9:   -0.0 -0.1 -0.1 -3.2 -19.5 -18.0 -19.5 -0.0 ...
  spike 10^10.0:  -0.0 -0.1 -0.1 -3.2 -19.5 -18.0 -19.5 -18.0 -19.5 -15.1 -6.2 -0.0 ...
  spike 10^14.0:  -0.0 -0.1 -0.1 -3.2 -19.5 -18.0 -19.5 -18.0 -19.5 -17.9 -19.5 -17.9 -19.5 -18.0 -19.5   (15 windows, never back)
  spike 10^300.0: -0.0 everywhere (caught by the cap)
  ```
- **Repair:** make the evidence test relative. Limit the power fed to the tracker to a multiple of the bin's smoothed power (say 1e6 x, with the 1e-30 floor as the base after silence), so the smoothed value decays inside the 96-frame search. A lower absolute cap would work too, but would break ADR 010's scale invariance.

### B-11 (P-2) The SVF's pass-through test misses a²: gains above about 6,170 dB give NaN from silence
- **Where:** svf.cyr:104-105. The sum covers g, k, a, a1, a2 and a3, but `process` and `process_sample` also use `a*a - 1` and `(a - 1)*k`.
- **Actual** (b1): `mode 5 gain 7000.0 thru 0 silence in -> non-finite of 100: 100  tone in -> 100`, the same for modes 6 and 7 and at 6200 and 12000. b7: finite at 6160 dB, not at 6180.
- The header says a non-finite design is a pass-through. The biquad at 7000 dB is finite in all three types.
- **Repair:** add `a*a` and `(a - 1)*k` to the tested sum.

### B-12 (P-2) State frozen outside a bypass is still replayed: compressor at ratio 1, and the SVF's pass-through
The class ADR 005's 2.8.3 rule fixed for bypass, for skipped EQ bands and for the graphic EQ. Two members were missed.
- **Compressor, compressor.cyr:108.** `ratio <= 1` returns before the detector runs, so a ratio automated to 1 and back resumes the old envelope. b1, a loud second, 10 s of silence at ratio 1, then ratio 8:
  ```
  ratio 1, after 10 s silence: envelope -0.576210354      ratio 1: gain_reduction_db meter -34.495815940
  quiet tone in: rms 0.003535534    after ratio 1 -> 8: rms 0.000899026    ratio 8 throughout: rms 0.003535534
  ```
  The meter also reports 34 dB of reduction while the output is untouched. A multiband band does the same (b7: `band 0 gain reduction at ratio 1, after 2 s of silence -34.705747647`, `0.005 tone: rms out (in 0.003536) 0.000840892`).
- **SVF, svf.cyr:163.** While a design is a pass-through (NaN frequency, a rate under 3) the integrators are not touched. b1, 0.8 tone, NaN frequency, 2 s of silence, valid frequency: `svf: peak out of silence, 2 s after the tone 15.390388720`, `biquad: same 0.000000000`.
- **rust-old:** same for the compressor.
- **Repair:** compressor: at ratio <= 1 reset the envelope and the gain reduction (or run the detector). SVF: zero the states in `dh_svf_set_thru`.

### B-13 (P-2) A channel that drops out of the stream and comes back replays its frozen state
- **Where:** the per-channel state of svf, biquad, eq, geq, delay, moddelay and reverb. A block with fewer channels leaves the others' state, and for the delays moves the shared `write_pos` over it.
- **Input:** 1 s of a stereo 0.8 tone, 2 s of mono silence, then stereo silence. **Actual** (b2 `chans`, the right channel's output from silence):
  ```
  svf (bandpass, Q 20) right peak 15.110687, frames > 1e-4: 6167     biquad (Q 20) 0.755534, 4530
  delay 0.419316, 8527     moddelay 0.321253, 1935     reverb 0.235681, 20093     eq 0.197820, 298     geq 0.529073, 2837
  ```
  Left is 0 throughout. Compressor, limiter and de-esser are clean (one linked envelope).
- Convolution restarts on a channel change, and multiband / denoiser refuse one. The rest neither restart nor document it. rust-old: same.
- **Repair:** remember the last block's channel count. When it grows, zero the state of the channels that return.

### B-14 (P-2) The triangle oscillator is unstable at negative frequencies, and past twice the rate
- **Where:** oscillator.cyr:72-74. The leak factor is `1 - dt`, so for dt < 0 or dt > 2 its magnitude is over 1 and the integrator grows to about 1e308, then restarts.
- **Actual** (b1): `freq -440: samples at exactly +-1 of 432000 431068`, `log10 |integrator| max 308.25` (at +440: 0 samples).
- **One huge but finite frequency holds the output afterwards:** `440 Hz after one 1e100 Hz sample: samples stuck at +-1 of 480000 47848` (1 s); `after 100 samples at 200 kHz: 12809`. 2.7.2 restarts the integrator only when it is non-finite.
- ADR 005 (2.7.2): "A negative frequency runs the phase backwards." The tests cover only the sine there.
- **Repair:** leak by `1 - min(|dt|, 1)`, and clamp the stored integrator to a small bound, so it cannot store far more than it can play. At 440 Hz it peaks at 1.55; take the bound from a sweep of 0 < dt <= 0.5, so valid frequencies keep their bits.

### B-15 (P-2) `dhvani_deesserparams_validate` accepts a NaN threshold, and the de-esser is then silently off
- **Where:** deesser.cyr:61-66. 2.7.2 added NaN tests for frequency, reduction and Q; the fourth field has none.
- **Actual** (b1): `validate rc 0`, `new handle nonzero 1`, `set_params(NaN threshold) rc 0`, `rms NaN threshold 0.636396103` (the input's) against `rms default threshold 0.159905106` (after two passes). `comp validate NaN threshold rc -7`.
- ADR 005: "`deesserparams_validate` rejects NaN."
- **Repair:** require the threshold finite, as `compparams_validate` does.

### B-16 (P-2) `dhvani_eq_set_params` allocates on every call, where the RT guide says it does not
- **Where:** eq.cyr:311-330. It builds new configs and new biquads each time.
- **Actual** (b4): `eq_set_params, 10 bands, stereo: bytes per call 3816`; b1: 776 for one mono band. `eq_set_band`: 0.
- docs/guides/rt-safety.md, guideline 4: "Parameter changes (`set_frequency()`, `set_params()`, `set_band()`, etc.) are RT-safe: they update coefficients in place." At 100 changes a second that is about 1.4 GB an hour, never freed.
- **Repair:** when the band count is unchanged, rewrite the owned configs, redesign and zero the filters in place (the graphic EQ's `rebuild` shows how). Otherwise document it as a setup call.
- **Siblings checked (b4 `misc`):** 0 bytes for every other setter of svf, biquad, comp, limiter, delay, moddelay, reverb, de-esser, geq, mbcomp, denoiser, ambisonics (but see B-25). `*_set_sample_rate` on reverb and moddelay allocate and say so.

### B-17 (P-2) Q = +Inf is accepted and gives an undamped filter
- **Where:** biquad.cyr:40 and svf.cyr:42, 247, 260 floor Q at 0.01 with no upper bound. `deesserparams_validate` takes it too (rc 0). The 2.7.2 non-finite-design test does not see it, since every coefficient stays finite.
- **Actual** (b5): 0.1 tone at the centre for 10 s: `biquad LP peak 3132.471981995`, `svf LP peak 3132.471981880`, `biquad LP q 20 peak 2.000000000`. b3: an impulse still rings at rms 0.092 in the 10th second.
- **rust-old:** same. The output is finite but grows without bound.
- **Repair:** treat a non-finite Q as a NaN frequency is treated (pass-through).

---

## P-3

### B-18 (P-3) `dhvani_geq_set_band(eq, band, NaN)` returns 0 and clears every band's filter state
- **Where:** graphic_eq.cyr:347-351. It drops the code of `dhvani_geq_settings_set_band` and rebuilds.
- **Actual** (b1): `dhvani_geq_set_band(0, NaN) rc 0`, `band 0 z1 nonzero before 1`, `after 0`, while `dhvani_geq_settings_set_band(0, NaN) rc -7`.
- ADR 005 and the 2.7.2 CHANGELOG list "the graphic EQ's `set_band`" as returning `DHVANI_ERR_INVALID_PARAMETER` with nothing changed.
- **Repair:** return the settings call's error before `rebuild`.

### B-19 (P-3) An automation lane aliases the caller's breakpoint
- **Where:** automation.cyr:96-107. `add` stores the handle. rust-old's `Breakpoint` is `Copy`. 2.3.3 copied every other parameter handle ("a caller mutating its handle can no longer half-apply a change").
- **Input:** one handle added at frame 0 / value 0, then moved to 100 / 1.0 and added again. **Actual** (b1): `len 2`, `frame of breakpoint 0 (added at 0) 100`, `value_at(50) (want 0.5) 1.000000000`. A later write to a frame also breaks the sort the binary search needs.
- **Repair:** copy the breakpoint in `add` (a setup call, 32 bytes), or say in its comment that the lane keeps the handle.

### B-20 (P-3) A 0-channel buffer restarts the convolver, where ADR 005 says it is a no-op
- **Where:** convolution.cyr:421-423, `ensure_channels(0)` before the `ch < 1` return.
- **Actual** (b3): a 0-channel buffer once in a mono stream: `frames of 12000 that differ from the stream without it 5897`.
- **Repair:** the same reorder as B-3.

### B-21 (P-3) The EQ's dry/wet blend rewrites samples it did not filter
- **Where:** eq.cyr:218-228 blends the whole storage: x·(1−m) + x·m is not always x.
- **Actual:** mix 0.3, a 1-channel EQ on a stereo buffer: `channel 1 (no filter state) samples changed of 480 125` (biquad: 0). Every band off, frames field 100 of 480: `changed inside 22`, `past them (380) 103`. The change is rounding only.
- ADR 005: the extra channels "pass through untouched".
- **Repair:** blend only `min(frames, storage / ch)` frames of the channels the EQ has, and skip it when no band ran.

### B-22 (P-3) Past the sample rate the saw still leaves −1..1, up to 1.96
- **Where:** oscillator.cyr:60. For dt > 1 the PolyBLEP correction covers the whole cycle.
- **Actual** (b5): `wave 1 at 1.700 x the rate: max 1.169550`, `5.300 x: 1.658241`, `50.300 x: 1.960634`. The square stays inside.
- ADR 005's 2.7.2 section gives "the saw, square and triangle left −1..1" as what the wrap fixed. The test bounds only the square, at 3.
- **Repair:** use the aliased increment (dt − round(dt)) for the BLEP, or correct the ADR's text.

### B-23 (P-3) `render` and `render_fast` differ at a Step breakpoint's own frame
- **Where:** automation.cyr:148-166 against :180-216.
- **Actual** (b7, steps at 4 and 8, the lane ending at 8): `render 0 0 0 0 0 1 1 1 .25 .25`, `render_fast 0 0 0 0 1 1 1 1 .25 .25`. b4: 12 samples of 6,000 differ, by up to 2.0, on a mixed lane.
- **rust-old:** same (both are pinned to it), but no comment says so, and the suite has "render_fast matches render" as a name. Step is "instant jump to new value", so `render` is one frame late.
- **Repair:** document it on both, or make `value_at` return the breakpoint's own value at its frame (an ADR row).

### B-24 (P-3) `dhvani_dsp_normalize` gives NaN and Inf for a subnormal peak
- **Where:** dsp.cyr:21-27. `target / peak` is Inf for a peak under about 5.6e-309.
- **Actual** (b1): `normalize, peak 1e-310: non-finite of 4 4` (the zeros become NaN). One +Inf sample makes the gain 0: `sample 0 (was 0.5) 0.000000000`, `non-finite of 4 1`.
- **rust-old:** same, at f32's limits.
- **Repair:** do nothing when the gain is not finite, or the peak is infinite.

### B-25 (P-3) `dhvani_moddelay_set_params`: what `validate` rejects is stored, and a ring that cannot grow leaks per call
- **Where:** delay.cyr:430-442.
- **Actual:** `set_params(NaN base, depth, rate) rc 0`, then `impulse in at 10, out at 538` (delay 0, so the whole ring: B-2) (b3). `set_params(base 1e15 ms) x 100 (ring that cannot grow) 30400` bytes (b4), 304 a call: the comment warns that a growth allocates, but this one is retried on every call and never lands. With a negative rate, `lfo_phase()` is −0.1 where its comment says 0..1 (b3).
- The compressor, limiter, reverb, de-esser and envelope `set_params` all call their `validate`.
- **Repair:** refuse what fails `validate`, except the out-of-range feedback and mix it clamps; skip the growth when the need is above `VEC_CAP_MAX`.

### B-26 (P-3) The SVF drops a lowpass for a bad gain it does not use
- **Where:** svf.cyr:104. The tested sum includes `a` in the modes that never read it.
- **Actual** (b7, 200 Hz lowpass on a 10 kHz tone): `svf gain 0 0.000175694`, `svf gain NaN 0.353553391` (unfiltered), `biquad gain NaN 0.000175694`. rust-old filters normally.
- ADR 005 does say "a NaN or infinite gain gives one", so this is the text's own gap. **Repair:** test `a` only in Peak and the shelves.

---

## Class note: helpers rust-old keeps private
ADR 005 says these are not entry points. They are still un-prefixed public names in the bundle, and their arguments are unchecked (b4): `comb_new(2^62)` + `comb_process` and `allpass_new(2^62)` + `allpass_process` print `vec: index out of bounds`, `[exit 1]`; `conv_partition_ir(ir, 0, 8)` gives `Floating point exception`; `cbuf_new(4)` + `cbuf_clear(b, 64)` writes past the vecs, `Segmentation fault`. A `dh_` prefix would say so.

## Class note: null handles
Every method takes a null handle as a wild load, except the ambisonic ones, which refuse it.

---

## Checked and sound
- **Buffer shapes** (b2 `shapes`): 18 process forms x 11 shapes: negative, huge and zero frames, 0 / −1 / 2^40 channels, short and odd storage, bad rates. No abort or wild access except B-3.
- **Constructor rates** (b2 `ctor`): 0, −1, 1, 2^62 and 2^63−1 Hz, and 0 or −3 channels, then two blocks: finite output or a null handle everywhere. (`reverb_new` takes any rate; at 2^50 Hz its rings are empty and act as one sample long.)
- **Bad samples** (b2 `latch`): one NaN, Inf, 1e300, 1.7e308, and a burst of ±1.7e308, then 35 blocks against a twin. No processor but the convolver has a non-finite output after the block. Finite huge values ring down linearly in the filters, delays and reverb, as designed.
- **Allocation** (b2 `allocs`): 0 bytes over 30 calls for 17 processors with stereo 4096 / mono 4096 / stereo 333 blocks interleaved. Setters: b4.
- **Phase wraps** (b1, b3, b5): NaN, ±Inf, ±1e300, 0, 5e-324, −1e-20, 0.5 to 50 x the rate: phase in [0, 1) and finite output for every oscillator and LFO shape, and the LFO in ±depth.
- **moddelay's clamped feedback and mix**, NaN base / depth / rate (finite output), and its interpolation at delays of 1 sample or more: exact against a reference (b3, error 0).
- **Biquad design:** finite or unity at ±huge gain, NaN Q (floored), NaN / Inf frequency; under a pass-through design the state flushes (b1: 0 out of silence).
- **Compressor / limiter:** every parameter bound (read); a finite 1e300 sample recovers at the release rate (b2 `latch`); keyed with key = buf behaves as plain there.
- **Multiband:** parameter refusals, channel mismatch, NaN input, setters, sidechain. Read against ADRs 007 and 011; nothing beyond B-9 and -12.
- **Ambisonics** (b4 `misc`): refusals, huge angles (unit norm at 1e300 rad), NaN held to its own frame through encode and rotate, 0 bytes, header past the storage and 0 channels refused. Read against ADR 022. No finding.
- **Rule 5:** no `f64v_*` call in these files; the biquad's stereo kernel and the `dsp` calls go through simd.cyr.

## Suspicions not proven
- The reverb accepts rates past 768 kHz, where the compressor, limiter, denoiser and multiband refuse them. No failure found.
- A makeup gain past about 6,165 dB is finite, so accepted, and mutes the output (b5: `0.1 in: peak out 0`). Too silly to rank.
- One NaN in a buffer turns the noise reducer's gate off for the whole buffer and zeroes 3,072 samples (b5). Offline, state does not persist, rust-old does the same.
- `dhvani_osc_set_waveform` back to the triangle resumes the integrator left from its last use (read only).
- `env_new`, `lfo_new` and `auto_new` keep any finite out-of-range value (env sustain 5.0 plays at 5.0). Their `validate` reports it.

## How to read the coverage file
`B-dsp-coverage.tsv` has the 306 public functions. "read, probe" means a probe called the function (152), not that every rule was probed on it. Every other "ok", the 0-byte ones included, is from reading the source; the "ok" / "n/a" cells were filled in by kind of function (process, setter, constructor, accessor) after that read, the finding ids by hand. The "other" column holds findings outside rules 1–5.

## Not covered
- rust-old was read for automation, delay, lfo, gain_smoother, compressor, limiter, envelope, oscillator, noise_reduction and graphic_eq; in parts for svf, deesser, convolution and reverb; not for biquad and eq (compared through the port's comments and tests). It was never run: "rust-old: same" is from its source.
- No probe for: eq_new with a huge channel count, the multiband graph node, the ambisonic decoder, `ambi_rot_set_matrix`, `ambi_sh_xyz`, `denoiser_noise_db`.
