# ADR 005: Hardening divergences from the oracle

## Status
**Accepted** (2026-11-18, dhvani 2.3.3). Extended with the MIDI 1.0 → 2.0 upscaling
section, which shipped in 2.3.4, with the 2.6.3 section (the 2.6.x close-out sweep),
with the 2.7.2 section (what the 2.7.1 docs pass found), with the 2.8.3 section (the 2.8.x
close-out sweep), and with the 2.11.5, 2.11.6 and 2.11.7 sections (the review of 2.11.4).

## Context

The port's correctness bar is "matches what `rust-old` did" (CLAUDE.md), and a divergence
needs an ADR. The 2.3.3 P(-1) sweep found places where matching the oracle literally is
wrong for this port. They fall into four groups:

1. **Where the oracle panics, the port aborted the process.** A Rust `usize` cannot be
   negative, a `[f32; 12]` cannot be short, and an out-of-range index panics and unwinds.
   The flattened i64 port has none of those guarantees. Its `vec_get` calls `exit(1)`, and a
   raw `load64` off a bad handle is a wild access. Defining the behaviour is not a
   divergence from anything observable, but it is a choice, so it is recorded.
2. **Where the oracle lets one bad sample win forever.** `docs/development/threat-model.md`
   treats incoming samples as untrusted and expects NaN. In the oracle, one NaN or Inf
   written into a filter's state, a delay or reverb ring, or a meter's running sum stays
   there until `reset()`. One bad sample silences the effect, or a whole channel. The port
   now keeps it from persisting.
3. **Where the oracle is simply wrong** and the fix is small and unambiguous.
4. **Where Rust's allocator made a temporary free.** Under the free-less bump allocator a
   per-call temporary is a leak. Those fixes change no output, so they are not listed here
   (see the CHANGELOG).

## Decision

dhvani defines the behaviour below and keeps it. Every row has a regression test, named in
the CHANGELOG `[2.3.3]` section.

### Non-finite input never persists in state

| Where | Oracle | dhvani |
|---|---|---|
| biquad (and so EQ, de-esser, graphic EQ, loudness K-weighting) | NaN state forever | a non-finite z1/z2 is cleared at the end of the block it arrived in; that block's own outputs may be NaN |
| svf | same | same rule: a non-finite state is cleared at the end of its block |
| delay / modulated delay rings | NaN recirculates and zeroes the output every lap | a non-finite value is stored into the ring as 0 |
| reverb comb / allpass rings, comb damping state | NaN mutes the channel until `reset()` | stored as 0; one NaN costs one output sample |
| compressor / limiter detector | +Inf latches `env_db` at +Inf, so gain is never applied again | a non-finite sample is kept out of the detector and comes out as 0 |
| level meter RMS / LUFS / peak | one NaN makes RMS NaN forever; +Inf pins peak and LUFS | non-finite samples are skipped (they count as silence in the sums, and the frame still counts) |

### Validation rejects NaN

- **Where the oracle used `contains`.** Every `validate()` now goes through
  `dh_in_range` (error.cyr), the NaN-rejecting form of `(lo..=hi).contains(&x)`. Where the
  oracle wrote `contains`, this restores parity: envelope sustain, gain-smoother
  attack/release, moddelay feedback/mix, reverb, and the meter. The port's negated
  `lt || gt` form had let NaN through.
- **Where the oracle used bare `<` / `>`, which accept NaN**, NaN is now rejected too
  (a divergence):
  - compressor ratio, attack, release and knee;
  - limiter ceiling, release and knee;
  - ADSR attack, decay and release;
  - moddelay base, depth and rate;
  - LFO rate, depth and sample rate;
  - oscillator sample rate.

### Delay times

- **Negative, -Inf and NaN delay times become 0 samples**, as the oracle's saturating
  `as usize` makes them. The port's truncating cast had made them negative, and -Inf
  aborted the process. A huge time is capped at 2^62 samples.
- **`moddelay.set_params` with a longer base + depth grows the ring**, keeping every
  sample at its age. The oracle does not resize: its usize subtraction panics in debug
  builds and wraps in release, and the port aborted.
- **Reads are clamped to ring − 1 samples.** This changes output only after an outgrown
  parameter change, or at rates under about 2 kHz.
- **A ring that cannot be allocated** (more than the vec cap) passes its channel through
  instead of aborting.

### Small values

- **reverb:** |x| < 1e-30 is flushed to signed zero on ring and damping-state stores. The
  oracle's comb could sit in a permanent subnormal cycle, which is a lasting CPU cost on
  x86 once the input is silent. Normal audio never produces values that small.

### Defined behaviour where the oracle panics

- **Shapes.**
  - Negative channel counts, sample rates, frame counts, hop sizes, band indices, meter
    indices and channel indices are refused (0, an error code, or a pass-through).
  - `silence()` refuses a `channels * frames` past the vec cap.
  - A buffer header that claims more frames than its vec holds is clamped to the storage
    (stft, dynamics, flux, reverb, de-esser, noise reduction, convolution, waveform, pan,
    fades) or refused (resample).
- **Rates.**
  - Both resample paths refuse a source or target rate that is `<= 0` or above
    `DH_MAX_SAMPLE_RATE`. The oracle checks only `target == 0`.
  - A biquad or svf whose sample rate is too low for the `[1 Hz, 0.499·sr]` clamp
    designs unity (pass-through) coefficients. The oracle's `f32::clamp` panics there.
