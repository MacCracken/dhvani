# E-seams: graph, graph nodes, device glue, sibling bridges (dhvani 2.11.4)

Files: graph, graph_nodes, playback, capture, record, device, synthesis, sampler, voice_synth, g2p,
creature, environment, mechanical, acoustics (165 public functions, `E-seams-coverage.tsv`).
Probes are in `probes/`, their outputs in `probes/<name>.out` (`E_hostile` and `E_io` printed to the
terminal; rerun them). `E_common.cyr` replaces vani's `audio_write` / `audio_read` with a mock kernel and
runs each risky case in a child process, so no sound device was opened.

15 findings: 0 P-1, 8 P-2, 7 P-3. Every crash below needs an argument or header that no correct caller
passes, so I rated them P-2, as 2.3.3 did for "wild accesses, now guarded". E-2 is the one to raise if you
rate by consequence: it lets the kernel write past a heap block.

| id | sev | where | one line |
|---|---|---|---|
| E-1 | P-2 | acoustics.cyr:114 | one NaN / Inf sample makes the FDN reverb output NaN until `fdn_reset` |
| E-2 | P-2 | playback.cyr:444 | a wrapped `frames` gives the kernel 2^28 frames to write into a 4 KiB scratch |
| E-3 | P-2 | acoustics.cyr:76-78 | `convolve_multiband(mix = NaN)` is a SIGSEGV |
| E-4 | P-2 | graph.cyr:710, 777, 835 | `graph_proc_new` takes a format it cannot make; the first `process` is a SIGSEGV |
| E-5 | P-2 | graph_nodes.cyr:238 | the pitch node replays old audio when its stretch comes back to 1 |
| E-6 | P-2 | synthesis.cyr:34, sampler.cyr:22 | `frames * channels` wraps; the render then writes off the heap |
| E-7 | P-2 | acoustics.cyr:98, playback.cyr:339, 575 | storage guards that multiply before they compare |
| E-15 | P-2 | acoustics.cyr:104 | `process_fdn` on a 0-channel buffer loops for the frames field |
| E-8 | P-3 | playback.cyr:208, 526, 620 | the same wrap makes a silently tiny buffer, player or recorder |
| E-9 | P-3 | playback.cyr:474 and 8 bridge calls | the buffer's rate is checked after the work is done |
| E-10 | P-3 | acoustics.cyr:90 | `process_fdn(mix = NaN)` answers 0 and fills the buffer with NaN |
| E-11 | P-3 | device.cyr:26-27, 42-43 | comments that yukti 2.4.1 made untrue |
| E-12 | P-3 | graph.cyr:158-160, 634 | `is_bypassed` answers 2 for a node that is running |
| E-13 | P-3 | g2p.cyr:24-25 | "always yields a non-empty vec" is false |
| E-14 | P-3 | playback.cyr:8-9, device.cyr:8-9, record.cyr:2 | the include chain in the header does not build |

## Findings

### E-1 (P-2) One bad sample silences the FDN reverb for good
- **Where:** `src/acoustics.cyr:114`, `dhvani_acoustics_process_fdn`. `mono_in` goes to goonj's
  `fdn_process_sample` unchecked, and its feedback matrix spreads a NaN or Inf to all 8 delay lines.
- **Input:** 400 stereo blocks of 512 frames, a sine, with one NaN (or +Inf) in block 2, mix 0.3.
- **Expected:** ADR 005, "Non-finite input never persists in state": at most a short disturbance, as
  `dhvani_reverb` gives. **Actual:** NaN from the shortest delay after it to the end.
- **Probe** `E_bridges`, `fdn NaN` and `fdn Inf` (same numbers for both):
  ```
  bad samples in in 409600: 305857
  last block with one (one bad sample went in at block 2 of 400): 399
  ```
  `E_last`, `fdn2`: two finite samples whose sum overflows do the same, and only `fdn_reset` ends it:
  ```
  one frame of (DBL_MAX, DBL_MAX), then silence: bad samples in 200 blocks 103204
  last block with one 199
  after fdn_reset 0
  ```
  `E_more`, `reverb`, for contrast: `dhvani_reverb: bad samples out of one NaN in, 100 blocks 0`.
