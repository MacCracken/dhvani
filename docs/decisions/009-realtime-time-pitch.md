# ADR 009: real-time time stretch and pitch shift stream the 2.4.0 vocoder through two FIFOs

## Status
**Accepted** (2026-12-01, 2.4.1). This is the second item of the 2.4.x "Advanced DSP" line
(`roadmap.md`). There is no rust-old oracle. The reference is the offline vocoder of
ADR 008: with fixed settings the stream must reproduce it bit for bit.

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
     of `src/stretch.cyr` and shared.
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
     also limited to 0.25–4, so the analysis hop never passes the window and no input
     goes unanalysed.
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
  - The FIFOs are (4N + B) and (4N + 4B + 130) frames, 305 KB.
  - The accumulators, phase rows and vocoder scratch take the rest.
  - The 128 KB kernel table is shared across stretchers.
- **Settings changes are steps.** A host that wants a glide calls the setters per block.
  Each change starts a new segment, so the output length after `finish()` follows the last
  settings: exact for one segment, within the lookahead otherwise.
- **Still open**, from ADR 008's limits:
  - transient handling (phase reset at onsets);
  - cross-channel phase locking for wide stereo;
  - formant preservation.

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
