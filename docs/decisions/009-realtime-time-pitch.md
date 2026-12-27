# ADR 009: real-time time stretch and pitch shift stream the 2.4.0 vocoder through two FIFOs

## Status
**Accepted** (2026-12-01, 2.4.1). This is the second item of the 2.4.x "Advanced DSP" line
(`roadmap.md`). There is no rust-old oracle. The reference is the offline vocoder of
ADR 008: with fixed settings the stream must reproduce it bit for bit. Amended up to 2.11.7
(the hop below a vocoder ratio of 0.5).

## Context

2.4.0's `dhvani_time_stretch` / `dhvani_pitch_shift` are offline: they take a whole buffer,
allocate its output and O(window + output) scratch, and return. Two kinds of consumer need
the same processing live:
- **A player's speed control (jalwa) or a DAW's warp (shruti).** The tempo changes while
  playing, and the output is pulled by the device.
- **A pitch-shift effect in a chain (kiran, live voice).** Fixed blocks go in and the same
  number come out, at a constant latency.

Both need it allocation-free per call under the free-less bump allocator, and the 2.4.0
pitch read-back was too slow for real time: one second of stereo took 454 ms, four trig
calls per tap.

## Decision

1. **Push / pull over two FIFOs.** `dhvani_stretcher_new(channels, rate, window, max_block)`
   allocates everything:
   - an input FIFO, a stretched-sample FIFO and one overlap-add accumulator;
   - per-channel phase rows, the vocoder scratch and the read-back weight row;
   - the FFT's twiddle table, built by a warm-up transform.

   Then:
   - `push(buf)` appends input and runs vocoder frames as their windows complete.
   - `pull(buf)` reads output back from the stretched FIFO, running more frames as needed.
   - Both return frame counts. A full FIFO takes part of a push; pull, then push the rest.
   - `process(buf)` is push + pull in place, for stretch 1 (the effect form).
   - `finish()` ends the input, and `reset()` returns to the stream start.

   Every call after `new()` allocates nothing. The suite asserts 0 bytes across process,
   push, pull, every setter, finish, reset and prime.
2. **The same frames as offline, so the same bits.**
   - **Shared code.** The per-frame vocoder (`dh_pv_synth`: FFT, identity phase locking,
     inverse FFT, synthesis window) and the read-back (`dh_pv_read_one`) are factored out
     of `src/stretch.cyr` and shared. *`dh_pv_synth` went in 2.10.1: the frame is now
     `dh_pv_analyze`, `dh_pv_phase_step` and `dh_pv_resynth`, still shared (ADR 008).*
   - **Same frame positions.** Frame m sits at `seg_p0 + (m − seg_m0) · hs / (stretch ·
     pitch)`, rounded. From the stream start that is the offline `m · hs / ratio` to the
     bit.
   - **Same output.** Each frame's first hop is final once the frame is added, so it is
     normalized by the summed squared window and moved to the stretched FIFO. The first
     N/2 samples, the centring pad, are dropped, as offline drops them.
   - **Same ending.** After `finish()`, the stretched stream stops at round(s(n)) and the
     output at round(n · stretch), matching the offline lengths and edge handling.
   - **Checked.** `tests/stretch_rt.tcyr` checks bit equality against both offline entry
     points for push blocks of 1–20000 frames and pulls of 1–4096, windows 256–2048, mono
     and stereo.
3. **Settings change between calls, without a jump.**
   - `set_stretch`, `set_pitch` and `set_pitch_semitones` start new position segments at
     the current point. The next vocoder frame keeps the input position the old settings
     gave it, and the next output frame keeps its stretched-stream position.
   - Tempo takes effect from the next frame, pitch from the next output frame.
   - Stretch and pitch are each limited to 0.25–4. Their product, the vocoder ratio, is
     also limited to 0.25–4, so the analysis hop never passes the window. *That did not
     mean every sound was heard: see "Amended in 2.11.7".*
4. **Lookahead, not a start delay.**
   - Output frame 0 lines up with input frame 0, so there is nothing to discard at the
     start. The cost is lookahead: output j needs input up to j / stretch +
     `latency_frames()`.
   - The bound is ceil((reach + N/2) / (stretch · pitch) + 0.5) + N/2. Reach is the
     read-back's taps; it is 0 at pitch 1, where the read-back copies the stretched
     sample.
   - At the default 2048 window and pitch 1 that is 2,049 frames (46 ms at 44.1 kHz).
   - `prime()` pushes that much silence; from then on `process()` returns full blocks,
     checked at pitches 0.25–4 and blocks of 64–1000.
   - The suite measures the lookahead actually seen and checks the report is never below
     it and at most one analysis hop above it.