- **Refutation tried:** rust-old does the same, but ADR 005 decides this class against the oracle and does
  not list the FDN as an exception. `tests/acoustics.tcyr` pins only finite input.
- **Repair:** after the channel sum, `if (dhvani_is_finite(mono_in) == 0) { mono_in = 0; }` before
  `fdn_process_sample`. That also covers the overflowing sum. Add the row to ADR 005.
- **Siblings:** the convolution, denoiser, stretcher, oversampler, multiband, compressor and limiter nodes
  were run with NaN, +/-Inf and 8.99e307 samples (`E_nodes`) and matched their processors.

### E-2 (P-2, memory) A huge `frames` makes the kernel write past the capture scratch
- **Where:** `src/playback.cyr:444`, `dh_capture_raw`, through `dhvani_capture_read_fmt` and
  `dhvani_capture_read`. `frames * ch * store_bytes` wraps to a small size, the scratch is allocated at that
  size, and `vani_record(dev, pcm, frames)` gets the unwrapped count. vani holds it to 2^28 frames.
- **Input:** `dhvani_capture_read(dev, 2^62 + 1024, 2, 48000)` on a stereo S16 device.
- **Expected:** 0 before any transfer. **Actual:** up to 1 GiB asked for into 4,096 bytes.
- **Probe** `E_hostile`:
  ```
  capture_read(2^62 + 1024 frames): scratch bytes 4096
  frames asked of the kernel into it 268435456
  bytes that is 1073741824
  ```
  and with a mock kernel that delivers 1 MiB of it: `[cap_wrap2] SIGSEGV`.