- **Channel counts.**
  - A buffer with more channels than a filter or delay has state for: the extra channels
    pass through untouched.
  - A 0-channel buffer is a no-op (reverb, de-esser, noise reduction, convolution).
- **Lengths.**
  - `chromagram_from_array` needs exactly 12 values.
  - `simd_biquad_stereo` refuses fewer than 5 coefficients or 4 state slots.
  - dither fills the shorter of its two vecs.
- **FFT sizes.** FFT windows past `DH_MAX_FFT` (2^24) are refused by `fft_spectrum`,
  `chroma`, `key`, `stft` and `stftproc_new`. `dh_next_pow2` answers 0 past 2^62, where
  it looped forever.
- **Graph.**
  - Swapping in a null plan, or swapping through a null handle, returns an error and
    keeps the running plan.
  - Plan accessors answer 0 for a null plan.
  - A bypassed node copies the shorter of its input and output lengths.
- **Bridges.**
  - Every sibling-engine bridge refuses a handle `<= 0` before calling upstream.
  - The handle-returning bridges answer 0 on failure, so one null-handle rule covers
    environment, mechanical, acoustics, creature, voice and g2p.
- **Device I/O.**
  - Bit depths outside {16, 24, 32} are refused everywhere, where they used to be
    treated as 32.
  - The player and recorder move whole frames only, never a fragment.
  - A capture read decodes only the frames the kernel delivered.

### Oracle bugs fixed

- **MIDI 2.0 → 1.0 note-on:**
  - A velocity that scales down to 0 becomes 1. In MIDI 1.0 velocity 0 means note-off,
    and the MIDI 2.0 translation rule forbids turning a note-on into one.
  - This includes a 2.0 velocity of 0, which the oracle's own doc comment calls a
    note-off. In the MIDI 2.0 protocol it is a note-on.
- **`MidiClip::merge`** extends the duration to the latest note *end* of the other clip,
  not to the end of its last-starting note.
- **`events_in_range`** returns the true overlap set. The oracle's `partition_point` over
  note end times is not monotone when durations vary, so it skips long notes that start
  early. (The port has always scanned; this is now documented and tested.)
- **`merge(c, c)`**, which Rust forbids at compile time, copies the clip's notes first.
- **Unknown curve codes.** An unknown velocity-curve code acts as Linear, and translate
  inputs are masked to the Rust type width. Rust's types cannot represent either case.
- **`acoustics_convolve_multiband`** convolves the trailing `frames % block` frames. The
  oracle returned them raw.
- **Graphic EQ settings handle.** Gains edited through the live `dhvani_geq_settings`
  handle are applied at the next `process`. The oracle's `settings()` is immutable, so
  this is an extension.
- **Graph:**
  - `compile` copies the node table, so the graph stays usable afterwards. The node
    objects are still shared.
  - An edge to a node that was never added always fails `compile`. The oracle let one
    through when an edge to a missing node and an edge from one appeared together.
  - Total latency is fixed at compile time. Since 2.8.2 (ADR 019) the compensation
    delays are computed from each node's latency as compile read it, and
    `dhvani_plan_is_stale()` says when a node's latency has moved since. As in the
    oracle, the plan reports compensation delays for the host to apply. The processor
    delays no path, unless `dhvani_graph_proc_set_compensation()` turns that on (2.12.3, ADR 026).
  - A bypassed node reports latency 0 (2.8.2). The oracle reports its latency while the
    processor copies input 0 through it undelayed, so it compensated the other paths for
    a delay that was not there.
- **Level meter:** `dhvani_meter_level_new` takes an integer sample rate, like every
  other constructor, and refuses a window under one frame or a rate past 768 kHz.

### Added in 2.6.3 (the 2.6.x close-out sweep)

Found while building 2.6.0 and 2.6.1, and fixed as their own change. Each has a
regression test that fails on the 2.6.2 sources.
- **`f32_to_u8` maps a NaN to 128, silence.** Rust's `NaN as u8` is 0, which for
  unsigned 8-bit PCM is full-scale negative, so one bad sample was a full-scale click.
  The `_scalar` oracle form changes with it, so the two stay bit-identical.
  - The signed converters (i16, i24, i32) already give 0 for a NaN, as `NaN as iN` does.
    That rests on this toolchain's `f64_to(NaN)` being 0, so `tests/simd.tcyr` now pins
    it.
- **`resample_sinc`'s window spans its kernel when downsampling.**
  - The oracle scaled the kernel argument into output-rate units (x = (i − frac) ×
    ratio) but sized the Blackman-Harris window in source samples (`scaled_half`). So
    the window saw only its flat middle, at ratio 0.057 t ran from 0.47 to 0.53, and the
    kernel was close to a truncated sinc.
  - The window's half-width is now `scaled_half × kernel_scale`, in x's own units.
    Upsampling (kernel_scale 1) is unchanged bit for bit.
  - **Measured at 768 → 44.1 kHz:**

    | GOOD | before | after |
    |---|---:|---:|
    | alias of a 30 kHz tone | −31.5 dB | −53.6 dB |
    | alias of a 100 kHz tone | −61 dB | −154 dB |
    | alias of a 26 kHz tone, just above Nyquist | −31.8 dB | −20.6 dB |
    | gain at 21 kHz | −1.2 dB | −3.9 dB |

    At BEST the 30 kHz alias goes from −63 to −140 dB.
  - **The trade-off near Nyquist is the design's own.** With a working taper, the short
    kernel's transition band straddles the target Nyquist, as it always did when
    upsampling: the 20 kHz image at 44.1 → 768 kHz GOOD is −12 dB. `resample_multistage`
    (ADR 017) is the path with a stated spec.