5. **A table-driven read-back kernel** (also the offline pitch shift's).
   - **The table.** The Blackman-Harris windowed sinc, 1,024 entries per zero crossing
     over 16 crossings (128 KB), built once per process. A weight is a linear
     interpolation between two entries.
   - **Accuracy.** The interpolation error is under 4e-7 of the peak weight. At whole
     crossings the weight is the table entry, so the factor-1 identity stays exact.
   - **Against 2.4.0.** Offline pitch output moves by at most 4.9e-7 on ±0.5 noise.
     Offline stretch is bit-identical.
6. **Bad input**, as offline (ADR 005, ADR 008):
   - A non-finite pushed sample is taken as 0. The output is bit for bit the output for 0
     there, and never non-finite.
   - A buffer with the wrong channel count is refused untouched.

## Consequences

- **Cost.** Measured in `BENCHMARKS.md` (2.4.1).
  - The streaming path does the offline path's arithmetic plus the FIFO copies.
  - The table read-back makes the offline pitch shift several times faster.
- **Memory per stretcher** (stereo, default window, 512-frame blocks): about 0.5 MB.
  *0.59 MB at 2.11.4.*
  - The FIFOs are (4N + B) and (4N + 4B + 130) frames, 305 KB.
  - The accumulators, phase rows and vocoder scratch take the rest.
  - The 128 KB kernel table is shared across stretchers.
- **Settings changes are steps.** A host that wants a glide calls the setters per block.
  Each change starts a new segment, so the output length after `finish()` follows the last
  settings: exact for one segment, within the lookahead otherwise.
- **Still open**, from ADR 008's limits:
  - transient handling (phase reset at onsets); *done in 2.10.1, see below;*
  - cross-channel phase locking for wide stereo; *done in 2.10.0;*
  - formant preservation; *done in 2.10.2.*

  They are demand-gated quality items, not part of the 2.4.x line.

## Amended in 2.6.3 (the 2.6.x close-out sweep)

- **`finish()` maps the input's end through the right break.** When a setting changed
  while input was buffered (pushed, not yet pulled), the output timeline's break was put
  at the output frame already pulled. The new settings only reach the output at the frame
  that reads the first vocoder frame m vocoded at them.
  - That miscounted the backlog by (s_new − s_old) a frame. Stretch 1 → 2 after 8000
    buffered frames ended in 7,680 frames of padding, and 2 → 1 cut the input's last
    2,000 frames.
  - The break is now (j*, pos(m)), where j* is the output frame that reads frame m's
    stretched position through the read-back segment just begun. That is exact for any
    mix of stretch and pitch changes.
  - With constant settings there is no break, and the length is still round(n × stretch)
    exactly.
- **`process()` chunks a block larger than `max_block`.** One push took only what fit,
  and the rest of the input was lost silently. It now pushes and pulls in chunks of
  max_block.
- **The phase rows are cleared of non-finite values** (ADR 008).

## Amended in 2.7.0 (the offline calls run this engine)

- **The offline calls are now a driver for this engine** (ADR 008). They feed the whole
  buffer in blocks of one window and pull into the output, and their scratch drops from
  O(output) to this engine's O(window).
- **The checks move.**
  - The "same bits as offline" checks in `tests/stretch_rt.tcyr` now show that any push
    and pull blocks give what window-sized blocks give.
  - The independent reference is the 2.6.3 whole-buffer loop, which `tests/stretch.tcyr`
    keeps and checks the offline calls against.
- **Pitch exactly 1.** Decision 2 said the stream equals both offline entry points. At
  pitch exactly 1 that was true for the stretch only: the offline pitch shift ran the
  sinc read-back, which moved the samples by up to 1.1e-16. Both now read the stretched
  sample itself.
- **`dh_str_build`** is `new()` without the 768 kHz cap on the rate, for the offline calls,
  which take any rate ≥ 1. `new()` keeps the cap.

## Amended in 2.8.2 (a graph node)

ADR 019 has the detail.
- **`dhvani_stretcher_graph_node(st)`** wraps a stretcher at stretch 1 as a real-time
  pitch-shift node. It primes the stretcher on the first block (and the first after a
  reset), so the output starts aligned.
- **Its latency is frames in minus frames out**, which at stretch 1 is exactly how late
  the output is. Pitch changes keep it: `latency_frames()` is an upper bound, and the
  delay primed in was enough after every change measured (±24 semitones). A reset
  re-primes at the latency of that moment.
- **`dhvani_stretcher_is_drained()`** (new) is 1 after `finish()` once every output frame
  has been pulled. The node drains the tail after `finish()` and reports itself finished
  then.

## Amended in 2.8.3 (the 2.8.x close-out sweep)

### A pitch raise glides in (user decision, 2026-12-02)

- **The defect, since 2.4.1.** A pitch raise mid-stream left a stretch of silence in
  `process()`'s output.
  - A change starts a new read-back segment at the next output frame. The S stretched
    samples already made ahead of it were made for the old settings, and were read at the
    new pitch at once.
  - At a higher pitch they run out sooner, and the read reaches the first frame at the
    new settings before the input pushed so far has supplied it. The pull comes up short,
    and `process()` fills the rest of the block with silence.
  - Measured on 2.8.2 (window 1024, 64-frame blocks, the worst of the change's phase):

    | change | silence |
    |---|---:|
    | +1 semitone | 14 frames |
    | pitch 1 → 2 | 80 |
    | 1 → 4 | 144 |
    | 0.5 → 1 | 192 |
    | 0.25 → 4 | 848 |

  - The worst case is about 0.85× `latency_frames()` at every window from 256 to 2048.
    Lowering never left silence, except for a step off pitch 1 (1 → 0.999: 14 frames),
    for the reason below. The 2.4.1 check of full blocks after `prime()` held only at a
    fixed pitch.
- **The decision: the span already made plays at a rate of its choosing**
  (`dh_str_reseg_glide`).
  - When the new pitch is above the current read rate, and the input in hand does not
    cover reading the span at the new pitch, the span is read at the largest rate below
    the new pitch that does cover it, with that rate's read-back kernel.
  - "Covers" means two checks. Counted in input frames from the first new frame's
    position, the input in hand plus the span's length at that rate must reach the new
    settings' lookahead. And the first new frame's window must be in by the time the
    read comes within its kernel's reach of the samples that frame finalizes: from
    m · hs − N/2, since the first N/2 stretched samples are dropped.
  - If no rate above the old one fits, the span plays on at the old rate and kernel, and
    the new pitch starts at the break.
  - So a raise lands when the span has played: its S stretched samples, up to about
    three quarters of a window, take S / r output frames. Measured at window 1024 and
    48 kHz: 16 ms from pitch 1, 32 ms from 0.5, 53 ms from 0.25. The span plays at a pitch
    from the old one up to the new.
  - From a steady stream primed at the old pitch, the input in hand rarely covers more
    than the old rate, so the span usually plays on at the old pitch and the new one
    starts at the break. A real glide takes slack, as after a lowering: 1 → 0.5 → 2 read
    its span at 0.93.
  - Every lowering, and every change the input in hand covers, takes the 2.8.2 path: from
    the same state, the same output bit for bit. A lowering adds delay, and so never runs short in a primed stream.
- **Rejected:**
  - Priming with headroom for the worst raise. It keeps the pitch response immediate,
    but costs about 0.85× the latency on top, for every primed stretcher.
  - Leaving the silence, with a fix scheduled in 2.10.x.
- **Pitch 1 counts the read-back's taps.**
  - At pitch 1 on whole positions the read-back copies a stretched sample, so 2.8.2's
    `latency_frames()` left out the kernel's 16 taps. A primed stream at pitch 1 then had
    no room for the kernel every other pitch reads with. No change off pitch 1, in either
    direction, fitted without silence or a dip below the old pitch.
  - `latency_frames()` now counts the taps at pitch 1 too, and `prime()` pushes it: 1,041
    frames at window 1024 and 2,065 at the default 2048 (2.8.2: 1,025 and 2,049; Decision
    item 4 above gave 2,049). It is still a bound of the lookahead seen, within one hop.
- **`dhvani_stretcher_output_delay()`** (new) is how late `process()`'s output is at
  stretch 1:
  - frames in minus frames out (`prime()`'s silence and any short pull included), plus how
    far settings changes moved the output timeline, rounded;
  - a lowering adds to it, and a raise gives back what the input in hand allows;
  - after `finish()` it keeps the value `finish()` saw, while the tail drains.
- **The 2.8.2 amendment was wrong.** It said pitch changes keep the delay. That was
  measured on frames in minus frames out, which a change does not move, but the output
  timeline does move: 1 → 0.5 made the output 640 frames later than reported. The node
  now reports `output_delay()` (ADR 019).
- **Verification** (`tests/stretch_rt.tcyr`, `sweep_2_8_3`):
  - no block comes up short at windows 256, 1024 and 2048, for 9 changes at 4 phases each:
    raises from 0.25, 0.5, 0.71, 1 and 2, the step back from 0.5 to 1, and steps of
    0.001 either side of pitch 1;
  - none either in 300 blocks of random changes every 1 to 4 blocks, over the whole range
    and as a ±1 semitone vibrato, and the delay stays at or above the lookahead;
  - an impulse after 1 → 0.5 → 1 and after 1 → 2 → 1 comes out `output_delay()` late, to a
    frame;
  - the delay holds through a drain;
  - 200 blocks of changes and glides allocate 0 bytes;
  - white-box tests of the two fit checks, each failing alone;
  - a raise the input in hand covers takes the 2.8.2 path;
  - a 16 kHz tone made at pitch 0.5 comes through a glide's span (rate 0.93), which the
    new pitch's kernel would cut;
  - `set_stretch` in the middle of a glide keeps it.

  **Mutation:** 15 mutants of the glide and the delay. 14 are caught, 5 of them by the
  white-box, kernel and `set_stretch` tests added for them. The last, the glide loop's
  lookahead bound, was equivalent: the first-frame check implies it, to within half a
  frame, at any rate under the new pitch. Its line is gone.

  On the 2.8.2 sources, the changes leave 161 short blocks and the random runs 379.

## Amended in 2.10.0 (the channel lock)

- **`set_channel_lock(on)`** locks the channels' phases (ADR 008's 2.10.0 section: one
  rotation per peak region, shared by every channel). It is off by default, so a stream's
  output is 2.9.5's bit for bit unless the caller turns it on.
  - It is a setting: `reset()` keeps it, and a change takes effect from the next vocoder
    frame.
  - Locked or not, the stream equals the offline calls bit for bit for any blocks: the
    locked stream equals `*_locked_win`.
- **The frame pump** runs a locked frame in three steps: every channel's analysis, the
  lock across them, then each channel's synthesis and overlap-add. Unlocked, or with one
  channel, it runs each channel alone, as before. Both allocate nothing.
- **The graph's pitch node** keeps the default (unlocked).

## Amended in 2.10.1 (transients)

### What smears, and what does not fix it

A frame places everything it holds at its own output position: an attack t0 that frame m
analysed at a_m plays at m · hs + (t0 − a_m). At any ratio but 1 those places drift apart
by hs − ha a frame, so the four or so frames that hold an attack play it four or so times,
spread over about a window: the smear (46 ms at 2048 and 44.1 kHz).

The roadmap planned to detect transients and reset the phase there, as Rubber Band's
"crisp" mode does. Measured on a prototype, that does nothing for the smear. At 1.5× a
noise burst's attack ramps in over about 8 ms, with energy 10 ms early, whether its frame
resets or not: the reset fixes one frame's phases, and the smear is the frames' places.

What fixes it is the other half of Rubber Band's approach, its stretch calculator: the
frames across the transient hold ratio 1, so every one places the attack where the reset
frame did. The prototype then rebuilt the attack as played. Doing that in this engine
meant reworking its frame positions (a user decision, 2026-12-03: "build it properly").

### Decision

- **Opt-in:** `set_transients(1)`, and `DH_PV_OPT_TRANSIENTS` in the offline `*_opts`
  calls (ADR 008). Off, the engine is 2.10.0's bit for bit, and the detector does not run.
  Switched on mid-stream, the next frame only primes the detector, which did not follow
  the frames while off, so the switch is never taken for a transient.
- **The detector**, on every channel's magnitudes summed, against the previous frame's:
  the share of the magnitude in bins 1 .. N/2 that rose by 3 dB or more (from silence, a
  bin rises once it passes 1e-8).
  - This is Rubber Band's real-time "percussive" curve with each bin weighted by its
    magnitude. Rubber Band counts the risen bins, and on a steady 440 Hz sine its far
    leakage bins, which swing with the tone's phase, made a third of the count rise at
    random: 25 false transients in 2 s. Weighted, they make no share: 1 (the tone's own
    start), and 1 on a vibrato chord, 0 on white noise, all four of four noise bursts.
  - **The decision is Rubber Band's real-time rule:** a frame is a transient when its
    share passes 0.35 and 1.1 × the previous frame's, at least 50 ms (of input) after the
    last.
- **At a transient** every channel keeps its analysis phases (a reset), and:
  - **its frame moves so that the attack plays on the grid.** From the reset frame an
    attack d samples past the frame's centre plays d after the frame's output position,
    where the grid wants it pv × d after, so the frame re-reads −(pv − 1) × d on, at most
    half a window either way. d is the attack's onset, found in two steps:
    - **roughly,** in the frame that passed the detector: the centre of its new energy,
      from the phase slope across the risen bins, energy-weighted (a click n0 samples into
      a frame turns bin k by −2π k n0 / N: the group delay Röbel 2003 locates transients
      by);
    - **then exactly,** in a frame centred there: those bins, and the ones that rose from
      the first frame to this one, back in time (an inverse FFT of each channel), their
      energy in blocks of 16 samples. The onset is where the first block that holds a
      quarter of the largest fills, interpolated within it;
  - **the window after it holds ratio 1:** the next 4 frames advance by hs, the synthesis
    hop. Each puts the attack where the reset frame did.
- **Why two steps.** Neither estimate holds alone (measured on noise bursts, 1.5× and 2×):
  - The first frame to reach an attack can hold only its first samples, under the window's
    tail. Over a noise floor 32 dB down, the floor's bins that rose by chance pulled the
    energy's centre to the frame's middle, and attacks played 5–9 ms early.
  - A frame centred on an attack gives the centre of its energy, which trails the onset
    by the attack's decay: 2.4 ms late at 1.5× and 4.9 ms at 2×, on 50 ms bursts.
  - The second frame's own risen bins matter on tones. A first frame that holds 34 samples
    of a 1 kHz burst flags its far bins, risen from near silence, but not the tone's own;
    back in time, the missing lobe spreads over the whole frame, before the onset too, and
    put the onset 243 samples early.
  - The onset, from the centred frame, lands every case within 0.7 ms (below).
- **The time is paid back.** A hold moves the input position off the nominal grid, by
  hs − hs / pv a frame, kept as a deviation beside the grid (`dh_str_tpos`). The frames
  after the hold pay it back in equal steps: at least 8 of them, each hop between half the
  nominal hop and a whole window, so no input is read twice or skipped.
  - **Bounds:** ahead of the grid by at most a window; behind it by at most what two
    whole-window hops repay. A hold that would pass them is shortened, so near a 4×
    speed-up it shrinks to nothing (the reset stays).
  - **`finish()`** pays a deviation behind the grid at whole-window hops, so the input's
    end still plays.
- **Latency:** `latency_frames()` grows by 1.5 windows while transients are on (a hold's
  lead, and a moved frame's half window). The input FIFO keeps half a window more behind
  the next frame, for a frame that moves back. Its size is unchanged at four windows and
  a block: the pump takes a frame as soon as its window is in hand, so it never holds more
  than three windows and a block.
- **`output_delay()`** stays the nominal delay: around a transient the output runs off the
  grid by the deviation, then returns.

### Consequences

- **Measured** (`tests/stretch.tcyr`, `transients_2_10_1`, stretches 1.25, 1.5 and 2): the
  envelope (|x| largest per ms) 5 ms either side of an attack against the input's, as the
  largest difference (0 to 1); where the attack lands against the grid; and pre-echo, the
  30 ms before it above the input's:

  | Input | Transients on | Off |
  | --- | --- | --- |
  | Noise bursts | 0.05, within 0.11 ms, no pre-echo | 0.79–0.96, 4.1–4.9 ms early, 0.64–0.86 |
  | 1 kHz tone bursts | 0.06, within 0.14 ms, none | 0.50–0.62, 1.6–3.3 ms early, 0.44–0.59 |
  | Noise bursts over a 200 Hz bed at 0.5 | 0.12, within 0.3 ms, none | |
  | Noise bursts over noise at 0.02 | 0.02, within 0.07 ms, none | |
  | 150 Hz kicks over noise at 0.02 | 0.22, within 0.41 ms, none | |

  Probed further, beds up to 0.7 and floors 0.005–0.05 under the bursts: every attack
  within 0.7 ms. A kick's envelope is the loosest: 0.4 ms on a 150 Hz rise is 0.3.
  Lengths stay round(frames × ratio).
- **The stream equals the offline calls bit for bit** with transients on, locked or not,
  for any blocks; primed, `process()` gives full blocks at pitches 0.25–4 on bursts; no
  allocation per block.

## Amended in 2.10.2 (formants)

- **`set_formants(on)`** keeps the spectral envelope in place while the pitch moves (ADR
  008's 2.10.2 section). It is off by default, so a stream's output is 2.10.1's bit for
  bit unless the caller turns it on.
  - It is a setting: `reset()` keeps it, and a change takes effect from the next vocoder
    frame.
  - The frame pump scales the magnitudes between the phase step and the synthesis, for
    the pitch set when the frame is made. That is the pitch that reads the frame back,
    except in a raise's span read at a glide rate (2.8.3): those frames were made, envelope
    and all, for the old pitch. The span is at most about three quarters of a window.
  - No latency: the gain is the frame's own.
  - No state: the phases come from the analysis, before the gain. Switched on mid-stream,
    the output is the off stream's up to the switch and the on stream's, bit for bit, once
    the frames made before it have played out (803 frames at window 1024 and pitch 1.3).
  - 0 bytes a block: the envelope runs in the frame's scratch.
  - The stream equals the offline calls with `DH_PV_OPT_FORMANTS` bit for bit, for any
    blocks, locked or not, with transients or not.
  - The graph's pitch node keeps the default.
- **The 2.10.1 measurements were wrong** where the input's attack was found late. The test
  put the grid at the place found in the input times the ratio. That place is the first
  sample past a level, some samples into the burst, and the hold plays the attack as it
  was, so in the output it is that many samples after start × ratio, not ratio × that
  many.
  - Over the 200 Hz bed, |bed + burst| first passes 0.8 up to 40 samples in. The grid
    then landed inside the attack: a false pre-echo, and attacks off by up to 0.75 ms on
    other noise realizations.
  - On a 150 Hz kick the error hid a real offset. Its onset is found at the first 16
    samples that hold a quarter of the peak energy, about 0.9 ms in, and that point plays
    on the grid, so the kick's start is (r − 1) × 0.9 ms late.
  - Corrected, over 10 noise realizations (the envelope, the place, pre-echo):

    | Input | Transients on | Off |
    | --- | --- | --- |
    | Noise bursts | up to 0.09, within 0.23 ms, no pre-echo | 0.60–1.02, 3.4–5.0 ms off, 0.59–0.99 |
    | 1 kHz tone bursts | 0.06, within 0.18 ms, none | 0.49–0.62, 1.6–3.3 ms off, 0.44–0.59 |
    | Noise bursts over a 200 Hz bed at 0.5 | up to 0.19, within 0.3 ms, none | |
    | Noise bursts over noise at 0.02 | up to 0.05, within 0.27 ms, none | |
    | 150 Hz kicks over noise at 0.02, 1.5× | 0.19–0.29, 0.34–0.45 ms late, none | |
    | The same at 2× | 0.51–0.58, 0.84–0.88 ms late, none | |

    In an earlier sweep one noise realization gave 0.22 at 2×, an attack 0.3 ms late:
    noise's per-ms peaks move with a fraction of a millisecond.
  - The engine is unchanged. `tests/stretch.tcyr` corrects the grid and two bounds (the
    noise bursts' envelope 0.25, the kick's 0.7), and the transients group seeds its own
    noise, so that tests added before it no longer change its realization.

## Amended in 2.10.3 (the 2.10.x close-out sweep)

### What the sweep found

Four audits of the line, each claim proved with a probe on the 2.10.2 bundle, covered the
channel lock, the transient detector, the transient engine, and formants with the offline
options. The lock and formants held, doc wording aside. The transients of 2.10.1 held
only where their tests looked: sparse bursts at stretches 1.25–2, window 2048, 44.1 kHz.
- **An endless re-take (P-1).** The gap to the next transient counted from the moved frame.
  At pv > 1 a frame can move back before its attack; the held frames then met the same
  attack again, and again. At 16 kHz with window 2048 and stretch 3 (or 44.1 kHz with
  window 8192), one burst gave hundreds of transients, the stream fell silent and dropped
  its input, and the offline call returned 0.
- **Debts never paid (P-1).** A move with no hold (at strong speed-ups none fits) was never
  paid back, and a move during a payback was snapped away in one hop over a window by the
  payback's last step. At 0.25–0.4× the deviation grew to tens of thousands of samples,
  the input FIFO overflowed and `process()` dropped input without a word (it ignored
  `dh_str_feed`'s count: the long-standing `#must_use` warning).
- **Attacks off the grid (P-1).** The move left out the deviation: an attack during a hold
  or a payback played off the grid by pv × tdev. Bursts every 54 ms landed up to 1100
  samples out; 16ths at 120 bpm at 0.5× were 9–14 ms late.
- **The end lost (P-1).** A transient after `finish()` started a hold the frames left could
  not end.
- **Settings changed in a hold (P-2)** kept the old hold and payback (hops past a window,
  or under half the new one); at a 4× speed-up the payback divided by 0.
- **Every bin reset (P-1).** A transient reset the whole spectrum, so a steady tone under an
  attack, or beside it in another channel, dipped (−4.3 dB); and false transients (vibrato
  at large windows, noise at speed-ups or small windows) dipped steady tones by up to
  18 dB.
- **Smaller:** an attack in the first half window was never taken; switched on mid-stream, a
  moved frame could read zeros where input had been (the FIFO kept the extra margin only
  while transients were on); the least gap wrapped near INT64_MAX; past a stretch of 2 the
  half-window clamp left attacks up to 22 ms early, worse than with transients off.

### Decision (a user decision, 2026-12-03: "redesign the reset, harden the detector")

- **One attack, one transient.** The gap runs between attacks, from each one's rough
  position (the frame's centre plus the centre of its new energy, which costs no FFT).
- **The move counts the deviation:** mv = −(pv − 1)·d − pv·tdev, which leaves tdev at
  −(pv − 1)(d + tdev). It is held so that tdev stays within its bounds (a window ahead;
  behind, min(1.5 N, 2 (N − ha))), and the frame within the input the pump keeps: half a
  window on, 1.5 windows back. The input FIFO keeps two windows behind the next frame,
  transients on or off (its size, four windows and a block, is unchanged).
- **The hold** lasts while the held frames still hold the attack, ⌈(d − mv + N/2) / hs⌉
  frames (4 before), within the bounds.
- **The payback** is planned again after every move and every change of stretch or pitch,
  and spans a window of input at least (N / ha frames; 8 before, which at a speed-up
  outlasted the gap to the next attack). At a 4× speed-up, where the nominal hop is
  already a window, a debt behind the grid left by a change of settings is paid in steps
  of an eighth of the hop, skipping that much input.
- **No transient after `finish()`**; the stream's first frame may take one.
- **`process()`** pulls only into the part of its block already fed, and feeds the rest.
- **What rose is reset, the rest carries on.** At a transient's frame a region whose peak
  rose since the last frame keeps its analysis phases; every other region goes on at the
  frequency the last frame gave it, ψ = ψ_prev + ω_prev · hs (the frame moved, so its hop
  from the last one is no measure). The held frames reset what rose too. Locked, the
  decision is made on the summed magnitudes, and the relation between channels holds.
- **The detector** scores a frame against one at least a synthesis hop back (a ring of the
  last 4), and a bin rises only over the largest bin of that frame within a glide's reach:
  3000 Hz a second over the distance between them (Böck and Widmer's SuperFlux maximum
  filter). A bin that is not finite counts as silent.

### Rejected

- **An adaptive threshold** (a running mean plus k deviations): in a rhythm of 54 ms it rose
  with the attacks and missed most of them (2–10 of 68).
- **A twin frame a hop back at speed-ups:** frames a window apart can hold an attack anywhere,
  and against a frame a short hop back most attacks had already risen.
- **A wider glide** (6000 Hz/s and more): it would also hide tonal onsets near the partials
  sounding. A 6% vibrato on 880 Hz with its harmonics (upper partials gliding near
  10 kHz/s) still fires at window 4096: a known limit.
- **Placing the physical start of a slow attack on the grid:** the onset found, the first
  16 samples holding a quarter of the peak energy (−6 dB), is within the 6–15 dB under the
  peak where Vos and Rasch (1981) put a sound's perceived onset, so it is the perceived
  attack that plays on the grid. A 150 Hz kick's physical start is (r − 1) × 0.9 ms late.

### Consequences (measured; 44.1 kHz, window 2048 unless noted)

| Placement, worst over the bursts | 2.10.2 | 2.10.3 |
| --- | ---: | ---: |
| 1.5×, bursts every 54 ms | 858 samples | 4 |
| 0.75×, bursts every 54 ms | 1101 | 13 |
| 0.5×, 16ths at 120 bpm | 383–622 late | 3 |
| 1.5×, every 75 ms | 241 early | 4 |
| 3×, sparse | 969 early | 11 |
| 4×, sparse | 1102 early | 30 |
| 2×, window 8192 / 16384 / 65536 | 64.5 / 110.7 / 1672 ms late | ≤ 0.16 ms |
| 16 kHz, 3× and 4× | an endless re-take | ≤ 0.75 ms |

| Steady tones through transients (least 10 ms level) | 2.10.2 | 2.10.3 | off |
| --- | ---: | ---: | ---: |
| 330 Hz beside bursts in the other channel, 1.5× | 0.310 | 0.477 | 0.477 |
| 400 Hz in noise, 0.75× | 0.058 | 0.475 | 0.473 |
| The same, pitch 0.5 | 0.091 | 0.462 | 0.464 |
| A 3% vibrato, window 4096, 1.5× | 0.069 | 0.346 | 0.346 |

| False transients in 2 s (the signal's start not counted) | 2.10.2 | 2.10.3 |
| --- | ---: | ---: |
| White noise, window 2048, 0.25–1× | 4–10 | 0 |
| White noise, window 512, 0.25–1× | 18–32 | 0 |
| White noise, window 256, 0.25× / 0.5× | 32 / 34 | 5 / 3 |
| 440 Hz, 3% vibrato, windows 2048–8192 | 10–35 | 0 |
| 440 Hz at 0.5 in noise at ±0.25, 0.5× / 0.75× / pitch 0.5 | 8 / 2 / 8 | 0 |

- Every stream ends on the grid; streams equal the offline calls bit for bit for any blocks,
  with transients on and switched on mid-stream; no allocation per block.
- **Corrections to the 2.10.1 text:** "0 on white noise" held at 1.5× and window 2048 only;
  the steady tone's one transient was its end (a hard cut), not its start (2.10.3 takes the
  start, as the first frame, and none after `finish()`); "every channel keeps its analysis
  phases" is now the regions that rose.
- **The real-input transform** (`dh_fft_real_fwd` / `_inv`, ADR 008's 2.10.3 section) runs
  every frame's transforms; the stream's output moves by rounding only (−257 dB), and the
  vocoder is 22–33% faster. Transients on cost 3.6–6.8% on steady input.
- **Verification** (`tests/stretch_rt.tcyr`, `sweep_2_10_3`): every check fails on the 2.10.2
  sources. **Mutation:** 63 mutants, 58 caught, 4 equivalent (the cheap score check before
  the rough onset, `process()`'s pull into the fed part, the first frame's bin-centre
  frequencies, the rise width's floor), 1 redundant check removed. The first run left 16;
  eleven were test gaps, closed.

## Amended in 2.11.7 (the review of 2.11.4)

- **Below a vocoder ratio of 0.5 the frames are an eighth of a window apart in the output, not a
  quarter.** At 0.25× the quarter put them a whole window apart in the input. A Hann window is 0 at
  its ends, so what lay midway between two frames was all but lost: a burst of 0.8 came out at
  0.000003 in the worst place and 0.53 in the best. The first text called this "no input goes
  unanalysed", which was true only of the hop's size.
- **The hop belongs to the segment** (`dh_str_hop_for`). A setting that crosses 0.5 starts a new
  position segment, as every setting does, and its frames are `hs` apart from there. The phase
  step takes the distance to the last frame, which at the crossing is the old hop. The overlap-add
  divides by the windows that covered each sample, so it needs nothing more. The analysis hop is at
  most half a window at every setting now.
- **What it gives,** window 2048 at 0.25×, the worst and the best place for that burst: 0.068 and
  0.265 with transients off, and 0.58 at the worst with them on (0.012 before). Off, the best is
  half of what it was, since two frames share the burst.
- **What it costs:** twice the frames below 0.5, which is 1.86 times the instructions at 0.25× and
  1.88 at 0.4×. From 0.5 up nothing changes, bit for bit.
- **A transient is compared with a frame a quarter window back,** not one hop back, so its score
  reads the same at either hop.
- Streams still equal the offline calls bit for bit, across the crossing too.
