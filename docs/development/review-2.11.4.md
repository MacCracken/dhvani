# Review and gap analysis of dhvani 2.11.4

Done 2026-12-26 to the scope `roadmap.md` set on 2026-12-04. That scope named the 2.11.3
bundle. 2.11.4 was released first, so **2.11.4 is the base** (cyrius 6.7.24, bundle sha256
`d1cf6f0d…`), and every fix from here needs a test that fails on 2.11.4. The review itself
changed no source. **The ten repairs of 2.11.5 followed the same day, once approved** (Part 3);
line numbers below are 2.11.4's.

**Result:** 8 P-1, 49 P-2 and 66 P-3 findings, each with its proof. The code is sound where the
sweeps looked: formats, resampling, the vocoder, ambisonics, DoP, the graph nodes and the SMF
parser gave no wrong sample. What they missed sits outside those lines: six places that give
wrong output on ordinary input, four of them faithful copies of a rust-old bug.

## How it was done

- **Seven parallel read-only audits,** five over the code and two over the docs and
  `rust-old`. The five read **all 1,268 public functions** against the five cross-cutting rules
  (`coverage.tsv` has a verdict per function and rule). A probe calls 547 of them; the other
  verdicts are from reading.
- **Every finding has a probe on the 2.11.4 bundle,** or is a statement checked against the
  code. The probes behind every P-1, and most behind a P-2, were run a second time by hand.
  Four of the P-1s were also reproduced with probes written separately (`ebu`, `chkb`, `chkd`).
- **Limits:** everything ran under `ulimit -v 8000000`, `ulimit -c 0` and `nice`, two heavy
  processes at a time.
- **The evidence is in [`review-2.11.4/`](review-2.11.4/):** a report per audit with the exact
  output lines, the probes, the parity and consumer tables, and the benchmark baseline. To run
  a probe, copy `probes/` into a scratch copy of the repo and `cyrius build probes/<name>.cyr`.

**Severity** is the repo's own: **P-1** memory safety, or wrong output or an abort on valid
input; **P-2** hostile or edge input, a missing guard, a bad value kept; **P-3** parity,
contract, tests and text. An id is a letter for the report and a number: A core, B DSP, C analysis,
D MIDI, E seams, F docs, G parity, H found by hand. Reports A and C–E rate by consequence, so A-3
and A-4 are P-1 there and P-2 here.

### Gates on 2.11.4

| gate | result |
|---|---|
| `cyrius test`, all 84 suites | 6,898 assertions, 0 failed (6,897 headless, and one that needs a sound card) |
| fmt, lint, vet, doc | clean |
| `cyrius deps --verify`, `distlib --check` | 88 files verified; the bundle is current |
| `cyrius fuzz`, plain and `--poison` | pass, and prove nothing: see H-2 |
| benchmarks | all 106 rows, five rounds: [`benchmarks.md`](review-2.11.4/benchmarks.md) |

## Part 1: findings

### P-1: wrong output or an abort on valid input, memory safety

| id | where | input → actual (expected) | in rust-old | repair |
|---|---|---|---|---|
| **C-1** | `loudness.cyr:58, 81, 148` | `measure_r128` on EBU Tech 3341 case 1, a stereo 1 kHz tone at −23 dBFS → **−26.95 LUFS** (−23.0 ± 0.1). Mono 997 Hz at 0 dBFS → −3.96 (−3.01). `normalize_to_lufs(-14)` leaves audio at **−10.0** | yes | three errors: the −0.691 offset is applied twice, channels are averaged and not summed, and the K-shelf sits at 1681 Hz where this filter form needs 1500. A prototype of the three reads −22.99 and −3.01. Pin the Tech 3341 cases |
| **C-2** | `fft.cyr:396`, `analysis.cyr:138` | `fft_spectrum` of a stereo 1000 Hz tone → **495 Hz**. Key detection on a left-only mix: **0 of 8** keys right, 8 of 8 in mono | yes | the interleaved samples are read as one channel. Take the channels into account; mono keeps its bits |
| **B-1** | `noise_reduction.cyr:190` | `noise_reduce` at 0.5 on noise of 0.05 peak → **peak 116** at both ends of the buffer | yes | the overlap-add divides by a window sum near 0 there. Pad a hop of zeros at each end |
| **B-2** | `delay.cyr:101, 121, 155, 371` | `delay_new(0 ms, max 100 ms)`: an impulse comes out **4,800 samples late** (0). A flanger of 1 ms ± 1 ms swings to 144 samples (0 to 96) | yes | under one sample it reads the slot about to be overwritten, the oldest. Use the current input there |
| **D-1** | `midi_sync.cyr:143` | `spp_from_clock` at 48 kHz, 100 BPM, on sixteenth 17 → **16**. Wrong on 153 of 1,999 sixteenths there; 39 whole-number tempos of 40 to 240 BPM are affected at 44.1 kHz, 16 at 48 kHz | no oracle | floor against the tick grid `clock_ticks_into` uses |
| **D-2** | `midi_sync.cyr:226` | the clock follower fed 120 BPM clocks stamped at the start of 2,048-frame blocks → **58.6 BPM** | no oracle | intervals of 0 are dropped and not averaged. Count them |
| **A-1** | `resample.cyr:99`, `ops.cyr:34` | `resample_sinc` or `crossfade` when `alloc` refuses (a file that claims 1 Hz under a 1 GB limit, or a full arena) → **the output is written off the heap**, SIGSEGV (0) | port only | check `dh_vec_zeros`' length, as `resample_multistage` does |
| **A-2** | `routing.cyr:111`, `convert.cyr:126, 195` | long recordings abort the process: `routing_apply` 1 → 8 past 11 min 39 s of mono, `f32_to_i24_packed` past 15 min 32 s of stereo, `mono_to_stereo` past 46 min 36 s, all at 48 kHz (0) | port only | check the output size against the vec cap first |