- **The compressor and limiter refuse parameters that latched them.** rust-old's
  `validate` accepted +Inf attack and release times, and took threshold, makeup and mix
  unchecked. rust-old's abaco turned an Inf time into a finite coefficient. dhvani's abaco
  `time_constant` returns NaN for an Inf time or a rate below 1. That NaN went into the
  detector's envelope and stayed, so compression was off until `reset()`, and a NaN
  makeup or mix muted every sample through the non-finite-output rule.
  - Now `validate` requires attack, release and knee finite and ≥ 0, threshold and makeup
    finite, and mix not NaN. Mix is still clamped to 0..1, as before.
  - The constructors refuse a rate outside 1 .. 768 kHz, and `set_sample_rate` refuses
    one, keeping the old rate.
  - A non-finite envelope is reset at the end of its block, as the rule above has it for
    filter state. Valid parameters cannot make one.
  - The multiband compressor's `set_band_params` goes through the same `validate`.
- **Resampled lengths are exact.** `resample_sinc`, `_sinc_scalar` and
  `resample_linear` computed ceil(frames × ratio) in f64, and 48000 / 44100 is inexact.
  So one second of 44.1 → 48 kHz came out as 48001 frames, and 147 frames as 161. The
  length is now ceil(frames × target / source) in integers: 48000 and 160.

### Added in 2.7.2 (what the 2.7.1 docs pass found)

