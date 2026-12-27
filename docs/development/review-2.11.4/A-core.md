# A-core: error, simd, clock, buffer, convert, g711, dop, dither, ops, routing, pan, waveform, zcr, resample, resample_hq, resample_mp, resample_rt, oversample

Base dhvani 2.11.4, probes in `probes/`: a_soft1, a_abort, a_more, a_oom, a_corr (outputs: probes/<probe>.out). Modes in a_abort / a_more / a_oom run in forked children, so "exit code 1" is
vec_get / vec_set / vec_push's _vec_die and "signal 11" is a SIGSEGV of the child.

## P-1

### A-1 (P-1, memory safety; needs a refused allocation): resample_sinc and crossfade store the whole output through an empty vec
- src/resample.cyr:99 (`out`), 103-104 (`kw`, `ks`), stores at 131, 147, 154; src/ops.cyr:34, store at 59.
- `dh_vec_zeros` answers an EMPTY 16-slot vec when alloc() refuses. Both functions take its data pointer and store
  new_frames * ch (crossfade: vec_len(a)) doubles through it with no length check: a linear heap overwrite of
  caller-chosen audio, then SIGSEGV. dhvani_resample_multistage, _min_phase, resampler_new and oversampler_new check
  exactly this (2.6.3: "every stage checks its allocation and returns 0"); these two siblings never got it.