### P-2: values and state

**NaN or Inf parameters that are still stored or passed on.** 2.7.2 swept this class; these are
the members it missed.

| id | where | proof | repair |
|---|---|---|---|
| **E-3** | `acoustics.cyr:76` | `convolve_multiband(mix = NaN)` → SIGSEGV. 2.7.2 made `conv_new` answer 0 for a NaN mix, and this caller uses the 0 | check it |
| **H-1** | `pan.cyr:21` | `pan_set_pan(NaN)` stores NaN gains; every later block is NaN | refuse, as `set_mix` does |
| **A-5** | `ops.cyr:148` | `normalize_to_lufs(buf, NaN)` → 96,000 of 96,000 samples NaN. Target 7000 does the same and reports success | compute the gain first |
| **A-6** | `routing.cyr:22` | `routing_set_gain(NaN)` returns 1; 100 of 200 outputs NaN | refuse |
| **B-6** | `lfo.cyr:18`, `gain_smoother.cyr:66, 101`, `envelope.cyr:58` | `lfo_new(NaN depth)` → 1000 of 1000 ticks NaN. `gs_set_params(NaN)` stays NaN after good params return | refuse; keep `current` finite |
| **B-11** | `svf.cyr:104` | an SVF shelf at +6,200 dB → NaN out of silence | test every term in use |
| **B-15** | `deesser.cyr:61` | `validate` accepts a NaN threshold; the de-esser is then silently off | require it finite |
| **B-17** | `biquad.cyr:40`, `svf.cyr:42` | Q = +Inf → a 0.1 tone reaches 3,132 in 10 s | treat as a NaN frequency |
| **C-12** | `analysis.cyr:186` | `suggest_gain` with one NaN sample → NaN (0.1 to 10). jalwa calls this | answer 1.0 |