- **Refutation tried:** 2.11.3 fixed this multiply in `write_dop` and `idle_dop` ("divide before they
  multiply"). The capture path was not checked then, and here the count reaches the kernel.
- **Repair:** in `dh_capture_raw`, refuse `frames > 0x7FFFFFFFFFFFFFFF / (ch * store_bytes)` with -1.
- **Siblings:** `dhvani_capture_read_into` takes its count from the storage and is sound; `write_dop` and
  `idle_dop` are sound; `dhvani_playback_write` is E-7.

### E-3 (P-2) `convolve_multiband` with a NaN mix crashes
- **Where:** `src/acoustics.cyr:76-78`. Since 2.7.2 `dhvani_conv_new` answers 0 for a NaN mix. This caller
  passes that 0 to `dhvani_conv_render`, which reads it.
- **Input:** any buffer and multiband IR, mix NaN.
- **Expected:** `DHVANI_ERR_INVALID_PARAMETER`, buffer untouched. **Actual:** SIGSEGV.
- **Probe** `E_hostile`:
  ```
  convolve_multiband(mix 0.5) -> 0
  [mb_ok] exit 0
  from_multiband(mix NaN) -> 0
  [mb_nan] SIGSEGV
  ```
- **Repair:** `if (reverb == 0) { return DHVANI_ERR_INVALID_PARAMETER; }`.
- **Siblings:** `convolution_from_ir`, `_from_dhvani_ir` and `_from_multiband` return the 0, which is right
  (their comments name only a bad IR handle as a cause). `src/convolution.cyr`'s "always valid: never null" on
  `dhvani_conv_new` is stale for the same reason (not my file).

### E-4 (P-2) A graph processor accepts a format it cannot allocate, then crashes
- **Where:** `src/graph.cyr:710` checks nothing. `dh_graph_proc_take_buffer` (777) returns the 0 that
  `dhvani_buffer_silence` answers for a negative count or a size past the vec cap, and `process` (835) reads it.
- **Input:** `dhvani_graph_proc_new(-1, 48000, 64)`, or `(2, 48000, -1)`, or `(2, 48000, 2^28)`; any plan.
- **Expected:** 0 from the constructor (ADR 005 refuses negative channel and frame counts). **Actual:** a
  handle, then SIGSEGV in the first cycle.
- **Probe** `E_hostile`: `proc_new handle ok 1` then `[gp_negch] SIGSEGV`, `[gp_negbf] SIGSEGV`,
  `[gp_big] SIGSEGV`; `(2, 48000, 64)` is `[gp_ok] exit 0`.
- **Repair:** refuse in `proc_new` what `dhvani_buffer_silence` refuses (every accessor already treats a null
  processor as absent), and answer 0 from `process` if a buffer still comes back 0.

### E-5 (P-2) The pitch node replays stale audio when the stretch returns to 1
- **Where:** `src/graph_nodes.cyr:238`. At a stretch other than 1 the node copies input 0 through and does not
  run the stretcher, so what it had buffered stays. When the stretch is 1 again, that audio is played.
- **Input:** mono, 64-frame blocks, window 1024, pitch 0.75. A tone until block 60, silence after.
  `set_stretch(1.25)` at block 40, `set_stretch(1.0)` at block 120.
- **Expected:** silence after block 120, as leaving a bypass gives since 2.8.3 (ADR 005, ADR 019).
  **Actual:** the tone from before block 40, at full level, for 35 blocks.
- **Probe** `E_graph2`:
  ```
  pitch node: stretch 1 -> 1.25 -> 1
    input silent for 60 blocks before the return: non-zero frames after it 2239
    their peak 0.806045862
    the last at block (the return is 120) 154
  the same with the graph's bypass instead
    input silent for 60 blocks before the return: non-zero frames after it 0
  ```
- **Refutation tried:** the node's comment and ADR 019 describe the pass-through but say nothing of the
  return. This is the same frozen state the 2.8.3 user decision fixed for bypasses.
- **Repair:** in the pass-through branch, when `frames_in(st) != 0`, call `dhvani_stretcher_reset(st)`
  (allocation-free). The next block at stretch 1 primes again, and the latency query already reads right.
  The channel-count branch at 239 can do the same.
- **Siblings:** every other node form has its own bypass or none; after leaving either bypass all gave a fresh
  processor's bits (`E_nodes`).

### E-6 (P-2, memory) `render_to_buffer` writes off the heap when `frames * channels` wraps
- **Where:** `src/synthesis.cyr:34` and `src/sampler.cyr:22`. The product wraps to a small count, the length
  check passes, and the loop then writes `frames` frames.
- **Input:** `dhvani_synth_render_to_buffer(fp, st, 4, 2^62, 48000)`; the first channel count that can wrap is
  3, with `(2^64 + 2) / 3` frames. The sampler form is the same.
- **Expected:** 0, "a refused allocation", as 1 channel with 2^40 frames gives. **Actual:** SIGSEGV.
- **Probe:** `E_hostile`: `[synth_wrap] SIGSEGV`, `[sampler_wrap] SIGSEGV`,
  `synth render(1 ch, 2^40 frames) -> 0`. `E_more`: `[smallwrap] SIGSEGV`.
- **Repair:** `if (channels > 0) { if (nf > VEC_CAP_MAX / channels) { return 0; } }`, as `silence()` has it.
- **Siblings:** the stereo render, `render_vocal_tract`, `env_render_block` and `mech_render` cannot wrap to a
  small count (checked: 2^62 and 2^63 - 1 answer 0). All the `_into` forms take the count from the storage.

### E-7 (P-2, memory) Storage guards that a large frames field wraps past
- **Where:** three guards multiply before they compare:
  - `src/acoustics.cyr:98` `frames * ch > vec_len(samples)`;
  - `src/playback.cyr:339` `n > vec_len(samples)`, n = frames * ch;
  - `src/playback.cyr:575` `(start_frame + nf) * ch > vec_len(samples)`.
- **Input:** a 16-frame 4-channel buffer whose frames field is 2^62 (17 is refused correctly).
- **Expected:** the refusal each comment promises. **Actual:**
  - `process_fdn`: SIGSEGV;
  - `playback_write` with field 2^62 + 8: hands vani a 64-byte scratch and 2^28 frames, so the kernel reads
    past it into the DAC;
  - `player_push_from` with field 2^62 and start 2^61 + 2^57: SIGSEGV (a wild read).
- **Probe** `E_hostile`:
  ```
  process_fdn(16-frame quad, frames field 17) -> -7
  [fdn_wrap] SIGSEGV
  playback_write(16-frame quad, frames field 2^62 + 8): scratch bytes 64
  frames asked of the kernel from it 268435456
  ```
  `E_more`: `push_from(16-frame quad, frames 17) -1`, then `[push_wild] SIGSEGV`.
- **Repair:** compare by division: `frames > vec_len(samples) / ch`, and `start_frame + nf > vec_len / ch`.
- **Siblings:** `dhvani_conv_render` (`src/convolution.cyr:507`) has the same guard. By reading it stays
  harmless, since `process` clamps to the storage; I did not run it.

### E-15 (P-2) `process_fdn` runs for the whole frames field of a 0-channel buffer
- **Where:** `src/acoustics.cyr:97-104`. The guard is skipped when `ch <= 0`, but the loop is not.
- **Input:** `dhvani_buffer_silence(0, 2^40, 48000)`, which is accepted.
- **Expected:** a no-op, as ADR 005 has it for the reverb, de-esser, noise reduction and convolution.
  **Actual:** one FDN step per claimed frame.
- **Probe:** `E_hostile`: `silence(0 ch, 2^40 frames) handle ok 1`, `[fdn_0ch] TIMEOUT after 5 s`.
  `E_more`: `process_fdn(0 ch, 2,000,000 frames) ms 1890`, so 2^40 frames would take about 12 days.
- **Refutation tried:** rust-old loops the same way (`ch.max(1)`), so a small 0-channel buffer advancing the
  tail is parity.
- **Repair:** `if (ch < 1) { return DHVANI_ERR_NONE; }`, recorded in ADR 005 beside the other four.

### E-8 (P-3) The same wrap is accepted as a tiny buffer
- **Where:** `src/playback.cyr:208` (`capture_from_pcm`), 526 (`player_new_fmt`), 620 and 623
  (`recorder_new_fmt`). No memory is misused, since each then goes by the wrapped size.
- **Probe** `E_hostile`:
  ```
  from_pcm(2^62 + 1 frames, 4 ch) handle ok 1
  its frames 1
  player_new(max_frames 2^62 + 4, mono, 32-bit) ok 1
  its scratch bytes 16
  push of 64 frames returns bytes 16
  recorder_new(max_frames 2^62 + 4, 4 ch) ok 1
  its scratch bytes 32
  ```
- **Expected:** 0, "a refused allocation". **Repair:** the same division check before each product.

### E-9 (P-3) A bad sample rate is found after the work, so a refused call still costs
- **Where:** `src/playback.cyr:474`: `dhvani_capture_read(_fmt)` reads the device, decodes, and only then
  `dhvani_buffer_from_interleaved` refuses the rate. The captured frames are gone. The same order holds in
  `render_phoneme`, `render_sequence`, `g2p_speak`, both creature renders, `render_environment`,
  `render_impact` and `render_engine`: the sibling renders everything first.
- **Input:** rate 0, or anything above 768,000.
- **Probe:** `E_io`:
  ```
  capture_read(sample_rate 0) returns 0
    device reads it made 1
    bytes it allocated 16408
  ```
  `E_last`: `render_phoneme(rate 768001, 5 s) 0`, `allocated 30722960`, `ms 929`;
  `render_engine(rate 0, 5 s) 0`, `allocated 1920152`; `render_environment(rate 0, 5 s) 0`,
  `allocated 1920024`; `render_impact(rate 0) 0`, `allocated 249624`. None of it is ever reclaimed.
- **Repair:** one helper, "1 <= rate <= DH_MAX_SAMPLE_RATE", called first in these nine functions.

### E-10 (P-3) `process_fdn` with a NaN mix reports success and returns a NaN buffer
- **Where:** `src/acoustics.cyr:90`. `f64_clamp` passes NaN through; the function has an error return and does
  not use it. The comment says "mix is clamped to [0,1]".
- **Probe** `E_bridges`: `process_fdn(mix NaN) -> 0`, `non-finite samples out of a silent buffer: 1024`.
- **Repair:** `if (dh_is_nan(mix) == 1) { return DHVANI_ERR_INVALID_PARAMETER; }`, the 2.7.2 rule.

### E-11 (P-3) Two device comments that the yukti 2.5.1 bump made untrue
- **Where:** `src/device.cyr:26-27`: `dhvani_device_name` is said to be 0 when the file "has no name: line".
  Since yukti 2.4.1 a blank or missing name falls back to the `id:` line (ASoC and SOF cards).
  `src/device.cyr:42-43`: "32 cards, devices 0..99 in yukti's parser". The parser takes 0..255 for both.
  The sort key is still right (card * 4096 + device).
- **Probe** `E_graph2`: `no name: line, id: ALC257 -> ALC257 Analog`;
  `parser: pcmC200D150p 13145600` (accepted: card 200, device 150).
- **Repair:** correct both comments. Note that vani opens cards and devices 0..99 only.

### E-12 (P-3) `is_bypassed` answers the raw flag
- **Where:** `src/graph.cyr:158-160` (`node_is_bypassed`) and 634 (`plan_is_bypassed`), documented as
  "1 if bypassed ... else 0". `set_bypass(node, 2)` stores 2, and the graph treats only 1 as bypassed.
- **Probe** `E_graph2`: `set_bypass(2) returns 1`, `is_bypassed 2`,
  `the node ran (output differs from input) 1`, `plan_is_bypassed 2`.
- **Refutation tried:** ADR 005 defines leaving a bypass as "1 to any other value", so running is right and
  the readout is wrong. The compressor, limiter, denoiser and multiband `is_bypassed` normalise.
- **Repair:** return 1 only when the flag is 1.

### E-13 (P-3) "Always yields a non-empty vec" is false
- **Where:** `src/g2p.cyr:24-25`. The sentinel is still sound (0 is failure), but a caller told the vec is
  never empty may index it.
- **Input:** `"#"`. Also `'`, `(`, `"`, `@`, `*`, `~`.
- **Probe** `E_last`: `'#' -> a vec of 0, speak -> a buffer of 0 frames`. `E_bridges`: 36 of 400 random
  English byte strings converted to an empty vec.
- **Repair:** say that text with nothing to speak gives an empty vec, and `speak` a 0-frame buffer.

### E-14 (P-3) The include chains in three headers do not build
- **Where:** `src/playback.cyr:8-9` and `src/device.cyr:8-9` leave out `dop.cyr`, needed since 2.11.0
  (playback also leaves out patra, which its own test includes first). `src/record.cyr:2` says "dep error
  only", but it calls `dh_vec_data` and `dh_imin` (simd) and `dh_vec_zeros` (buffer).
- **Probe** `E_chain`, playback's chain as written: `FAILED (compiler exit 1)`,
  `error: refusing to emit binary with 6 reachable undefined function(s)`, naming `DhDop_depth`,
  `DhDop_bytes`, `dh_dop_pcm_ch`, `dh_dop_frame_bytes`, `dhvani_dop_frames_for`, `dhvani_dop_pack`,
  `dhvani_dop_idle`. record.cyr's line was checked by reading.
- **Repair:** name the modules. Users of the bundle are not affected.

## Checked and sound

- **Graph nodes (`E_nodes`, 0 failures).** 17 forms: compressor, keyed compressor, limiter, saturator,
  convolution at 128 and 512, denoiser, oversampler (linear 2x and 4x, minimum phase 2x and 4x, one with a
  limiter stage and its reset), pitch shift (plain; and with transients, formants and channel lock),
  multiband (IIR, linear phase, low delay, sidechain). Each ran 60 cycles at 1 ch / 1 frame, 2 ch / 37,
  2 ch / 256 and 3 ch / 601 (past `max_block`), against a twin processor run directly:
  - same bits every cycle, with NaN, +/-Inf and 8.99e307 samples in the signal and the key;
  - 0 bytes per cycle outside the graph's own first-cycle buffers, including the first cycle of a reverb whose
    IR was loaded, or lengthened, after the node was made (`E_graph2`);
  - the live latency equal to the processor's before every cycle, through both bypasses and re-priming;
  - a fresh processor's output after the graph's bypass and after the processor's own;
  - no write into the source's or the key's live buffer, with fan-out;
  - continuous output across plan swaps that share the node.
- **0 inputs and 3 inputs:** the processor's output for silence, and for input 0 alone.
- **Channel-count mismatch, both ways:** the denoiser, oversampler, pitch and multiband nodes pass input 0
  through and still report their latency, as documented. The others process any count.
- **graph.cyr against rust-old:** compile, compensation (last write wins), levels, total latency, the bypass
  copy. Finished follows `is_drained`.
- **Playback and capture over the mock kernel (`E_io`, 0 failures),** 16 / 24 / 32 bits at 1, 2 and 6 channels:
  - the bytes at the device are the storage layout, with 4-byte S24;
  - frames, not bytes, go to vani; short, zero and negative returns are handled;
  - a handle of the other direction is refused;
  - 20,000 frames through the ring player and recorder with random block sizes, short transfers and errors
    arrive complete, in order, and allocate 0 bytes;
  - the Result pair passes through `player_drain` and `recorder_fill` intact, null handles included;
  - DoP writes and idle frames resume short writes correctly.
- **External symbols (`E-external-symbols.tsv`):** 66 names over 12 bundles.
  - The arity agrees for all 66. The types and units were checked by reading each definition.
  - 10 bridge renders gave the sibling's own bits when it was called directly with an f64 rate (`E_graph2`).
  - Only `F64_PI` has a second definition (shravan and the stdlib, same bits).
  - No dhvani name is defined in any bundle. With all bundles in one unit cycc reports one duplicate,
    `detect_format` (sankoch, shravan), which dhvani does not call.
  - None is a cycc builtin's name. The nearest, abaco's `f64_round_half_away`, rounds 2.5 to 3.
  - playback.cyr uses vani functions only, as it claims.
- **Bridges with hostile scalars (`E_bridges`):** 11 durations and 14 rates, NaN, Inf, subnormal and huge
  included; NaN rpm and load; bad enum codes; error handles; 7,200 random texts in 6 languages. No crash,
  hang or negative handle, and no non-finite sample in any returned buffer.
- **record.cyr:** 241,710 samples in random pushes come back exact, with at most one 512 KiB chunk per push.
  At the cap a chunk is dropped whole and a later smaller one still fits, as in the oracle.

## Suspicions not proven, and choices for you

- **The sample rate is never compared with the device's.** `playback_write` sends a 48 kHz buffer to a
  44.1 kHz device, and `capture_read` labels 44.1 kHz audio 48 kHz if told to (`E_io` prints both). Depth and
  channels are refused on a mismatch. Undocumented, so not counted.
- **`dhvani_playback_write` returns a short count but offers no way to resume.** The ring player and the DoP
  writers do. Its comment does not say the count can be short.
- **`finish()`, then the graph's bypass on and off, un-finishes the pitch node** (`E_graph2`: finished 1, then
  0). It follows from the 2.8.3 reset rule, but a host waiting for the finished flag never sees it.
- **`dhvani_record_finish` under a refused allocation** would cache and return an empty vec, losing the take.
  By reading only.
- **Long text to g2p:** shabda ends the process when an allocation is refused during a conversion and asks
  callers to limit untrusted text. `g2p.cyr` does not pass that on. By reading only.
- **goonj:** `generate_ir` with a NaN source coordinate gives an IR with one non-finite sample (`E_last`).
  dhvani's convolution reads it as 0, so nothing follows from it here.

## Not covered

- Real devices: `open` was run only with card numbers vani refuses, so configure, prepare and start were
  checked by reading, and `open_default` was not run.
- agnos and aarch64: x86_64 Linux only.
- The processors behind the nodes, except as the nodes use them.
