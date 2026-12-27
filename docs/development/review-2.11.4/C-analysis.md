# C-analysis: analysis, fft, loudness, dynamics, stft, chroma, key, onset, beat, meter, stretch, stretch_rt

The copy used (its dist and the twelve src files are byte-identical to the real tree's). Probes are in
`probes/` (shared helpers in `cu.cyr`), output lines below are copied from them.

**Parity note.** C-1, C-2, C-4, C-6, C-7, C-9, C-11, C-12 and C-13 are also in rust-old: I compared
the code (nothing Rust was run). None is recorded as deliberate in an ADR, a comment, a test or the
CHANGELOG. ADR 005 group 3 ("where the oracle is simply wrong") is the place to record a fix; C-4
breaks the port's own ADR 005 rule on bad samples. C-3, C-5, C-8 and C-10 come from the port
(f64 widening, abort and allocation rules). C-16 is in code with no oracle.

---

## C-1 (P-1) `measure_r128` reads about 4 LU low on stereo, and the normaliser follows it

- **Where:** `src/loudness.cyr:81` (second offset), `:148-158` (channel mean), `:58` (shelf centre);
  consumer `src/ops.cyr:142`.
- **What:** three independent errors against BS.1770 / EBU R128, the module's stated reference:
  1. **The -0.691 offset is applied twice.** Block values already carry it (line 162);
     `lufs_from_blocks` turns them back into power with 10^(L/10) and subtracts 0.691 again. So
     integrated and short-term sit exactly 0.691 LU under momentary on a steady tone. The relative
     gate moves with it (-10.691 LU).
  2. **Channels are averaged, not summed.** BS.1770 sums G_i * z_i over the channels. The mean loses
     10 log10(channels): 3.01 LU for stereo, 6.99 for 5.0. There are no surround weights (1.41) and
     no LFE exclusion either.
  3. **The K-shelf is centred wrong.** 1681 Hz is the pole frequency of BS.1770's own shelf form; the
     cookbook shelf in `biquad.cyr` takes the half-gain frequency, 1500 Hz for the same curve. Short
     by 0.26 dB at 997 Hz and 0.49 dB at 1.5 kHz. With 1500 Hz my model of both filters stays
     within 0.05 dB of the BS.1770 table from 38 Hz to 10 kHz (computed in Python, not in the port).
- **Smallest input:** 2 s of a stereo 997 Hz sine at -20 dBFS.
- **Expected / actual:** EBU Tech 3341 case 1: I = M = S = -23.0 +-0.1; got -26.95 / -26.26 / -26.95.
- **Probe `cl`:**
  ```
  mono 997 Hz 0 dBFS   (BS.1770: -3.01)  I -3.957461 M -3.266783 S -3.957461 LRA 0.003098
  3341 case 1: stereo 1 kHz -23 dBFS, 20 s (I=M=S -23.0 +-0.1) I -26.952651 M -26.261650 S -26.952650 LRA 0.000000
  3341 case 2: stereo 1 kHz -33 dBFS, 20 s (I=M=S -33.0 +-0.1) I -36.952651 M -36.261650 S -36.952650 LRA 0.000000
  3341 case 3: -36/-23/-36 (I -23.0) I -26.973223 M -39.261650 S -39.952650 LRA 0.000000
  normalize_to_lufs(-23): gain dB (the tone is -20.0 LUFS by BS.1770, so -3.0) 0.957461
  ```
  **Probe `cx`:** `997 0.434799`, `1500 1.550904`, `2000 2.660671` (the table filter gives 0.691,
  2.036, 3.071), and Tech 3341 case 6 (5.0): `I -31.327739` where -23.0 is expected.
- **Refuted?** Not documented; `overview.md` and the README say "EBU R128 (K-weighting, gating, LRA)".
  The suites cannot see it: they accept -20..0 for a -6 dBFS sine and -6..-1 for a 0 dBFS one, and
  `high_rate.tcyr` compares rates with each other. rust-old's CHANGELOG entry "averaged in linear
  power domain per EBU R128 spec" shows the spec was the intent.
- **Repair:** keep block power (not LUFS) through the gates and apply -0.691 once; sum the channels,
  with weights 1 / 1.41 / 0 where the layout is known; shelf at 1500 Hz, or BS.1770's own design.
  Pin Tech 3341 cases 1-6. Every reading moves by about +4 LU in stereo, so it needs an ADR 005 row.
- **Siblings:** `dhvani_analysis_loudness_lufs`, `dynamics_lufs` and the level meter also average the
  channels, but are documented as simplified and unweighted. They apply the offset once.

## C-2 (P-1) The spectrum of a stereo buffer is taken over the interleaved samples

- **Where:** `src/fft.cyr:396` (`dhvani_fft_spectrum`), `src/analysis.cyr:138`
  (`dhvani_analysis_spectrum_dft`); through them `chroma.cyr:77` and `key.cyr` `dhvani_key_detect`.
- **What:** both read `samples[i]` for i < window whatever the channel count, and scale bins by the
  buffer's rate. With 2 channels every frequency reads at half its value, and what differs between
  the channels appears mirrored at (rate - f) / 2. `stft.cyr` (so onset and beat) reads channel 0.
- **Smallest input:** a 1000 Hz tone in 2 channels, window 4096.
- **Probe `cs`:**
  ```
  fft mono          bins 2048 non-finite 0 dominant 1001.293945 res 10.766602 centroid 1000.218237 rolloff.95 1012.060547
  fft stereo L=R    bins 2048 non-finite 0 dominant 495.263672 res 10.766602 centroid 1224.205236 rolloff.95 506.030273
  fft stereo L only bins 2048 non-finite 0 dominant 495.263672 res 10.766602 centroid 11024.984278 rolloff.95 21554.736328
  fft stereo L=-R   bins 2048 non-finite 0 dominant 21554.736328 res 10.766602 centroid 20825.790883 rolloff.95 21554.736328
  dft stereo(512)   bins 256 non-finite 0 dominant 516.796875 res 86.132812 centroid 3148.503833 rolloff.95 516.796875
  ```
  Keys, 8 keys synthesised from their own Krumhansl profile:
  ```
  mono right 8 of 8
  stereo L=R right 8 of 8
     C minor read as F minor
     C major read as F major
     A major read as F major
  stereo L only right 0 of 8
  ```
  (L = R survives because an octave shift keeps the pitch class.)
- **Refuted?** No comment says "mono only", and 0 channels is refused as if channels mattered. The
  README's own example calls `dhvani_fft_spectrum(mixed, 4096)` on a 2-channel mix. All the analysis,
  fft, chroma and key tests use mono.
- **Repair:** read channel 0 with a stride, as `stft.cyr` does (or the channel mean), clamped to
  frames. Mono output keeps its bits. A stereo regression test per entry point.

## C-3 (P-2) One finite sample above about 1.3e154 latches the level meter

- **Where:** `src/meter.cyr:341-347` (`dhvani_meter_level_process`), then `compute_lufs`.
- **What:** the guard skips only NaN and Inf. The square of a finite 1e160 is +Inf, and it goes into
  the cumulative `rms_sum` (Inf until `reset()`) and into a LUFS block. With an Inf block the relative
  gate is Inf, nothing passes it, and LUFS reads -200 for the next 1500 blocks (10 min). This is the
  failure ADR 005 records as fixed for +Inf; the f64 widening brought it back (an f32 cannot do it).
- **Probe `cm`** (first sample, then 60 s of clean tone):
  ```
  after 61 s peak 0.100000 rms 0.070711 lufs -23.701306 hold 0.100000        <- first sample Inf
  after 61 s peak 0.100000 rms +Inf lufs -200.000000 hold 0.000000           <- first sample 1e160
  after 61 s peak 0.100000 rms +Inf lufs -200.000000 hold 0.100000           <- first sample 1e300
  ```
- **Repair:** test the exponent against a bound well below overflow instead of "all ones" (as the IIR
  halfbands' 2^512 rule, but lower, about 2^480, so that a sum of many squares stays finite too).

## C-4 (P-2) One NaN in a file makes `measure_r128` ignore everything after it, and the normaliser boost by 30 dB

- **Where:** `src/loudness.cyr:53-64` (`apply_k_weighting`), through `dhvani_biquad_process`.
- **What:** the biquad clears a non-finite state at the end of the block. Here the block is the whole
  file, so every filtered sample after the bad one is NaN and every later 400 ms block reads -Inf. The
  answer is -Inf, or a finite number for only the part before the NaN, with no error. The level meter,
  the convolution and the vocoder all read such a sample as 0.
- **Probe `cl`:**
  ```
  clean         I -23.957494 M -23.266783 S -23.957501 LRA 0.003098
  NaN at frame 0 I -Inf M -Inf S -Inf LRA 0.000000
  -40 for 5 s then -10 for 5 s       I -14.084817 M -13.261650 S -13.952650 LRA 0.000000
  the same with a NaN at 5 s, ch 0   I -43.952655 M -Inf S -Inf LRA 0.000000
  ```
  **Probe `cx`,** `normalize_to_lufs(buf, -14)` on that file:
  ```
  clean:   gain 0.089632 dB, peak after 0.319508
  one NaN: gain 29.957487 dB, peak after 9.951174
  ```
- **Repair:** zero non-finite samples in the K-weighting's own copy before the filters. A 1e300 sample
  gives `I +Inf`; the bound of C-3 would cover both.
- **Siblings** (stateless, so only their own answer is spoiled): C-11's LUFS, C-12.

## C-5 (P-2) A channel count larger than the data aborts, crashes or over-allocates

- **`dhvani_analyze_dynamics`, `src/dynamics.cyr:148`:** past 2^28 channels `dh_vec_zeros` gives an
  empty vec, and the first `vec_set` is `exit(1)`. Public constructors alone reach it:
  `dhvani_buffer_from_interleaved(vec_new(), 0x10000001, 48000)` is accepted.
  Probe `cd 1`: `from_interleaved(empty, 2^28 + 1 channels) handle 1` / `vec: index out of bounds` / `[exit 1]`.
- **`dhvani_loudness_measure_r128`, `src/loudness.cyr:58, 61`:** makes two filters with a heap state per
  claimed channel before it looks at the storage. 10 samples with a channels field of 2^20 allocate
  64 MB; a field of 2^40 ends in a SIGSEGV.
  Probe `cd 2`: `bytes allocated 67109200` / `channels field 2^40:` / `[exit 139]`.
- **`dhvani_meter_bank_new(2^40)`, `src/meter.cyr:124`** (and `dhvani_meter_shared_bank`): pushes a
  meter per slot until memory ends. Probe `cd 3`: `meter_bank_new(2^40):` / `[exit 139]`.
  `dhvani_meter_level_new(2^40, 48000)` refuses (probe `cm`), so the rule exists next door.
- The two crashes were run under a 2 GB address limit the probe sets itself, to spare the machine.
  Without it they take memory until the system refuses or `vec_push` exits at 2^28 (by reading).
- **Repair:** `measure_r128`: 0 when channels > the vec's length. `analyze_dynamics`: no channels past
  the vec cap. `meter_bank_new`: 0 when capacity > `VEC_CAP_MAX`.
- **Siblings checked:** stft, onsets, tempo, stretch, pitch shift, `stretcher_new`, fft and key all
  survive a 2^40 channels field (probe `cd 4`).

## C-6 (P-2) `detect_tempo` answers bpm = +Inf with confidence 1.0

- **Where:** `src/beat.cyr:180-209`.
- **What:** `min_lag` truncates to 0 when max_bpm is NaN, negative, infinite, or over 60 x rate / 512.
  Lag 0 of an autocorrelation is its maximum, so best_lag = 0 and bpm = x / 0. The rate alone does it
  on valid input: at 1600 Hz a normal 60..200 search has min_lag 0.
- **Probe `cb`:**
  ```
  max_bpm NaN  bpm +Inf confidence 1.000000 beats 0
  max_bpm -5   bpm +Inf confidence 1.000000 beats 0
  max_bpm 6000 bpm +Inf confidence 1.000000 beats 0
  sr 1600, 120 bpm   bpm +Inf confidence 1.000000 beats 0
  ```
- **Repair:** raise `min_lag` to at least 1; return the zero result (or 0) for a NaN or max_bpm <= 0.

## C-7 (P-3) The tempo's confidence is always exactly 1.0

- **Where:** `src/beat.cyr:92-113, 210`. `best_val` and `max_val` are the same maximum over the same
  lags, so their ratio is 1 whenever there is a result. The doc says "confidence of the BPM estimate,
  0.0..1.0". It cannot flag the readings that are wrong.
- **Probe `cb`:**
  ```
  white noise 8 s    bpm 184.570312 confidence 1.000000 beats 25
  steady 440 Hz 4 s  bpm 86.132812 confidence 1.000000 beats 6
  click 150 bpm 74.898098 confidence 1.000000 beats 10
  click 180 bpm 60.092660 confidence 1.000000 beats 8
  ```
  (70, 90, 100 and 120 BPM read right to 1%; 128 and 150 read as half, 180 as a third: the lag is a
  whole number of 11.6 ms hops, with no interpolation. That is the oracle's algorithm.)
- **Repair:** divide by the lag-0 energy (the normalised autocorrelation); correct the doc if it stays.

## C-8 (P-2) `meter_level_process` allocates on the audio path

- **Where:** `src/meter.cyr:363` (`vec_push(lufs_blocks, ..)`), vec made at 16 slots in `level_new`.
- **What:** rule 3, and `docs/guides/rt-safety.md`'s table of types with "no alloc in hot path", which
  lists `LevelMeter`. The vec doubles inside `process()` 7 times over 10 minutes. It is bounded (it
  ends at 2048 slots), so this is a latency and contract defect, not a leak.
- **Probe `cm`:** `block 17 allocated 256`, `block 33 allocated 256`, ... `block 1025 allocated 8192`.
- **Repair:** `vec_with_capacity(DH_METER_MAX_LUFS_BLOCKS + 1)` in `level_new`.

## C-9 (P-3) The peak hold drops below the block's own peak

- **Where:** `src/meter.cyr:386-400`. When the block's peak does not exceed the hold, the hold is
  multiplied by 0.9995^frames and not compared with the peak again. A steady level alternates.
- **Probe `cx`** (peak/hold):
  ```
  block 512: 0.500000/0.500000 0.500000/0.387046 0.500000/0.500000 0.500000/0.387046 ...
  block of 1.0 then of 0.95 (4800 frames): peak -0.445528 dB, peak hold -20.851348 dB
  ```
- **Repair:** hold = max(peak, hold x decay). The doc's "decays when not exceeded" describes the code,
  and `tests/meter.tcyr`'s bit-for-bit reference loop copies it, so both change.

## C-10 (P-2) Finite samples past about 1e154 give NaN spectra

- **Where:** `src/fft.cyr:408`, `src/analysis.cyr:143`, `src/stft.cyr:123`: sqrt(re^2 + im^2) with
  unscaled squares. Stateless: the call's own answer only. f32 samples could not overflow it.
- **Probes `cs`, `cb`:**
  ```
  fft tone * 1e160 (every sample finite) bins 2048 non-finite 504 dominant 22039.233398 ...
  fft 1e300 at 100  bins 2048 non-finite 2048 dominant 22039.233398 ... centroid NaN
  tone * 1e160   frames 169 with non-finite bins 169
  ```
- **Repair:** `f64_hypot`, as `dh_pv_analyze` has it. It may round differently, so it moves last bits;
  or fall back to it only when the sum of squares is not finite, which keeps every ordinary bit.

## C-11 (P-3) `analyze_dynamics` on silence, on a silent channel, and with one NaN

- **Where:** `src/dynamics.cyr:283-299, 311`.
- **What:** `dynamic_range_db` is -Inf - -Inf = NaN for a silent or empty buffer and +Inf when one
  channel is silent; the crest factor beside it returns 0 for a silent channel. One NaN sample makes
  LUFS -Inf ("silent") on a loud buffer. A negative frames field is reported back as the frame count.
- **Probe `cd 0`:**
  ```
  R silent     ch 2 frames 4800 peak 0.500000 ... lufs -12.735045 range +Inf
  silence      ch 2 frames 480 ... crest0 0.000000 lufs -Inf range NaN
  NaN at 9     ch 1 frames 4800 peak 0.500000 tp 0.500000 rms0 NaN crest0 0.000000 lufs -Inf range NaN
  frames -7    ch 2 frames -7 ...
  ```
- **Repair:** mean over the channels that are not silent, 0 when none is; clamp the count at 0; decide
  whether a NaN counts as silence in the sums (the meter's rule) and document it.

## C-12 (P-2) `suggest_gain` returns NaN, outside its documented 0.1..10

- **Where:** `src/analysis.cyr:186-190`. One NaN sample, or a NaN target, passes both the RMS test and
  the clamp. Applied, it turns the whole buffer NaN. jalwa calls this one (`jalwa/src/playback/dsp.cyr:76`).
- **Probe `cs`:** `suggest_gain target NaN NaN` / `suggest_gain one NaN sample NaN` (clean: `0.354191`).
- **Repair:** 1.0 (its answer for silence) when the RMS or the target is not finite.

## C-13 (P-3) `range_lu` is not the LRA of EBU Tech 3342

- **Where:** `src/loudness.cyr:107-118, 220`. LRA is defined on 3 s windows with a -20 LU relative gate.
  Here it uses the 400 ms blocks left by the integrated measure's -10 LU gate, so a programme whose
  quiet part is over 10 LU down reads as having no range.
- **Probe `cl`:** `3342 case 1: -20/-30 (LRA 10 +-1) ... LRA 10.000000`, `case 2 ... LRA 5.000000`,
  `3342 case 3: -40/-20 (LRA 20 +-1) I -23.985021 M -23.261650 S -23.952650 LRA 0.000000`.
- The accessor's comment does say "of the gated blocks", but names it LRA, as `overview.md` does.
- **Repair:** 3 s windows and a -20 LU gate; or a doc that says it is not Tech 3342's.

## C-14 (P-3) `spectrum_dft` accepts a window <= 0, and both spectra a negative channel count

- **Where:** `src/analysis.cyr:122-130`, `src/fft.cyr:375`.
- **Probe `cs`:**
  ```
  dft window 0      bins 0 non-finite 0 dominant NaN res +Inf ...
  dft window -8     bins 0 non-finite 0 dominant -0.000000 res -5512.500000 ...
  fft channels -1   bins 32 non-finite 0 dominant 689.062500 ...
  ```
  Window 0 is the oracle's 0 / 0. Negative sizes and counts are "refused" by ADR 005's shapes rule.
- **Repair:** 0 for window_size < 1 and for channels < 1.

## C-15 (P-3) `docs/guides/rt-safety.md:48` still gives the pre-2.7.0 scratch

- It says the offline stretch allocates "O(window + output) scratch per call". Since 2.7.0 the scratch
  is O(window) beside the output (ADR 008's 2.7.0 section, `tests/stretch.tcyr`
  `scratch_is_window_sized`). By reading; there is nothing to run.

---

## C-16 (P-2) Near a 4x speed-up, a short sound between two frames is lost, transients on or not

- **Where:** `src/stretch_rt.cyr:55-63` and `dh_str_pump` at `:454` (hop = N / 4 / pv), claim at ADR 009:60-61 and in
  `set_stretch`'s doc: the product is limited to 0.25..4 "so the analysis hop never passes the window
  and no input goes unanalysed".
- **What:** at stretch x pitch = 0.25 the hop equals the window, and a Hann window is 0 at its edges.
  Input halfway between two frame centres is multiplied by about 0 in both. A click there is gone. At
  0.27 and 0.3 the same dip is narrower. A steady tone does not show it, which is what the tests use.
- **Smallest input:** one 128-sample burst (peak 0.8), window 2048, ratio 0.25, centred 1024 samples
  past a frame centre. Expected about the level it has elsewhere (0.53); got 0.000003.
- **Probe `cy`** (output peak, burst 0, 256, .. 2048 samples past a frame centre):
  ```
  0.25           0.530440 0.396530 0.136882 0.012072 0.000003 0.012467 0.136582 0.395456 0.530440
  0.25 transients 0.521111 0.506001 0.472289 0.421026 0.364017 0.012402 0.134931 0.384883 0.521111
  0.3            0.300052 0.527539 0.468378 0.211131 0.034953 0.012474 0.136816 0.391308 0.520661
  0.5 transients 0.781682 0.738367 0.772132 0.781170 0.781682 0.738367 0.772132 0.781170 0.781682
  pitch 0.25       0.531952 0.400317 0.137963 0.012179 0.000003 0.012474 0.136582 0.395456 0.531952
  pitch 0.25 trans 0.532575 0.516934 0.482341 0.429841 0.371516 0.012423 0.135277 0.386532 0.532575
  ```
  `set_transients` promises attacks "as they were played"; 1280 past a centre one plays 36 dB down.
  At 0.5 with transients on, every position keeps its level. (At 0.5 with them off, the lower peaks
  are the documented smear.)
- **Severity:** wrong level on valid input, but only at the edge of the range (seen at 0.25-0.3, not
  at 0.5; nothing between was run), so P-2. ADR 009 rejects a twin frame for the *detector* and does
  not mention this loss.
- **Repair:** a synthesis hop of N/8 when pv is under about 0.5 (analysis hop at most N/2); or state the
  limit in ADR 009 and the setters' docs and correct "no input goes unanalysed".

---

# Checked and sound

- **The 2.7.0 offline driver.** Lengths of 0, 1, 2, 3, 255 and 5000 frames at 0.25x and 4x and pitch
  1.5, with all 8 option words: right length, all finite, never 0 (probe `ct 0`). Refused with 0: windows
  257, 128, 131072, -256; ratios NaN, Inf, 0; semitones NaN and 24.01; options 8 and -1; frames past
  storage or negative; 0 or negative channels. A rate of INT64_MAX works.
- **The 2.7.1 hoist and bad samples.** A NaN or -Inf input gives the output for 0 there bit for bit, for
  all 8 option words, stretch and pitch. A 1e300 or f64-max sample costs its own frames only: a tone's
  RMS is 0.353553 before and 0.3535-0.3536 after, all finite.
- **The stream under random use** (probe `ct 2`): 12 streams x 250 steps of random stretch, pitch, lock,
  transients, formants, prime, finish and reset, with 1e300 / NaN / -Inf samples, at rates 1, 48000 and
  768000: 3,290,982 frames, `non-finite samples 0`, `bytes allocated 0`.
- **Transients at rates 1, 1000, 8000, 768000**, windows 256-4096, 0.25x-4x (probe `ct 1`): every stream
  takes all its input and ends at its exact length; no endless re-take.
- **2.7.2's accessors and clamps.** R128's and dynamics' storage clamps give the stored frames' values;
  dynamics divides by the frames it read (RMS 0.353438 with the frames field x20, as without).
- **2.11.4's tables.** By reading: `dh_pv_weight` reads at most the last of the 16385 entries;
  the 17 twiddle slots cover 2^16; a failed table build falls back to direct cos / sin in the FFT and
  makes `stretcher_new` return 0. `tests/alloc_scope.tcyr` covers the scopes; I did not repeat it.
- **FFT:** 1000 Hz reads right at windows 1000 (rounds to 512), 4096 and 131072 (past the cached
  tables), 96 kHz at a 768 kHz rate, and 0.25 Hz at rate 1. Windows 0, -8, 3, 2^24 + 1 and INT64_MAX: no abort.
- **STFT / onsets:** hop past the window, hop INT64_MAX, windows 2 and 1000 refused, 4 accepted; one NaN
  touches only the 4 frames that hold it and does not change the onsets. NaN threshold: no onsets.
- **Tempo:** 70, 90, 100 and 120 BPM within 1%; 240 BPM at 768 kHz exact; NaN or Inf in the track
  changes nothing. **Key:** 8 of 8 in mono. **R128 across rates:** 768 kHz within 0.005 LU of 48 kHz.
- **Meter:** 0 frames, 0 channels, negative or 2^40 frames fields; NaN and Inf samples; `level_new` at
  rates 1 (refused), 3, 768000, 768001 (refused).
- **`compute_lra` / `sort_asc` with NaN blocks:** the introsort's scans stay in range (run and read).
- **Packed SIMD:** none of these files calls an `f64v_*` verb.
- **Internal helpers** (`beat_autocorrelation`, `find_peak`, `extract_beats`, `key_pearson_correlation`)
  take unchecked indices; ADR 005's 2.7.2 section records that. `stft_run` and `analysis_normalize`
  are the same kind but not named there; `stft_run` reads its window raw.

# Suspicions not proven

- At a rate of 1 or 1000 Hz with window 4096 and 3x-4x, up to 12 transients are taken for 6 bursts (the
  50 ms gap is 1 or 50 samples there). Bounded, right length; I did not measure the placement.
- Onset and beat positions are the start of the frame that rose, about 1050 samples before the click at
  2048 / 512. That is the oracle's convention and the doc says "frame positions".
- `true_peak` of a full-scale fs/4 tone at 45 degrees reads 0.884, not 1.0 (-1.07 dB). rust-old's
  comment says a polyphase FIR is needed for BS.1770; the port's comment dropped that caveat.
- rust-old's public `magnitude_db`, `sample_rate`, `fft_size`, `peak_frequency`, `peak_magnitude_db` and
  `peak_bin` have no `dhvani_spectrum_*` form. One for the gap analysis.
- Class note: a null handle passed to any method here is a load from a small address, as everywhere.

# Not covered

- aarch64; two threads building a table at once; `stretcher_process` was read, not probed; the
  2.11.4 allocation scopes were left to the repo's own suite. The full EBU 3341 / 3342 file sets were
  not available: the cases above are synthesised from their descriptions.