Agents reading every function for its doc comment in 2.7.1 reported these. Each was then
checked in the code and the oracle, and the classes were swept for every member, not just
the ones reported. Each fix has a regression test that fails without it.
- **Result accessors no longer abort.**
  - `waveform_min` / `max`, `zcr_per_channel`, `beat_position`, `onset_position` /
    `strength`, `spectrum_magnitude` and `spectrogram_frame` indexed straight into
    `vec_get`, as the oracle indexes its public fields (and panics).
  - An index out of range, negative included, now answers NaN for a float, −1 for an
    integer and 0 for a handle, as the other accessors already did.
  - Helpers the oracle keeps private (convolution's `process_block`, key's
    `pearson_correlation`, beat's autocorrelation and peak picking) are not entry points.
    Their callers pass valid indices.
- **More buffers are clamped to their storage** (the shapes rule above).
  - zcr, R128 loudness, `interleaved_to_planar`, `stereo_to_mono`,
    `downmix_5_1_to_stereo` and `routing_apply` walked a frames field past the storage
    into `vec_get`.
  - `analyze_dynamics` already clamped its reads, but divided its sums by the frames
    field, so such a buffer's RMS and LUFS came out low. It divides by the frames read,
    and reports those as its frame count.
- **NaN parameters.** A clamp passes a NaN through (`f64_clamp`, as Rust's `f32::clamp`),
  and a stored NaN parameter makes every later output NaN.
  - **Setters that clamp refuse a NaN.** The value stays as it was, and the call returns
    `DHVANI_ERR_INVALID_PARAMETER` where it returned 0. These are:
    - `set_mix` on the biquad, svf, EQ and convolution;
    - the LFO's `set_depth`, the graphic EQ's `set_band`, and CC 74 brightness;
    - the modulated delay's `set_params`, for feedback and mix.
  - **Constructors that clamp refuse a NaN with 0:** `delay_new` and `moddelay_new`
    (feedback, mix), `conv_new` (mix) and `gs_new` (attack, release).
  - **A biquad or svf design whose coefficients come out non-finite is a pass-through**,
    as a too-low rate already was. A NaN frequency or a NaN or infinite gain gives one.
    The EQ, graphic EQ, de-esser and K-weighting all design through the biquad.
  - **`deesserparams_validate` rejects NaN.** The oracle's `freq_hz <= 0.0`,
    `reduction_db < 0.0` and `q <= 0.0` let one through.
  - **The modulated delay's `process` reads its line's clamped feedback and mix.** The
    oracle clamps them onto the line in `set_params`, but `process` reads the raw params,
    so a feedback above 1 ran away. A non-finite LFO increment (a NaN or infinite rate)
    is 0, so the phase cannot go NaN.
  - **The MIDI route keeps its note bounds in 0..127.** A negative bound was stored as
    given; the oracle's `u8` cannot hold one.
- **More state keeps a bad value out** (the first rule above).
  - **Convolution.** A non-finite input sample enters the input block (the dry path and
    the FFT) as 0, and a non-finite IR sample is read as 0. In the oracle the first makes
    the wet output NaN for the IR's whole length, and the second for good. The output is
    the output for 0 there, bit for bit.
  - **Gain smoother.** A non-finite target is skipped: current is kept and returned.
    `reset()` refuses a non-finite value. In the oracle one NaN or Inf target leaves
    current NaN for good.
  - **Oscillator and LFO.** A phase, or the triangle's integrator, that went non-finite
    restarts at 0, where a fresh one starts. In the oracle one NaN or infinite frequency
    holds it at NaN.
- **Oscillator and LFO phases wrap at any frequency (user decision, 2026-12-02).**
  - **The oracle** subtracts 1 once when the phase reaches 1. So at or above the sample
    rate the phase grew without bound, and the saw, square and triangle left −1..1: the
    oracle's square at 1.7× the rate reached 10.4 by its 8th sample. A negative frequency
    ran the phase down for ever. `tests/oscillator.tcyr` had pinned that square since
    2.3.2.
  - **Now** a phase that leaves [0, 1) either way wraps back as x − floor(x)
    (`dh_wrap01`, error.cyr), and a non-finite one restarts at 0.
    - A frequency past the sample rate aliases as a sampled one does: a sine at the rate
      + 440 Hz plays the 440 Hz sine.
    - A negative frequency runs the phase backwards.
  - **Below the sample rate nothing changes.** In [1, 2) the wrap is the oracle's x − 1,
    bit for bit. The first two samples of the old pinned case (phases 0 and 0.7) are
    still the oracle's. The test now pins the wrapped phase sequence.
  - **Cost: none measurable.** One integer test of the sign and exponent bits,
    `(phase >> 52) >= 0x3FF`, covers ≥ 1, negative, NaN and ±Inf. It replaces the
    oracle's float compare. A two-compare form cost the triangle oscillator and the LFO
    2 ns a sample (`BENCHMARKS.md`, 2.7.2).

### Added in 2.8.3 (the 2.8.x close-out sweep)

Most of these extend this ADR's rules to the 2.8.x code, which has no rust-old oracle.
The bypass rule also covers the rust-old ports, and is a divergence for them. Each has a
regression test that fails on the 2.8.2 sources.
- **Bad samples in the IIR halfbands** (the low-latency resampler, ADR 017, and the
  minimum-phase oversampler, ADR 018).
  - A finite sample near ±1e308 could overflow an allpass section, and the resampler's
    recursion then kept the NaN for the rest of the stream. The oversampler let one NaN
    make the rest of its block non-finite.
  - Now every IIR halfband stage reads a sample as 0 when it is not finite or its
    magnitude is at least 2^512 (1.3e154): one integer test on the exponent field at the
    stage's entry. Below 2^512 no section can overflow (ADR 017 gives the bound), so the
    state and the output are always finite.
  - A bad sample gives exactly the output of a 0 there, and every real sample keeps its
    bits.
- **Leaving a bypass restarts the processor** (a user decision, 2026-12-02: "have them
  work correctly, not just trying to keep rust work"). This one **is** a divergence for the
  rust-old ports.
  - **The defect.** A bypass leaves buffers untouched and does not run the processor, so
    its state froze. rust-old's `set_bypass` only sets a flag, so un-bypassing replayed
    the frozen state, however long ago it was. Measured on 2.8.2, in 48,000 frames of
    silence after un-bypass:
    - a 300 ms delay gave 14,376 non-zero frames;
    - the reverb gave 30,501;
    - a peaking biquad at Q 20 rang out at 2.27, louder than the 0.8 tone that left it;
    - the low-delay multiband compressor replayed 383 frames of a tone at full level;
    - the denoiser replayed 1,024 frames.

    Frozen compressor, limiter and de-esser envelopes ducked quiet audio after un-bypass
    with gain reduction from before it.
  - **The rule.** A processor leaving its own bypass (1 → any other value) restarts as a
    fresh stream, to the state its `reset()` leaves: delay buffers, filter memory and
    detector envelopes cleared, settings kept. Setting the state it already has changes
    nothing. Nothing allocates.
  - **Members:**
    - the biquad, SVF, compressor, limiter and de-esser;
    - the delay line, and the modulated delay, whose LFO restarts at phase 0 as in
      `reset()`;
    - the reverb, the parametric EQ and the multiband compressor (band envelopes
      included).
  - **Related:**
    - A parametric-EQ band whose `enabled` goes 0 → 1, through `set_band` or the live
      config handle, starts from zero filter state.
    - The graphic EQ's first block after skipped ones (disabled, or flat) restarts every
      band.
    - A graph node leaving the graph's bypass restarts its processor through the node's
      reset hook (ADRs 003, 019). The graph does not run a bypassed node either.
  - **The one exception is the denoiser.** It clears its stream (input ring, overlap-add,
    output queue, decision-directed memory) but keeps its learned noise estimate, which
    models the environment rather than the signal, and takes about 1 s to learn again.
  - **Unchanged:** with no bypass toggled, every processor touched gives 2.8.2's output
    bit for bit. The oracle's own bypass tests, which check the bypassed passthrough
    (`biquad_bypass`, `compressor_bypass`, `limiter_bypass`, the SVF's
    `bypass_no_change`, the graphic EQ's `disabled_is_passthrough`), all still pass.
- **Size and position limits:**
  - The oversampler refuses a buffer rate above 768 kHz. factor × rate wrapped, giving the
    stage a rate of 0 or below.
  - A streaming resampler takes input up to a frame limit fixed in `new()`, past which a
    position product would overflow i64: 181 days at 768 kHz. Past it, `push()` and
    `process()` refuse until `reset()`.
  - A graph node's latency reads as at most `VEC_CAP_MAX`. Two answers of 2^62 in series
    wrapped the plan's total.
  - A refused resampler build allocates nothing past its plan. It used to keep the FIFOs
    built before the size check, up to 3.2 GB.

### Added in 2.11.5 (the review of 2.11.4)

[`review-2.11.4.md`](../development/review-2.11.4.md) has the proof for each. Every row below
is wrong output on ordinary input that the port had copied faithfully (group 3 above), or a
shape the oracle's allocator or panics took care of. Each has a regression test that fails on
the 2.11.4 sources.

**The oracle was wrong** (user decision, 2026-12-26):

- **EBU R128 loudness.** `measure_r128` read 3.95 LU low in stereo and 0.95 in mono, so
  `normalize_to_lufs` left a stereo programme 4 dB louder than its target.
  - The −0.691 offset was applied to each block and again to their mean. It is applied once.
  - The channels' mean squares were averaged. BS.1770 sums them, by weight: 1.41 for the
    surrounds and 0 for the LFE of 5.0 and 5.1, in the channel orders dhvani has (L R C Ls Rs,
    and L R C LFE Ls Rs). Any other count has no layout to go by, and every channel weighs 1.
  - The K-weighting's shelf sat at 1681 Hz. That is the pole frequency of BS.1770's own shelf
    form. The cookbook form dhvani designs takes the half-gain frequency, 1500 Hz for the
    same curve: within 0.043 dB of BS.1770's 48 kHz filters from 25 Hz to 20 kHz, where 1681
    was up to 0.49 dB off.
  - **Checked** on EBU Tech 3341's cases 1, 2, 3, 5 and 6 and BS.1770's 997 Hz anchor, each to
    3341's 0.1 LU. The loudness range is still not Tech 3342's (its windows and gate differ).
- **Spectra of more than one channel.** `fft_spectrum` and `spectrum_dft` read the interleaved
  samples as one channel, which halved every frequency of a stereo buffer, and chroma and key
  detection with it. They take the mean of the channels now. A mono buffer, and one whose
  channels are equal, give the oracle's mono bits. The STFT, and so onsets and tempo, still
  read channel 0, as the oracle's do.
- **The noise reducer's ends.** Its overlap-add stopped at the buffer's first and last whole
  frame, so one window alone covered the outer hops, and the quotient there divided whatever
  the gate had changed by as little as 1e-5: noise of 0.05 came out at up to 190. The samples
  past the last whole frame were not processed. The frames now run a hop past each end over
  zeros, with the gate's threshold scaled to the part of the window inside. The noise floor is
  still the mean of the whole frames, and a sample under two of them keeps its bits.
- **Delays under one sample.** The delay lines read the ring before they write it, so a delay
  of 0 read the oldest sample, a delay of the whole ring. 0 samples is now the input itself,
  which negative, −Inf and NaN times (0 samples, above) come to as well, and the modulated
  delay's interpolation takes the input for the nearer of its two samples. From one sample up
  nothing changes, bit for bit. `read_interpolated`, which is not given the input, reads the
  newest sample it holds there.

**Shapes and allocations** (group 1):

- **An output past the vec cap** (2^28 values) is 0 from `routing_apply`, `mono_to_stereo`,
  `f32_to_i24_packed` and `planar_to_interleaved`, as the resamplers have it. They ended the
  process on long recordings: 11 min 39 s of mono to 8 channels at 48 kHz.
- **A refused allocation** is 0 from everything that makes a buffer, never a header that claims
  frames its vec does not hold, nor (in `resample_sinc` and `crossfade`) a store past an empty
  vec. A graph cycle that cannot make an output buffer answers 0, and `pool_new` answers 0
  where it had filled the pool with null handles.
- **A count that wraps** when it is multiplied by the channels and the sample width is refused
  by dividing first: in the capture reads, the player, the recorder and `capture_from_pcm`, the
  synthesis and sampler renders, and the storage checks of `playback_write`,
  `player_push_from`, `process_fdn` and `conv_render`. `capture_read` had handed the kernel
  2^28 frames for a 4 KiB block.
- **`convolve_multiband` refuses a NaN mix.** 2.7.2 made `conv_new` answer 0 for one, and this
  caller then rendered with the 0.
- **Bad samples in the loudness measurement** (the first rule above). A sample that is not
  finite, or whose magnitude is at least 2^480, is read as 0. One NaN had held the K-weighting
  at NaN for the rest of the file, and the loudness was of what came before it. 2^480 is the
  IIR halfbands' rule (2.8.3) with room for the sum of a block's squares.

### Added in 2.11.6 (the review of 2.11.4, values and state)

The members of this ADR's rules that the earlier sweeps missed, each with its proof in
[`review-2.11.4.md`](../development/review-2.11.4.md) and a regression test that fails on the
2.11.5 sources. All but the last group are divergences: rust-old does what 2.11.5 did, at f32's
limits where a limit is involved.

**NaN parameters** (the 2.7.2 rule):

- **Refused, with nothing changed:** `pan_set_pan`; `routing_set_gain`, for any gain that is not
  finite; the graphic EQ's own `set_band`, which had returned 0 and restarted every band; the
  modulated delay's `set_params` for what its `validate` rejects, except a feedback or mix out
  of range, which it clamps as `new()` does.
- **Constructors that answer 0:** `pan_new` for a NaN position, `lfo_new` for a NaN depth, and
  `env_new` for parameters `adsr_validate` rejects, as `env_set_params` refuses them.
- **`deesserparams_validate` requires a finite threshold and Q.** A NaN threshold left the
  de-esser silently off.
- **A gain that is not finite is never applied.** `normalize_to_lufs` answers NaN, its error, and
  `dsp_normalize` does nothing, where there is no finite gain to the target; `suggest_gain`
  answers 1. The buffer keeps its samples.
- **`process_fdn` refuses a NaN mix,** as `convolve_multiband` does since 2.11.5.
- **`clock_with_tempo` checks its tempo as `set_tempo` does.** The clock's position is a `u64` in
  the oracle, so it is never negative here: `advance` ignores a negative count and stops at the
  top of the range.

**Designs that cannot be played.** A biquad or SVF design with no damping left is a pass-through
too. A Q of +Inf or past about 1e16 puts the poles on the unit circle, and 0.1 at the centre
reached 3,132 in 10 s. A peak or shelf gain of many hundreds of dB does the same; past about
6,170 dB the SVF gave NaN out of silence. On the other side, the SVF no longer turns into a
pass-through for a bad gain in a mode that does not use it.

**One bad sample costs its own block at the most:**

- `process_sample` on the biquad and the SVF, and `simd_biquad_stereo`, clear a state that went
  non-finite, as the block forms do.
- The FDN is fed 0 for a frame whose mono sum is not finite or is 2^512 or more. One NaN had
  gone to every delay line and stayed.
- The noise-shaped dither feeds back 0 for a sample with no finite error.
- The gain smoother keeps `current` when a step gives a value that is not finite, whatever the
  cause: two targets whose difference overflows, or a NaN coefficient (`from_params`,
  `set_params` and the live handle do not check them).
- **Finite samples too large to use** count as bad ones. The convolver reads a sample, in the
  stream or the IR, of 2^512 or more as 0 (the IIR halfbands' rule, 2.8.3). The level meter and
  `analyze_dynamics` skip one of 2^480 or more, whose square no sum can hold (the loudness
  measurement's rule, 2.11.5).
- `analyze_dynamics` reads a bad sample as silence, as the meter does. One NaN had made a loud
  buffer's LUFS −inf.
- The spectra (`fft_spectrum`, `spectrum_dft`, the STFT) take a bin's magnitude with `hypot`
  where the sum of its squares overflows. Every other bin keeps the oracle's bits.

**No old audio** (the 2.8.3 bypass rule, for state frozen by other means):

- **A channel a block does not carry is reset,** in the biquad (and so the EQs, the de-esser's
  detector and the K-weighting), the SVF, both delays and the reverb's right path. The oracle
  leaves its state in place and plays it when the channel comes back: a stereo stream that went
  mono for two seconds rang out on the right at up to 15 times full scale. An empty block, and
  one with no channels, reset nothing.
- **A compressor at a ratio of 1 is at rest:** the envelope and the gain reduction are reset,
  per band in the multiband compressor. The oracle freezes them, so a ratio automated to 1 and
  back ducked quiet audio by the old gain reduction.
- **An SVF that becomes a pass-through forgets its integrators.**

**Where the oracle is wrong:**

- **The level meter's peak hold is never under the block's own peak.** The oracle decays the
  hold whenever the peak does not exceed it and does not compare again, so a steady 0.5 read
  0.5 and 0.387 by turns.
- **The dynamic range leaves silent channels out,** and is 0 when every channel is silent. The
  oracle takes the mean of their −inf dB, which gave +inf, or NaN.
- **The triangle oscillator is stable at any frequency.** Its integrator leaks by 1 − dt, over 1
  in size for a negative frequency or one past twice the sample rate, so it ran to 1e308. It
  leaks by |dt| now, and past one cycle a sample by the part beyond whole cycles, so it plays
  what the sine does there (2.7.2). For 0 ≤ dt ≤ 1 its bits are the oracle's.

**Real-time contracts** (group 4; no output changes): `eq_set_params` rewrites its bands in
place when their number is the same, where it allocated 3,816 bytes for 10 stereo bands; the
level meter reserves its LUFS blocks in `new()`.

### Added in 2.11.7 (the review of 2.11.4, sizes and the rest)

The last of the review's findings, with two of the new fuzz harness's
([`review-2.11.4.md`](../development/review-2.11.4.md)). Each has a regression test that fails, crashes or does
not end on the 2.11.6 sources.

**One maximum for channels and rates.** `DH_MAX_CHANNELS` (1,024) joins `DH_MAX_SAMPLE_RATE`
(768,000), both in `error.cyr`. The oracle has neither: its counts are `u32`, and a header that
claims 2^40 channels over no samples is a valid buffer there too.

- **Everything that takes a channel count or a rate refuses one past its maximum:** a constructor
  answers 0, a `set_sample_rate` answers `DHVANI_ERR_INVALID_SAMPLE_RATE` and changes nothing. The
  buffers, the routing matrix, every filter, EQ, dynamics, delay, reverb, meter, oscillator, LFO,
  envelope and clock constructor, the stretcher, resampler, oversampler and denoiser, the players
  and recorders, the graph processor.
- **Why the rate matters.** `44100.0` passed for `44100` reads as 4.7e18. Four constructors refused
  that and twelve did not, and gave a filter that passes everything or an oscillator that is
  silent.
- **The graphic EQ's calls take a 0 handle** and do nothing. jalwa makes one for whatever rate a file
  claims, uses it untested, and leaves the sound alone when dhvani refuses the buffer. That has to
  stay so.
- **A rate of 0 or under is still taken** where the oracle takes it, by the constructors whose
  `validate()` reports it, and by `silence` for 0.
- **What reads a header does no work for channels that are not there:** the converters and the
  waveform answer 0, dynamics and loudness see no audio, the convolver leaves the block alone.
- **A frames field times a channel count does not wrap.** For a hugely negative frames field the
  byte count of the panner, the de-esser and the saturator came out positive again, and they
  could write past the vec. A header with no channels has no frames in the level meter and in
  `process_fdn`.
- **A render or a capture checks the rate before the work,** not when the result is wrapped in a
  buffer. Captured frames had been read from the device and lost.

**Sizes checked before they are used:**

- `graph_proc_new` refuses a format no buffer can have; `routing_new` and `routing_identity` refuse
  counts outside 0 .. 1,024; `meter_bank_new` answers 0 when its slots do not fit in memory.
- The dithers refuse `target_bits` outside 1 .. 64. The oracle panics on the shift, and here the
  shift count was taken mod 64, so 65 bits gave full-scale noise.
- The oversamplers and the multistage plans check every allocation, and answer 0.
- `resample_sinc` makes its scratch as long as the taps in reach: 10 frames from 768 kHz to 1 Hz took
  49 MB.
- `resample_linear` refuses a source rate and a frames field its siblings refuse. It read missing
  frames as silence.

**Where the oracle is wrong:**

- **The loudness range is EBU Tech 3342's.** The oracle takes the percentiles of the 400 ms blocks
  that pass the integrated measure's gate, 10 LU under the mean, so a programme with a part 20 LU
  down had a range of 0. It is taken now over 3 s windows, one every 100 ms, gated at −70 LUFS and
  then 20 LU under their mean. Tech 3342's cases 1 to 4 give 10, 5, 20 and 15 ± 1. Under 3.1 s it
  is 0.
- **The tempo's confidence says how periodic the envelope is.** The oracle divides the peak of the
  autocorrelation by itself, so it is 1.0 for noise. It is now the share of the onset envelope's
  variance that repeats one beat later. The tempo and the beats are the same.
- **A tempo has a period of one hop at least.** A `max_bpm` past 60 onset frames a second found the
  envelope's own energy at lag 0 and answered an infinite tempo with confidence 1. One that is NaN
  or not above 0 finds nothing.
- **An automation lane's two readers agree at a Step breakpoint's own frame.** The oracle's
  `value_at` gives the old value there and its `render_fast` the new one. Both give the new one.
  At a breakpoint of any other curve `value_at` gives its value exactly, as `render_fast` does. It
  interpolated all the way to it, which could round the last bit.
- **The saw and the square past the sample rate** smooth their edges over the part of the step beyond
  whole cycles, as the triangle does since 2.11.6. The saw reached 1.96. For a frequency from 0 to
  the sample rate the bits are the oracle's.

**Defined where the oracle cannot go** (its types are unsigned, or its values copies):

- A lane copies the breakpoint it is given. It kept the handle, so one breakpoint moved and added
  twice moved the first.
- A note that lasts "until stopped" is active wherever it starts: its end was past i64. `transpose`
  is held to 127 steps either way, and `quantize` does nothing for a grid of 0 or under.
- A route's fixed velocity is held to 0 .. 127, and a voice manager for −5 voices has 0.
- `fade_out` fades a buffer whose header claims too many frames, as `fade_in` does.
- **The parametric EQ's dry / wet blend covers only what its filters ran on.** It took in the whole
  storage, so channels past the EQ's came back rounded in the last bit.
- `is_bypassed` on a graph node answers 1 or 0.

### Added in 2.12.0 (a delay's live settings)

- **`dhvani_delay_set_feedback` and `dhvani_delay_set_mix`.** rust-old's `DelayLine` has neither, so
  shruti rebuilds the line to move them, on every block. They clamp as `new()` does, to 0 .. 0.99 and
  0 .. 1, and refuse a NaN with `DHVANI_ERR_INVALID_PARAMETER`, the setting kept (the 2.7.2 rule). The
  ring is not touched. After them the delay gives the bits of one made with those settings.
- **The derived `DhDelayLine_set_feedback` / `_set_mix`** still store what they are given: 1.5 ran away
  to 2e37 in 20 blocks. They are the struct's accessors, not the interface.

### Added in 2.12.4 (the 2.12.x close-out sweep)

- **A refused allocation in a block or a cycle** leaves the block as it is, and the next try finds everything
  sound:
  - the reverb wrote its block past an empty vec, over whatever was behind it. It stays dry;
  - the de-esser ended the process while its sidechain grew. It leaves the block alone;
  - the convolver crashed where a channel or a partition was refused. `dhvani_conv_ensure_channels` and
    `dhvani_conv_set_ir` answer `DHVANI_ERR_OTHER` with the stream and the IR as they were, and its constructors 0. A
    channel is one allocation, so a node that asks for one in every block takes nothing where it is refused;
  - the graph (ADR 026).
- **A refused allocation in a call off the render path** is 0, or `DHVANI_ERR_OTHER` with everything as it was, wherever
  the call says so. Many crashed instead. One refused row of the offline stretch or the minimum-phase resampler gave a
  buffer of wrong samples, and wrote past another. So it is now in what makes a buffer or measures one (the
  stretch, the pitch shift, the multistage resamplers, planes, a pool, R128, the spectra), and in the constructors of the
  biquad, both EQs, the compressor, the de-esser, the multiband compressor and its sidechain, the convolver, the
  streaming resampler and stretcher, an automation lane and a graph. `tests/refused_memory.tcyr` refuses each its
  allocations one by one. `dhvani_graph_compile` answers 0 (since 2.12.8; it could end the process), and never a plan that lacks a
  table. Of the rest, 64 functions did not check theirs, 60 since 2.12.8, and do not say otherwise (roadmap, item
  16).
- **The de-esser listens to the channels it was made for.** It has a filter for each, and took the whole signal of a
  further channel for sibilance: one made for mono turned a stereo signal down by its full reduction. The
  oracle panics there.
- **A buffer counts for the frames its header claims** in `dhvani_buffer_mix`, `dhvani_convert_mono_to_stereo`, the peak,
  RMS and loudness, the spectra of a mono buffer, the PCM conversions and every graph node (ADRs 023, 024). The
  oracle's buffers cannot be marked short.
- **1 .. 1,024 channels** hold in the resamplers and the offline vocoder too, and `dhvani_buffer_resample_linear` makes
  its checks before it copies a buffer that is at the target rate already.

### Convolution streams with one block of latency (user decision, 2026-11-18)

- **The oracle's timing.** It writes a block's output only when that block completes,
  and only into the call that completed it. With zero latency this is correct only when
  every call ends on a block boundary. Otherwise some frames come back raw: with
  256-frame calls against the 512-frame block, every other call was dry.
- **`dhvani_conv_process` now streams one block behind.** Output frame t is
  `dry * x[t - B] + mix * wet[t - B]`. The dry path is delayed with the wet one so the
  two stay aligned, and the first block after construction or `reset()` is silence.
  - Every frame is processed for any host block size, and how the input is split into
    calls does not change a bit.
  - For calls that do end on block boundaries, the output is the oracle's, bit for bit,
    one block later.
- **The latency is reported** by `dhvani_conv_latency_frames` (`block_size`, or 0 for an
  empty IR), for the graph's latency compensation. The graph node
  `dhvani_conv_graph_node(conv, channels)` (2.8.2, ADR 019) asks it live, so loading or
  emptying the IR makes a compiled plan stale.
- **`dhvani_conv_render`** is the aligned, offline form. `acoustics_convolve_multiband`
  uses it.

### MIDI 1.0 → 2.0 upscaling is min-center-max (user decision, 2026-11-19, after 2.3.3)

- **The oracle's rule.** `velocity_7_to_16`, `cc_7_to_32` and `pitch_bend_14_to_32` used
  plain bit replication (`v << 9 | v << 2 | v >> 5` for velocity), which its doc comment
  calls "MIDI 2.0 spec scaling". It is not the spec's rule, and it moves every centre value:
  - velocity 64 went to `0x8102`, not `0x8000`;
  - CC 64 went to `0x81020408`, not `0x80000000`;
  - pitch bend 8192 went to `0x80020008`, not `PITCH_BEND_CENTER` (`0x80000000`). A MIDI
    1.0 bend at rest became a slight detune, and a consumer's `== PITCH_BEND_CENTER`
    test for "no bend" never matched.
- **dhvani now uses min-center-max**, the up-scaling rule in the MIDI 2.0 UMP
  specification (M2-104-UM), as its reference algorithm (`dh_miditx_scale_up`):
  - at or below the centre, a plain shift, so 0 and the centre land exactly on 0 and the
    2.0 centre;
  - above the centre, the low source bits are repeated downward, so the maximum lands
    exactly on the 2.0 maximum.
- **What changes.** Every up-scaled value except 0 and the maximum. Down-scaling is the
  spec's plain shift and is unchanged, every value still round-trips exactly, and the
  up-scalers stay strictly increasing over the whole domain.
- **Out-of-range input.** A 7-bit input of 128–255 (a valid Rust `u8`, outside MIDI 1.0)
  saturates to 127, and a 14-bit input above 16383 to 16383. The oracle let them wrap in
  `u16` / `u32`. Inputs are still masked to the Rust type width first.
- **Tests.** The oracle's 12 tests still pass unchanged: they check only round trips,
  near-maximum thresholds and the centre round trip. `upscale_is_min_center_max` pins
  the centres, extremes and hand-computed vectors either side of the centre.
  `upscale_monotone_over_the_whole_domain` covers every 7- and 14-bit value.

### Not changed (parity kept, documented)
- **clamp / noise_gate** pass NaN through, as the oracle's scalar and NEON paths do. Its
  x86 SIMD path did not, and it was inconsistent across platforms.
- **ADSR with an infinite stage time** (checked in 2.7.2). `f64_to` saturates (+Inf gives
  `INT64_MAX`), so the stage never ends, as the oracle's saturating `as u64` makes it.
- **zcr of a 0-channel buffer** is a NaN rate, the oracle's 0 / 0.

## Consequences

- **Positive:**
  - No public entry point found by the sweep aborts the process or makes a wild access
    on bad input.
  - A single bad sample cannot silence an effect for the rest of a session.
  - The fixed oracle bugs no longer reach consumers.
- **Negative:**
  - These rows are now dhvani's to keep. A future re-port or a consumer comparing
    byte-for-byte against the Rust crate must expect them.
  - The non-finite guards cost a compare per sample in a few loops, or per block in the
    filters.
- **Neutral:**
  - Convolution consumers now see one block (512 frames, about 11.6 ms at 44.1 kHz) of
    latency, and must compensate for it like any other latent node.
  - MIDI 1.0 → 2.0 up-scaled values differ from the Rust crate's (min-center-max). A
    consumer that stored the oracle's 2.0 values sees new bits for the same 1.0 input.

## Alternatives considered

- **Literal parity everywhere.** Rejected. The threat model already commits the library
  to surviving NaN input, and an abort is not "what Rust did" in any useful sense.
- **Sanitizing every sample on input.** Rejected. That costs a compare per sample on every
  path, including the clean majority, and it hides the bad samples from a caller who
  wants to see them. Guarding only the state that persists is cheaper and leaves the bad
  sample's own output visible.