- Smallest inputs: (a) a 5,000-frame mono buffer whose header says 1 Hz, to 48 kHz: 1.92 GB asked, under the vec cap,
  refused under a 1 GB RLIMIT_AS; (b) any call inside an alloc_push() arena that runs out (2.11.4's scenario).
- Expected 0. Actual, a_abort mode 7 and 20:
  `== mode 7` / `  exit code 0` / `  signal 11`; `== mode 20` / `  exit code 0` / `  signal 11`; mode 10 (multistage, same
  input) `resample_multistage 0`.
- a_oom sweep (22 arena sizes 64 B .. 1.5 MB, 1000 stereo frames):
  `resample_sinc: refused(0) 0  false header 0  sound 10  exit(1) 0  SIGNAL 12 ... largest arena: signal 13499`
  `crossfade: refused(0) 0  false header 0  sound 10  exit(1) 0  SIGNAL 12 ... largest arena: signal 13499`
  `resample_multistage: refused(0) 10  false header 0  sound 8  exit(1) 0  SIGNAL 4 ... largest arena: signal 302`
- Siblings that abort (exit 1) instead of overwriting, same missing check: resample_sinc_scalar, buffer_resample_linear,
  routing_apply (each `exit(1) 10`), stereo_to_mono (vec_push, `exit(1) 10`), routing_new + set_gain (`exit(1) 6`);
  a_abort modes 8, 9, 14 give `vec: index out of bounds` / `exit code 1`.
- Repair: after each dh_vec_zeros, `if (vec_len(v) != n) { return 0; }`, as resample_hq does. (The crashes at arenas
  under ~500 B are the 32-byte headers' own alloc(); separate, library-wide, not counted here.)

### A-2 (P-1, process abort on VALID input): three size-growing converters pass the vec cap (2^28 slots) with no check
- src/routing.cyr:111 + 127 (routing_apply), src/convert.cyr:195-207 (mono_to_stereo), 126-137 (f32_to_i24_packed).
- Every input below is an ordinary long recording; the resamplers return 0 for the same condition
  (`new_frames > VEC_CAP_MAX / ch`). rust-old allocates and succeeds.
- a_more modes 1-3:
  `mono frames (11 min 39 s at 48 kHz) 33554433` / `vec: index out of bounds` / `exit code 1`   (routing_apply, 1 -> 8)
  `mono frames (46 min 36 s at 48 kHz) 134217729` / `vec: capacity overflow` / `exit code 1`    (mono_to_stereo)
  `samples (15 min 32 s of 48 kHz stereo) 89478486` / `vec: capacity overflow` / `exit code 1`  (f32_to_i24_packed)
  mode 4, same class in the resampler: `resample_sinc 1 -> 48 kHz past the cap 0`.
  By the same arithmetic stereo -> 5.1 through routing_apply aborts past 15 min 32 s.
- Repair: test `frames > VEC_CAP_MAX / out_ch` (len > cap/2, len > cap/3) up front and return 0; build the output with
  one dh_vec_zeros of the exact size, checked, instead of vec_push (which also keeps every outgrown copy).
- Siblings checked: planar_to_interleaved has the same shape (planes summing past the cap; read, not run);
  interleaved_to_planar, stereo_to_mono, downmix_5_1, i24_packed_to_f32 never grow past their input: ok for the cap.

### A-3 (P-1 abort, bad scalar arguments): routing_new accepts any size and keeps an empty gain vec behind it
- src/routing.cyr:11-17. `outputs * inputs` may wrap, or pass 2^28, or be refused: gains is then empty while
  inputs / outputs keep the asked numbers, so the bounds tests in set_gain (:24) and gain (:37) pass and vec_set/vec_get
  exit(1). dhvani_routing_identity(16385) aborts by itself.
- a_abort modes 1-3: `identity(16384) ok 2` / `vec: index out of bounds` / `exit code 1`;
  `new(2^32, 2^32) handle 1` / `inputs 4294967296` / `vec: index out of bounds` / `exit code 1`; gain(0,0) the same.
- Also mode 4: a 0-input matrix on a 0-channel buffer. apply() clamps frames to the storage only `if (in_ch > 0)`, and
  silence(0, frames) accepts any frames: `silence(0,2^28) handle 1` / `vec: index out of bounds` / `exit code 1`.
- Negative counts also give a handle (ADR 005 has them refused).
- Repair: refuse inputs or outputs < 0, and `inputs > 0 && outputs > VEC_CAP_MAX / inputs`, and a short gains vec, with 0
  (identity too); in apply treat in_ch == 0 as 0 frames, or size-check as in A-2.

### A-4 (P-1 abort / memory exhaustion, bad buffer shape): a channel count with no storage behind it
- src/convert.cyr:153, src/waveform.cyr:69: `while (c < ch) vec_push(.., vec_new())` runs on the header's channel count
  before anything looks at the storage. silence(2^40, 0, rate) and from_interleaved(empty vec, 2^40, rate) are valid
  handles, so both functions allocate 152 bytes a "channel" until memory is gone, then exit(1).
- a_abort modes 5, 6 (400 MB limit): `silence(2^40 ch, 0 frames) handle 1` / `vec: alloc failed` / `exit code 1`, both.
- rust-old's count is a u32, so it is bounded but not small; dhvani has no maximum at all, although
  DHVANI_ERR_INVALID_CHANNELS's comment says "zero / exceeds max".
- Repair: one documented channel maximum refused by silence() and from_interleaved() (closes the class for every
  module that allocates per channel), or bound the loops by the storage.
- Siblings checked: zcr (returns 0 on < 2 frames), the resamplers, oversampler_new and resampler_new at 2^26 channels
  (modes 16, 17: 0), pan, fades: ok.

## P-2

### A-5: normalize_to_lufs destroys the buffer for a bad target, and can report success
- src/ops.cyr:148-150. target_lufs is unchecked; the gain is applied before anyone can see it is not finite.
- a_soft1 section B (96,000-sample tone): `ret NaN target NaN` / `non-finite samples of 96000 96000`;
  `ret +Inf target +Inf` / `non-finite samples of 96000 96000`;
  `ret target 7000 7016.005024642` / `ret is finite (= documented success) 1` / `non-finite samples of 96000 96000`;
  -Inf silences the buffer (`peak after -Inf 0.000000000`) and returns -Inf.
- Doc: "callers test dhvani_is_finite (finite == success)"; NaN is the error, which should leave the buffer alone.
- Repair: compute gain_lin first; if target_lufs or gain_lin is not finite, return NaN with the buffer untouched.
- rust-old does the same arithmetic; not in ADR 005. Sibling to check in the dsp group: dhvani_dsp_normalize's target.

### A-6: routing_set_gain stores a NaN or Inf gain (sibling of the known pan find)
- src/routing.cyr:22-31. Returns 1 (success), and every later apply() is non-finite.
- a_soft1 A: `set_gain(0,0,NaN) returns 1` / `gain(0,0) now NaN` / `non-finite outputs of 200 100`;
  `set_gain(1,1,+Inf) returns 1` / `Inf: non-finite outputs on SILENCE of 200 100`.
- Repair: return 0 (the function's own refusal) for a gain that is not finite, gain unchanged.
- Other parameter setters in the group: saturator_new / set_drive refuse NaN (`sat new(NaN) 0`, `set NaN -1`); clock
  set_tempo zeroes one; clock_with_tempo is A-12; dither takes an integer (A-10).

### A-7: noise_shaped dither: one bad sample makes the rest of the buffer non-finite
- src/dither.cyr:62-70. `error = quantized - shaped` keeps the NaN for every later sample of the call; there is no
  other state, but the call is usually a whole file.
- a_soft1 C (1000 samples of 0.25, sample 10 bad): `NaN at 10: non-finite outputs of 1000 990`;
  `Inf at 10: non-finite outputs 990`; `1e305 (finite) at 10: non-finite outputs 990`; `tpdf same: non-finite 1`.
- rust-old does the same, but ADR 005's group 2 is this case, and 2.8.3 fixed the identical "one NaN made the rest of its
  block non-finite" in the oversampler.
- Repair: after computing error, set it to 0 when it is not finite (the bad sample's own output stays visible).

### A-8: buffers whose header claims more than the vec holds are made and passed on
- src/buffer.cyr:129-132 (silence), 195-200 (clone), 227-237 (mix), 257-286 (resample_linear); src/ops.cyr:70.
- (a) After a refused allocation silence, clone and mix return a handle with the asked frames over an empty vec, against
  silence's own comment ("the header must never claim more samples than the vec holds"). a_abort 13, 12, 18:
  `silence handle 1` / `frames 20000000` / `samples 0`; `clone frames 32000000` / `clone samples 0`;
  `mix frames 32000000` / `mix samples 0`. a_oom: `silence|clone|mix: refused(0) 0  false header 10`.
- (b) From a header past its storage: mix takes max_frames from the header unclamped, and resample_linear multiplies it
  (frames * target_rate wraps). a_soft1 F, 10 stereo frames with frames set to 3e14:
  `resample_linear(frames=3e14) handle != 0 1` / `  frames -91762904165748` / `  samples 0`; `resample_sinc same 0`;
  `mix frames 300000000000000` / `mix samples 0`; frames -5 gives a handle with `  frames -4`.
- Repair: return 0 when dh_vec_zeros / dh_vec_copy came back short; clamp each input's frames to its storage in mix;
  give resample_linear dh_resample_rates_ok (see A-13).

### A-9: resample_sinc allocates its kernel rows by the rate ratio, not by the taps a buffer can have (leak)
- src/resample.cyr:101-104. The rows are 2 * ceil(half / ratio) + 1 slots each, but at most `frames` taps are ever valid.
  The bump allocator never returns them. Same shape as 2.8.3's "784 MB at 768 kHz -> 1 Hz" in the streaming resampler.
- a_soft1 I, a 10-frame mono buffer: `768 kHz -> 1 Hz, 10 frames, DRAFT: bytes allocated 49152128` / ` frames out 1`;
  `multistage same: bytes 80928`. At BEST the same formula gives 786 MB a call (computed, not run).
- Repair: size both rows min(max_kernel_len, frames).

### A-10: dither's target_bits is never checked
- src/dither.cyr:31, 53. `1 << (target_bits - 1)` takes the count mod 64, so 65 is a 1-bit step (full-scale noise) and 0
  or a negative count is no dither at all. rust-old's `1_u64 <<` panics there in a debug build, so ADR 005 wants it defined.
- a_soft1 D: `tpdf 16 peak 0.000029271`; `tpdf 65 peak 0.959161228` (input: silence); `tpdf 0 peak 0.000000000`;
  `shaped 65 of 0.25: out0 -0.000000000` / ` peak 2.000000000`.
- Repair: outside 1..64, return DHVANI_ERR_INVALID_PARAMETER with `out` untouched. (64 itself: `1 << 63` is negative as an
  i64, so the step is -2^-63; harmless, but use f64_pow or cap at 53 / 63.)

### A-11: oversampler_new still crashes when memory runs out, though its comment says it cannot
- src/oversample.cyr:143, 152-187 (new), 213, 245 (new_min_phase). "every allocation is checked: a failure returns 0, never
  a store through null (2.6.3)": the checks run after ALL of a group's allocations, and the taps vec
  (dh_rsm_halfband / dh_rsm_iir_halfband: vec_new, and alloc(16) for kq), the per-channel vec_new and `os` are not checked.
- a_oom (2 channels, max_block 64, 4x, DRAFT):
  `oversampler_new(4): refused(0) 7  false header 0  sound 10  exit(1) 0  SIGNAL 5 ... largest arena: signal 13499`
  `oversampler_new_min_phase(4): refused(0) 4 ... sound 11  exit(1) 0  SIGNAL 7 ... largest arena: signal 5265`.
  plc_new and dop_new, which check each one, never crash (`SIGNAL 0`).
- Repair: check each allocation where it is made (vec_new results included), or narrow the comment. (Which store
  faulted was not isolated; the unchecked ones above are from reading.)

## P-3

### A-12: clock: with_tempo skips set_tempo's check; the position can go negative
- src/clock.cyr:33 stores any bpm. a_soft1 E: `with_tempo(+Inf): tempo +Inf` / ` samples_per_beat 0.000000000` /
  ` position_beats at 0 NaN`; `with_tempo(NaN): tempo NaN`; `set_tempo(+Inf): tempo 0.000000000`. samples_per_beat 0 is a
  finite "answer" a caller divides by. rust-old's with_tempo has the same gap.
- src/clock.cyr:63-69, 82: the u64 position can be negative here. `advance(-100) from 0: position -100` / ` pts_us -2083`;
  `seek(1e300): position 9223372036854775807` / ` then advance(1): position -9223372036854775808`.
- Repair: route with_tempo through set_tempo; ignore a negative advance and saturate the sum.

### A-13: resample_linear and fade_out disagree with their siblings and ADR 005
- ADR 005 Shapes: a header past its storage is "clamped (.. fades) or refused (resample)". Rates: "both resample paths"
  refuse a source above DH_MAX_SAMPLE_RATE; if that means the two sinc paths, resample_linear is at least undocumented.
- src/buffer.cyr:244-258: resample_linear pads with zeros instead, and takes any source rate.
  `resample_linear(frames=100 of 10): frames 109` / `resample_sinc(frames=100 of 10) 0`;
  `source rate 1 MHz: resample_linear handle 1` / `  resample_sinc 0`.
- src/ops.cyr:112: fade_out returns without fading where fade_in clamps and fades (both return 0).
  `frames 100 over 10 samples: fade_out(10) sample 9 1.000000000` / `  fade_in(10) sample 0 0.000000000`.
- Repair: call dh_resample_rates_ok in resample_linear; in fade_out clamp frames to the storage and fade its end.

### A-14: silence takes a negative sample rate; pool_new fills itself with null handles
- ADR 005: "Negative channel counts, sample rates, frame counts .. are refused". src/buffer.cyr:122-134 tests the other two.
  a_soft1 G: `silence(2,4,-48000) != 0 1`; `pool_new(3,-1,..) available 3` / `acquire 0`.
- Repair: refuse a negative rate in silence (0 stays, as rust-old's release build); pool_new returns 0 when silence does.

### A-15: simd_biquad_stereo leaves a NaN in the caller's state; its _scalar form aborts on short vecs
- src/simd.cyr:595-602: after one NaN sample the next, silent, block is non-finite for good:
  `simd_biquad_stereo: next (silent) block non-finite of 16 8`. dhvani_biquad_process scrubs around the raw kernel; the
  public wrapper neither scrubs nor says so.
- src/simd.cyr:605-610: `biquad_stereo(1 coeff) -7`, then the scalar form: `vec: index out of bounds` / `exit code 1`.
- Repair: a line in the doc comment (or the scrub), and the same two length checks in the _scalar form.

## Checked and sound
- resample_hq's 2.7.1 interior / edge split (dh_rsm_decimate, dh_rsm_interpolate) against a naive per-frame form I wrote:
  400 random shapes, 1-3 channels, 1-60 frames, 1-13 or designed taps, NaN / Inf / -0 / 1e308 samples, random nm:
  `samples compared 36162` / `mismatches 0`.
- Streaming vs offline resampling, bit for bit, both plans, 13 rates (701 Hz .. 768 kHz, same rate included), random
  max_block / push / pull / process / prime, and again after reset(): linear `samples 193926 mismatches 0`, low-latency
  `samples 429764 mismatches 0`, 0 bytes allocated in any call. process(a, a) at the same rate works in place.
- The direct G.711 i16 loops: all of -35000..34999 against the codecs, both laws, both ways, canary past the end, short dst, in
  place: 0 mismatches; f32 -> law equals f32 -> i16 -> law with NaN / Inf in; round-trip error never above |x|/32 + 16.
- Storage clamps of 2.7.2 (convert, zcr, routing, waveform): 300 random buffers with the frames field below and above the
  storage against naive forms: `mismatches 0`.
- dh_wrap01: 200,000 random bit patterns: always in [0, 1), identity on [0, 1), x - 1 on [1, 2); -0 and -5e-324 give 0.
- SIMD kernels against _scalar, 300 rounds, lengths 0-139, dst shorter and longer than src, bad samples, NaN and crossed
  bounds: `mismatches (300 rounds) 0`. f64v_* appears only in dh_simd_row_* and the 2-lane biquad kernel (n = 2).
- resample_sinc vs _scalar on 60 random conversions (DRAFT and GOOD): worst difference below 1e-12.
- Oversampler: 60 random configurations (2x/4x, FIR/IIR), max_block 1-70 vs 512 and again after reset: 0 mismatches,
  0 bytes. Saturator at +-1e308 with drive 100: +-1.0.
- 0 bytes: pan_set_pan x1000; plc receive / conceal and dop pack / idle x200.
- dop.cyr read whole against ADR 021: size arithmetic divides, refusals precede writes. No find.

## Suspicions not proven, and notes
- dhvani_dop_unpack in place (dst == src) returns 4 frames with wrong bytes (`in place round trips 0`). The doc promises
  nothing about overlap, so not a find; one sentence would help, since the G.711 and simd converters do work in place.
- pool_release twice puts one buffer in the pool twice (`double release: two acquires alias 1`). Rust's move forbids it;
  caller bug, but silent cross-talk.
- Integer PCM slots outside the type's range: i24_packed reads a byte slot of -1 as a whole-word mask
  (`bytes (-1=0xFF),0,0x40 -0.000000119` vs `0.500030398` for 0xFF), where i8, i24 and G.711 mask to the width.
- `alloc(sizeof(..))` for handles is unchecked nearly everywhere: with an arena under ~500 bytes every constructor except
  plc_new and dop_new stores through null (a_oom's remaining signals). Library-wide; one decision, not a find per function.
- planar_to_interleaved past the cap (A-2's shape): by reading only.