**One bad sample is kept** (ADR 005's first rule), or spoils more than its own block.

| id | where | proof | repair |
|---|---|---|---|
| **E-1** | `acoustics.cyr:114` | one NaN into `process_fdn` → NaN in 305,857 of 409,600 samples, until `fdn_reset` | feed 0 |
| **C-4** | `loudness.cyr:53` | one NaN in a file: `measure_r128` ignores everything after it, and `normalize_to_lufs` then applies **+30 dB** (peak 9.95) | zero it before the filters |
| **C-3** | `meter.cyr:341` | one finite 1e160 sample: the level meter's RMS is +Inf until reset, its LUFS −200 for 10 minutes | bound the exponent |
| **B-8** | `biquad.cyr:252`, `svf.cyr:233` | one NaN through `process_sample` → 48,000 of 48,000 later samples NaN | clear the state |
| **B-7** | `gain_smoother.cyr:77` | targets −1.7e308 then 1.7e308 → NaN for good | keep `current` finite |
| **B-9** | `convolution.cyr:101, 459` | four samples of 1.7e308 → 4,608 NaN outputs; two in the IR → NaN for good | ADR 005's 2^512 rule |
| **B-10** | `denoise.cyr:293` | one sample of 8,388,608 → the stream drops 19.5 dB for a second. 2.6.3's fix starts at 1e15 | a relative limit |
| **A-7** | `dither.cyr:62` | noise-shaped dither: a NaN at sample 10 of 1,000 → 990 NaN | drop a non-finite error |
| **C-10** | `fft.cyr:408`, `stft.cyr:123`, `analysis.cyr:143` | a tone at 1e160 → 504 of 2,048 bins NaN | `f64_hypot` when the squares overflow |

**Old audio is replayed** (the class 2.8.3 fixed for bypasses).

| id | where | proof | repair |
|---|---|---|---|
| **E-5** | `graph_nodes.cyr:238` | the pitch node, stretch 1 → 1.25 → 1: 2,239 frames of old audio out of silence, peak 0.81 | reset on the way through |
| **B-12** | `compressor.cyr:108`, `svf.cyr:163` | compressor ratio 8 → 1 → 8: a quiet tone comes back 12 dB down, 10 s later. The SVF's pass-through rings at 15.4 out of silence | reset the envelope, the state |
| **B-13** | svf, biquad, eq, geq, delay, moddelay, reverb | stereo → mono → stereo: the right channel replays its frozen state (SVF 15.1, biquad 0.76, delay 0.42) | clear channels that return |

**Allocation on a live path.**

| id | where | proof | repair |
|---|---|---|---|
| **B-16** | `eq.cyr:311` | `eq_set_params`: 3,816 bytes a call for 10 stereo bands, and it restarts the filters. The guides call it real-time safe (F-1) | rewrite in place when the count is unchanged |
| **C-8** | `meter.cyr:363` | `meter_level_process` allocates 7 times in 10 minutes (to 8,192 bytes at once) | reserve in `new()` |

### P-2: sizes and shapes

**A size that wraps, or is trusted before it is checked.** 2.11.3 fixed this in the DoP writers
alone.

| id | where | proof | repair |
|---|---|---|---|
| **E-2** | `playback.cyr:444` | `capture_read(dev, 2^62 + 1024)` asks the kernel for 2^28 frames, **1 GiB, into a 4,096-byte scratch** | divide before multiplying |
| **E-6** | `synthesis.cyr:34`, `sampler.cyr:22` | `render_to_buffer(4 channels, 2^62 frames)` → heap writes, SIGSEGV | as `silence()` checks |
| **E-7** | `acoustics.cyr:98`, `playback.cyr:339, 575` | a frames field of 2^62 passes three storage guards → SIGSEGV, or 2^28 frames read from 64 bytes | compare by division |
| **E-4** | `graph.cyr:710` | `graph_proc_new(-1, …)` or 2^28 frames gives a handle; the first `process` is a SIGSEGV | refuse in `new` |
| **A-8** | `buffer.cyr:129, 195, 227, 257` | after a refused allocation `silence`, `clone` and `mix` return a header over an empty vec; `resample_linear` can return −91,762,904,165,748 frames | return 0 |
| **A-3** | `routing.cyr:11` | `routing_identity(16385)` aborts; so does `routing_new(2^32, 2^32)` at its first gain | check the sizes |
| **D-7** | `midi.cyr:739` | `clip_quantize(-1)` with a note at the lowest position → SIGFPE | refuse a grid ≤ 0 |
| **D-6** | `sysex.cyr:205, 233, 666` | the UMP encoders abort past about 0.8 GB of payload | answer `ERR_ARG` |
| **D-3** | `midi_sync.cyr:119` | `clock_ticks_into` never returns when position + frames is 2^63 | cap the frames |
| **A-9** | `resample.cyr:101` | a 10-frame buffer at 768 kHz → 1 Hz takes 49 MB of scratch, for good | size by the taps in reach |
| **A-10** | `dither.cyr:31, 53` | `target_bits` 65 → full-scale noise out of silence | refuse outside 1..64 |
| **A-11** | `oversample.cyr:143, 213` | `oversampler_new` can still crash when memory runs out, against its own comment | check each allocation |

**A channel count with no storage behind it.** dhvani has no channel maximum, and
`silence(2^40, 0, rate)` is a valid buffer. One documented maximum, refused by the constructors,
closes the class.

| id | where | proof |
|---|---|---|
| **B-3** | `convolution.cyr:421` | `conv_process` on `from_interleaved(empty, 2^20 channels)` → SIGSEGV |
| **B-5** | biquad, svf, eq, geq, deesser, delay, moddelay constructors | 2^40 channels → SIGSEGV or `exit(1)` |
| **C-5** | `dynamics.cyr:148`, `loudness.cyr:58`, `meter.cyr:124` | `analyze_dynamics` → `exit(1)`; `measure_r128` of 10 samples takes 64 MB, or crashes; `meter_bank_new(2^40)` → SIGSEGV |
| **A-4** | `convert.cyr:153`, `waveform.cyr:69` | `interleaved_to_planar`, `waveform_compute` → memory runs out, `exit(1)` |
| **B-4** | `noise_reduction.cyr:237` | 2^28 channels over 8 samples loop for 8 s |
| **E-15** | `acoustics.cyr:104` | `process_fdn` on 0 channels loops for the whole frames field: 2 million take 1.4 s |

### P-2: wrong answers at the edges

| id | where | proof | repair |
|---|---|---|---|
| **D-4** | `sysex.cyr:443` | a malformed SysEx7 / SysEx8 packet leaves its message open, and the next End reports it **done with bytes missing**: 12,984 of 20,000 | drop the message |
| **D-5** | `midi_sync.cyr:290` | a song position of 0 received while running puts the clock at sample −1,000 | clear `played` |
| **C-6** | `beat.cyr:180` | `detect_tempo` with max_bpm NaN, −5 or 6000, or at a 1,600 Hz rate → bpm +Inf, confidence 1.0 | lag ≥ 1 |
| **B-14** | `oscillator.cyr:72` | the triangle at −440 Hz sits at ±1 for 99.8 % of samples | leak by \|dt\| |
| **C-16** | `stretch_rt.cyr:55` | at 0.25× a burst midway between two frames comes out at 0.000003 (0.53). ADR 009 says no input goes unanalysed | a denser hop under 0.5, or state the limit |

### P-3: parity, contracts, tests

| id | where | what |
|---|---|---|
| **A-12** | `clock.cyr:33, 63` | `clock_with_tempo` stores +Inf or NaN where `set_tempo` zeroes them; a negative or huge advance gives a negative position |
| **A-13** | `buffer.cyr:244`, `ops.cyr:112` | `resample_linear` pads a short buffer its siblings refuse; `fade_out` skips the fade where `fade_in` clamps |
| **A-14** | `buffer.cyr:122` | `silence` takes a negative rate; `pool_new` can fill itself with null handles |
| **A-15** | `simd.cyr:595` | `simd_biquad_stereo` leaves a NaN in the caller's state; its scalar form aborts on short vecs |
| **B-18** | `graphic_eq.cyr:347` | `geq_set_band(NaN)` returns 0 and clears every band's state; ADR 005 says it refuses |
| **B-19** | `automation.cyr:96` | a lane keeps the caller's breakpoint handle: one handle moved and added twice gives two points at frame 100 |
| **B-20** | `convolution.cyr:421` | a 0-channel buffer restarts the convolver: 5,897 of 12,000 frames differ |
| **B-21** | `eq.cyr:218` | the dry / wet blend rounds samples of channels it did not filter |
| **B-22** | `oscillator.cyr:60` | past the sample rate the saw still reaches 1.96 |
| **B-23** | `automation.cyr:148, 180` | `render` and `render_fast` differ at a Step breakpoint's own frame |
| **B-24** | `dsp.cyr:21` | `dsp_normalize` gives NaN for a subnormal peak, and zeroes the buffer for one Inf |
| **B-25** | `delay.cyr:430` | `moddelay_set_params` stores what `validate` refuses, and leaks 304 bytes a call when the ring cannot grow |
| **B-26** | `svf.cyr:104` | an unused NaN gain switches an SVF lowpass off |
| **C-7** | `beat.cyr:210` | the tempo's confidence is always 1.0, for noise too |
| **C-9** | `meter.cyr:386` | the peak hold falls below the block's own peak: −20.9 dB beside −0.4 |
| **C-11** | `dynamics.cyr:283` | the dynamic range is NaN on silence and +Inf with one silent channel |
| **C-13** | `loudness.cyr:107` | the loudness range is not EBU Tech 3342's: its case 3 gives 0, not 20 |
| **C-14** | `analysis.cyr:122`, `fft.cyr:375` | `spectrum_dft` takes a window ≤ 0; both spectra take negative channels |
| **D-8** | `midi_sync.cyr:320` | `clockfollow_apply` leaves the position alone until a tempo is known; its doc says it applies it |
| **D-9** | `midi_sync.cyr:173` | `spp_to_samples` rounds off the tick grid: 23,718 of 56,259 positions do not come back |
| **D-10** | `sysex.cyr:167` | `ump_sysex7_packets(-1)` answers 1, and overflows near the top |
| **D-11** | `midi.cyr:502, 582` | a note of the longest duration is never active unless it starts at 0 |
| **D-12** | `midi_routing.cyr:54` | the route stores a fixed velocity of −5 or 300 |
| **D-13** | `voice.cyr:155` | `voice_manager_new(-5)` reports a capacity of −5 |
| **D-14** | `smf.cyr:788, 805, 834` | three builder comments leave out `DH_SMF_ERR_LIMIT` |
| **E-8** | `playback.cyr:208, 526, 620` | a wrapped size gives a tiny buffer, player or recorder |
| **E-9** | `playback.cyr:474`, eight bridges | the sample rate is checked after the work: captured frames are lost, and a refused render allocated 30 MB |
| **E-10** | `acoustics.cyr:90` | `process_fdn(mix = NaN)` answers 0 and fills the buffer with NaN |
| **E-11** | `device.cyr:26, 42` | two comments yukti 2.4.1 made untrue |
| **E-12** | `graph.cyr:158, 634` | `is_bypassed` answers 2 for a node that is running |
| **E-13** | `g2p.cyr:24` | "always yields a non-empty vec": `"#"` gives an empty one |
| **E-14** | headers of playback, device, record | the include chains they give do not build |
| **G-1** | `tests/integration_advanced.tcyr:121`, `tests/bundle.tcyr:22` | an f64 is passed as the sample rate, so the stress test's high-pass filters nothing |
| **G-2** | twelve constructors | they take a rate no buffer can have (that same slip) and give a silent or pass-through object; four others refuse it |
| **G-3** | `tests/proptest.tcyr`, `simd.tcyr`, `key.tcyr` | five ported tests are weaker than Rust's without a reason that still holds; one was dropped for a wrong one |
| **H-2** | `tests/dhvani.fcyr` | the fuzz harness is the empty scaffold: it calls nothing in dhvani, so the fuzz gate proves nothing |
| **H-3** | `graph.cyr:694` | known before the review: "a swap allocates nothing once the processor has held that many buffers". The first swap away from a larger plan can grow the spare-buffer list once. The size follows the plan: 256 bytes was one case, 33 nodes took 512 |

### The docs against the code

31 entries in [`F-docs.md`](review-2.11.4/F-docs.md), each with replacement wording. Three would
hurt a reader who follows them (P-2):

- **F-1:** `rt-safety.md:97` and `production.md:34` call every parameter setter real-time safe.
  `eq_set_params` is not (B-16), nor are a longer `moddelay_set_params`, `set_sample_rate` on the
  reverb and the modulated delay, or `conv_set_ir` with a longer IR.
- **F-2:** `troubleshooting.md:49` offers `dhvani_dsp_hard_limiter` as the safety net for NaN. It
  passes a NaN through; the envelope limiter is the one that writes 0.
- **F-3:** the player loop in `rt-safety.md:70` and `production.md:101` ignores a short push, so
  audio is lost when the ring is full. `dhvani_player_push_from` resumes, and no guide names it.

The rest are P-3, and C-15 with them. The ones to fix first:

- **F-4 to F-6, the README quick start:** no statement ends in `;`, so it does not compile; its
  `lufs` is a gain in dB; and it takes the spectrum of a stereo mix (C-2).
- **F-7:** the device examples call a function that is not in the bundle.
- **F-10 to F-13:** `src/main.cyr` orders no modules (it is a stub); the layout pages miss 5 and
  23 modules; `CLAUDE.md` points at an empty ADR folder.
- **F-14:** `cyrius build` compiles all 18 `[deps]` into every unit, so `tests/bundle.tcyr` is not
  the core-only test the docs call it. The core does link with abaco alone: checked by hand.
- **F-17 to F-19:** `state.md` says 65 modules (there are 73) and "NOT wired as `[deps]`";
  `port-audit.md` still shows 8 of 64 ported.
- **F-24, F-25:** ADRs 007, 008, 009, 017 and 018 list as open what has shipped.
- **F-29, F-30:** `version-bump.sh` and `bench-history.sh` still run cargo; the first rewrites
  `VERSION` and then fails.
- **Known before the review:** device enumeration is credited to vani in `README.md:34, 91, 120`
  and `CONTRIBUTING.md:62`. It is yukti's.

### What the scope asked about

- **The five cross-cutting rules.** Packed SIMD holds everywhere: no `f64v_*` call outside the row
  helpers and the biquad's two-lane kernel. Allocation holds but for B-16 and C-8. NaN bounds, bad
  samples and `exit(1)` each have the members listed above.
- **The 2.7.x debt line.** Its code is right:
  - the 2.7.0 offline vocoder and the 2.7.1 stretcher hoist: right lengths and finite output, and
    0 bytes over 3.3 million randomly driven stream frames;
  - the 2.7.1 halfband split (36,162 samples against a naive form), G.711 loops, clock follower's
    running sum (300,000 events) and MPE Reset All Controllers (14,042): no mismatch;
  - 2.7.2's guards do what they say, but its sweep missed members (E-3, H-1, A-6, B-6, B-15, B-18),
    and one of its changes made E-3 crash.
- **The seams.** All 17 graph-node forms equal their processors bit for bit at 0 bytes a cycle,
  through bypass, reset and odd block sizes; E-5 is the exception. The device glue moved 20,000
  frames through a mock kernel with short transfers and errors, in order. All 66 names dhvani
  takes from the siblings resolve to one definition, with the arity and units dhvani assumes
  (`E-external-symbols.tsv`).
- **Also sound:** streaming against offline resampling, bit for bit over 623,690 samples; the
  SIMD kernels against their scalar forms; 20,000 mutated MIDI files; every latency the guides
  and ADRs state; all versions and counts of 2.11.4.

### Not covered

- Real devices, a DoP DAC, listening; aarch64 and AGNOS (x86_64 Linux only).
- rust-old was read, not run. The outside specifications behind the MIDI, G.711 and DoP
  ADRs were not read again, but for parts of MIDI-CI.
- 721 of the 1,268 functions were checked by reading alone, most of them accessors.
- Each report ends with suspicions it could not prove. The one to decide: the Hard velocity curve
  sends velocities 1 to 11 to 0, a note-off, as rust-old does.

## Part 2: gap analysis

### Against `rust-old`

| rust-old item | ported | dropped, reason recorded | blocked (bhava) | missing | all |
|---|---:|---:|---:|---:|---:|
| public functions, methods, types, constants | 590 | 79 | 7 | **1** | 677 |
| `#[test]` blocks | 563 | 62 | 38 | **0** | 663 |

- **The one missing item is `Spectrum::peak_bin()`** (the index of the loudest bin). No
  consumer calls it, and it follows from the peak frequency and the resolution.
- **The dropped items** are capture/pw, ffi, the SIMD intrinsics, `AudioBufferRef` and the
  garjan traits; the dropped tests are serde, ffi, pw, and Send / Sync.
- **Tests:** 304 of the 563 ported pairs were read side by side, the other 259 compared by
  script (assertion counts, constants, operators and bounds).
- **Sibling re-exports:** every name Rust re-exports from the siblings is in the vendored
  bundles, as a function, an integer code family or a renamed function. Fifty were matched
  by family, not one by one.

### Against the consumers

| consumer | dhvani today | what its port finds |
|---|---|---|
| **jalwa** 1.5.2 | the Cyrius bundle, **already at 2.11.4** (`cyrius.cyml`, `cyrius.lock` and the vendored copy agree, byte for byte) | all 24 symbols it calls exist, with the arity it uses |
| **shruti** | the Rust crate 0.21.3: `dsp`, `buffer`, `analysis`, `meter`, `midi`, `graph`, `clock` | two calls without a replacement: live delay feedback / mix, and a hand-built `DynamicsAnalysis` |
| **aethersafta** 0.50.0 | the Rust crate 1.x: `dsp`, `graph`, `buffer`, `meter`, `capture` | five without a replacement: a capture that runs by itself, its events, `is_running`, a device's id / channels / rate, and a graph node replacing its output |
| **kiran** 1.1.0 | the Rust crate 1.1, optional: `graph::Graph`, `AudioClock` | nothing missing |

What a one-for-one port of their code would run into, measured on 2.11.4:

- **shruti rebuilds its compressor, limiter, de-esser and delay on every block.** Here that
  leaks 152, 96, 8,792 and **3,840,256 bytes a block**. The setters allocate nothing, but the
  delay line has no setter for feedback or mix.
- **aethersafta mixes and clones every block.** `dhvani_buffer_mix` and `dhvani_buffer_clone`
  allocate 16.4 KB a call at 1,024 stereo frames, and there is no form that writes into a
  buffer the caller owns.
- **aethersafta writes its own graph nodes** for input, gain, channel strip, mixer and
  master. dhvani has node forms for eight processors, and none for gain, pan, EQ, gate,
  de-esser, delay, reverb, a mixer or a meter.
- **jalwa's planned visualizer** wants a spectrum 60 times a second. `dhvani_fft_spectrum`
  allocates 98 KB a call at 4,096 points: **5.9 MB a second**, never given back.
- **shruti's roadmap names** MIDI-CI property exchange and MIDI 2.0 device I/O.
- **A consumer of the core takes all 18 dependencies.** The bundle needs abaco alone for the
  core (built and run so), but `cyrius deps` vendors what dhvani's manifest declares, so
  jalwa carries the whole synthesis stack and calls none of it. Its roadmap asked for a way
  out.

### Against the Goal

What an engine consumer would expect in each area of the Goal and not find:

| area | there | missing |
|---|---|---|
| buffers | interleaved f64, pool, clone, mix, planar | mix / copy into a caller's buffer; a view of part of a buffer |
| formats | i16 / i24 / i32 / u8 / i8 / G.711 / DoP | **32-bit float samples.** `dhvani_convert_f64_to_f32` copies: 0.1 comes out as `0x3fb999999999999a`, not `0x3dcccccd`. `DH_FMT_F32` names a format nothing encodes, and the device glue refuses FLOAT_LE, which vani can open |
| mixing | N×M routing, equal-power crossfade | per-input gains, a ramped gain on a buffer |
| resampling | offline, streaming, low-latency | variable ratio (listed) |
| DSP | filters, EQ, dynamics, delay, reverb, convolution, denoise, stretch, saturation | a limiter with lookahead (a tone limited to −1 dBFS peaks at +2.1 dB between samples); a gate with attack / hold / release (the gate zeroes samples near every zero crossing) |
| MIDI | 1.0, 2.0, SMF, sync, SysEx, MPE, MIDI-CI | device I/O: neither vani nor yukti has a MIDI endpoint |
| analysis | FFT, STFT, chroma, key, beat, onset, R128 | a spectrum into a caller's buffer; monophonic pitch tracking |
| graph | compile, swap, latency report, node forms of eight processors | the node forms above; applying the compensation it reports |
| metering | peak, RMS, hold | **live EBU R128.** The level meter's `lufs` has no K-weighting: a tone reads −23.7 at 50 Hz and at 10 kHz, which a K-weighted measure puts 8 dB apart. No momentary or short-term, and no true peak: `analyze_dynamics` reads 1.1 dB low on a full tone at a quarter of the rate |
| device I/O | S16 / S24 / S32 playback, capture, rings | hot-plug and overrun events; a device's rates and channels; FLOAT_LE |
| synthesis layers | bridges over seven engines, g2p | `bhava-voice` |

### Against upstream (checked 2026-12-26)

- **Dependencies:** all 18 tags are the newest releases, but for the five that ship in the
  cyrius snapshot, whose newer tags belong to cyrius 6.8.x: sakshi 2.7.3, sankoch 2.10.5,
  patra 1.17.7, yukti 2.5.3, vani 1.3.4. They move with the toolchain pin. vani 1.3.3's fix
  (a refused allocation in `vani_format_new`) is on dhvani's open path; nothing else in the
  notes that were read concerns what dhvani calls (yukti 2.5.3's could not be fetched).
- **cyrius 6.8.4** is out (6.8.x adds riscv64). Its changelog names no packed min / max /
  compare verb, so that wait stands.
- **vani 1.3.4** still has no DSD format, so native DSD stands. It has `FLOAT_LE`.
- **bhava 3.1.3** is published, and nothing blocks the bridge: its `bhava-f64` bundle shares
  no name with dhvani or any of the 19 vendored bundles. The seven functions to port use its
  mood, stress, energy and trait types.

## Part 3: repairs

Every item is its own change, with a test that fails on 2.11.4 and an ADR 005 row where it
leaves rust-old. All three releases have shipped.

### 2.11.5: wrong output, memory, and what 2.7.2 broke

**Shipped in 2.11.5** (CHANGELOG; ADR 005 and ADR 013). Three things went
in with the refused allocations, since `silence` now answers 0 there: `graph_proc_process` answers
0 when it cannot make an output buffer (so E-4's bad formats no longer crash it, and only its
constructor is left), `pool_new` answers 0 (A-14's second half), and `dh_vec_zeros` never answers
a null vec.

1. **R128 loudness** (C-1, C-4): one offset, channels summed with BS.1770's weights, the shelf at
   1500 Hz, a bad sample read as 0. The Tech 3341 cases pinned. *Every reading moves:* about 4 LU
   up in stereo and 0.95 in mono, so `normalize_to_lufs` comes out that much quieter than today.
2. **The spectrum of a multichannel buffer** (C-2), for the FFT, the DFT, chroma and key: the mean
   of the channels, which hears both sides. The STFT, and so onset and tempo, still read
   channel 0.
3. **The noise reducer's ends** (B-1).
4. **Delays under one sample** (B-2), fixed and modulated.
5. **`spp_from_clock` on exact boundaries** (D-1).
6. **The clock follower's zero-length intervals** (D-2).
7. **Long recordings** (A-2): `routing_apply`, `mono_to_stereo`, `f32_to_i24_packed`.
8. **Refused allocations** (A-1, A-8): `resample_sinc`, `crossfade`, and the buffers that come
   back with a header over nothing.
9. **Frame counts that wrap** (E-2, E-6, E-7, E-8): capture, render and the three guards.
10. **`convolve_multiband` with a NaN mix** (E-3).

With them, the text a reader can be hurt by: F-1 to F-7, H-3 and the vani / yukti credit; and F-17,
since `state.md` is refreshed with every release.

### 2.11.6: values, state and live paths

**Shipped in 2.11.6** (CHANGELOG; ADRs 005, 010 and 019). The rest of the P-2s on parameters, bad
samples, replayed audio and allocation, with their P-3 siblings: H-1, A-5 to A-7, A-12, A-15, B-6 to
B-18, B-24 to B-26, C-3, C-8 to C-12, E-1, E-5, E-10. Where a repair is not the one proposed above:

- **B-6:** `env_new` refuses all that `adsr_validate` does, not a NaN alone.
- **B-10:** the limit on a bin's power is 100 times the smoothed, not 1e6. A click lands in two or
  three frames, so 1e6 would let it raise the smoothed power by 100 dB.
- **B-13:** the state is cleared when a channel leaves, not when it returns.
- **B-14:** the triangle takes its step modulo one cycle, which bounds the integrator, so there is
  no clamp. The saw and the square past the sample rate are still open (B-22).
- **B-17:** the test is for a design with no damping, which a Q past about 1e16 has as well.
- **C-10:** a spectrum whose transform itself overflows, from samples near 1e308, still has bins
  that are not finite.

### 2.11.7: sizes, MIDI, tests and text

**Shipped in 2.11.7** (CHANGELOG; ADRs 005, 009, 013 and 014). Everything that was left: A-3, A-4, A-9 to
A-11, A-13, A-14, B-3 to B-5, B-19 to B-23, C-5 to C-7, C-13, C-14, C-16, D-3 to D-14, E-4, E-9, E-11 to
E-15, G-1 to G-4, H-2, and the docs from F-8 on. Where a repair is not the one proposed above, or
says more:

- **The channel maximum is 1,024,** more than any layout or matrix here needs.
- **A-11:** the resampler plans the oversamplers share had the same unchecked allocations.
- **C-7:** the confidence is the onset envelope's autocovariance one beat later, over its variance.
- **C-16:** a denser hop below a ratio of 0.5, an eighth of a window. It costs twice the work there.
- **D-3:** the timeline ends at sample 2^62.
- **D-9:** the answer moves by up to one sample, onto the tick `clock_ticks_into` gives.
- **G-2:** a rate of 0 or under is still taken where rust-old takes it and `validate()` reports it.
- **H-2 found two more,** both repaired: `meter_level_process` looped over the claimed frames of a
  buffer with no channels, and in the panner, the de-esser and the saturator a hugely negative
  frames field wrapped to a positive byte count, past the samples.

The close-out:

- **204 mutants** of 2.11.7's changed lines: 196 caught, 8 equivalent. 27 of the caught needed a new or
  tighter test first.
- **Against [`benchmarks.md`](review-2.11.4/benchmarks.md),** in instructions, 82 of the 106 rows are within
  0.5 %. The other 24, with the release that moved each, are in `BENCHMARKS.md`.
- **The processors and offline calls** 2.11.7 touches gave 2.11.6's bits on ordinary audio, but for the
  repairs above.
- **Not run:** aarch64, and a real sound device.
