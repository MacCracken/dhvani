# Real-Time Safety Guide

## Overview

Audio processing runs in real-time (RT) threads where allocation, locking, and syscalls cause audio glitches. This guide documents which dhvani operations are RT-safe and which are not.

Cyrius runs a **free-less bump allocator**: an allocation is never reclaimed, so a per-sample or per-block `alloc()` in a render loop leaks unboundedly and eventually exhausts the heap. "Not RT-safe" here therefore means *worse* than in the Rust original — the hot path must allocate **zero bytes per sample/block**, reusing scratch owned by the processor struct. The tables use the Rust type and module names; the functions in the bundle (`dist/dhvani.cyr`) are `dhvani_*`: `BiquadFilter::process` is `dhvani_biquad_process`, `GainSmoother::smooth` is `dhvani_gs_smooth`.

## RT-Safe Types (no alloc, no lock, no syscall in hot path)

| Type | Module | Notes |
|------|--------|-------|
| `AudioBuffer` | `buffer` | Pre-allocated. `apply_gain()`, `clamp()`, `peak()`, `rms()` are allocation-free. So is mixing into a buffer you own (2.12.0): `clear()`, `copy_into()`, `add_into()`, `mix_into()`, `apply_gain_ramp()`, `add_into_ramp()`, `mix_into_ramp()` |
| `AudioClock` | `clock` | Pure arithmetic — `advance()`, `position_ms()`, `position_beats()` |
| `BiquadFilter` | `dsp::biquad` | `process()` and `process_sample()` — no allocation, fixed state. Use one or the other: a block with fewer channels resets the ones it does not carry (2.11.6), and `process_sample()` does not tell it about them |
| `SvfFilter` | `dsp::svf` | `process()` — allocation-free, safe for modulation |
| `Compressor` | `dsp::compressor` | `process()` — fixed state per channel |
| `MultibandCompressor` | `multiband` (2.3.4) | `process()` / `process_sidechain()`: 0 bytes per call at any block size (fixed 256-frame internal chunks over scratch made in the constructor; `enable_sidechain()` is a setup call). The setters redesign in place. IIR: no latency; `new_linear_phase()`: `dhvani_mbcomp_latency_frames()` = 256 + (taps − 1) / 2; `new_low_delay()` (2.8.1): 256 + delay, the bands still summing exactly |
| `EnvelopeLimiter` | `dsp::limiter` | `process()` — fixed state |
| Noise gate | `gate` (2.12.2) | `dhvani_gate_process()`, fixed state; `dhvani_gate_set_params()` copies into the gate: 0 bytes, and the gain goes on from where it is |
| `DelayLine` | `dsp::delay` | `process()` — pre-allocated ring buffer. Move a playing delay with `set_delay_ms()`, `set_feedback()` and `set_mix()` (the last two 2.12.0): a rebuilt one loses its echoes and leaks its ring, 3.8 MB for 5 s of stereo |
| `Reverb` | `dsp::reverb` | `process()` — pre-allocated delay lines. It makes a scratch row on its first block, and on one longer than any before. So do the de-esser, and a parametric EQ on the first block that it mixes with its dry signal: run one block of the largest size at setup |
| `ConvolutionReverb` | `dsp::convolution` | `process()`: struct-owned buffers, 0 bytes per block, once its channels are made. The first block makes them (222 KB for a 3,000-sample IR in stereo): call `dhvani_conv_ensure_channels(conv, channels)` at setup, or use the graph node, which does. It streams with one block of latency (`dhvani_conv_latency_frames`), so report it to compensation |
| `StereoPanner` | `dsp::pan` | `process()` — stateless |
| `Denoiser` | `denoise` (2.4.2) | `process()`, `set_reduction_db()` and `reset()`: 0 bytes per call (history, queue, spectra and per-bin state are made in `new()`). In place at any block size; latency `dhvani_denoiser_latency_frames()` = N − 1 |
| `Resampler`, low-latency | `resample_rt` (2.8.1) | `dhvani_resampler_new_min_phase()`: the same calls but for a `seek()` past frame 0, which it refuses, and the same 0 bytes per call, over IIR halfbands and a short fractional stage. Lookahead of a few frames (5 at 48 → 44.1 kHz GOOD, against 85); the signal comes out `dhvani_resampler_dc_delay()` output frames late at low frequencies |
| `Oversampler`, minimum phase | `oversample` (2.8.1) | `dhvani_oversampler_new_min_phase()`: `up()` / `down()` / `process()` as `new()`'s, 0 bytes per block. Delay a few base frames (4 at 2× GOOD, against 79), `dhvani_oversampler_dc_delay()` exactly at 0 Hz |
| `Resampler` | `resample_rt` (2.8.0) | `push()` / `pull()` / `process()` / `prime()` / `finish()` / `reset()` / `seek()`: 0 bytes per call (every stage's FIFO, the fractional stage's table and, since 2.12.8, its weights for each phase are made in `new()`). Input lookahead `dhvani_resampler_latency_frames()`; after `prime()`, `process()` returns exactly ceil(N · target / source) frames in all after N in, the offline output delayed by `dhvani_resampler_delay_frames()`. `process()` takes a block whole or refuses it (2.8.3: `DHVANI_ERR_LENGTH_MISMATCH` when output left unpulled after `push()` would back it up); input past a per-instance frame limit (181 days at 768 kHz) is refused until `reset()`. `seek(frame)` goes on from any input frame, back or ahead, with the bits of one whole run (2.12.9), and takes the time of a few additions |
| `Stretcher` | `stretch_rt` (2.4.1) | `push()` / `pull()` / `process()` and the setters: 0 bytes per call (FIFOs, phase rows and the kernel table are made in `new()`). Input lookahead `dhvani_stretcher_latency_frames()`; `prime()` then `process()` returns full blocks, pitch changes included (2.8.3: a raise glides in). `dhvani_stretcher_output_delay()` is how late the output is; a pitch change moves it. **Below a stretch × pitch of 0.5 it does twice the work** for a second of output (2.11.7, ADR 009): budget a block at 0.25×, not at 1× |
| `Envelope` | `dsp::envelope` | `tick()` — pure arithmetic |
| `Lfo` | `dsp::lfo` | `tick()` — pure arithmetic |
| `Oscillator` | `dsp::oscillator` | `sample()` — pure arithmetic |
| `GainSmoother` | `dsp::gain_smoother` | `smooth()` — pure arithmetic |
| `GraphProcessor` | `graph` | `process()`; a plan swap reuses the processor's buffers (2.3.3). `process_parallel` was not ported |
| `GraphSwapHandle` | `graph` | `swap()` stores the plan in the processor's pending cell: 0 bytes, no lock. The next `process()` takes it and reuses the processor's buffers; it allocates for a plan with more nodes, or more inputs into one, than any before (and for compensation, below). Swap between cycles, on the thread that calls `process()` |
| Graph nodes | `graph_nodes` (2.8.2) | Compressor (plain, keyed), limiter, saturator, convolution, denoiser, oversampler and pitch-shift nodes: 0 bytes per cycle. Build them off the RT thread; `dhvani_conv_graph_node(conv, channels)` makes the reverb's channel state up front |
| A mixer's nodes | `graph_nodes` (2.12.1) | Input (`push()` copies into its own queue), gain, pan, both EQs, gate (2.12.2), de-esser, delay, reverb, mixer and meters: 0 bytes per cycle, once the de-esser, the reverb and an EQ with a dry mix have made a scratch row, as above. Set gains on the nodes and everything else on the processors, between cycles: nothing needs a recompile |
| `LevelMeter` | `meter` | `process()`, fixed state; read it with the scalar getters or `*_into` forms |
| `Player` | `playback` | `dhvani_player_push()` / `dhvani_player_drain()` — packs into a reusable scratch, writes to a lock-free vani ring, zero bytes/block |
| `Recorder` | `playback` | `dhvani_recorder_fill()` reads the device into a lock-free vani ring; `dhvani_recorder_read()` / `_read_into()` decode into reused storage (2.3.3). Zero bytes/block on both sides |

## Non-RT Types (may allocate or block)

| Type | Module | When it allocates |
|------|--------|-------------------|
| `dhvani_buffer_from_interleaved()` | `buffer` | Allocates the 32-byte header. It keeps the caller's vec and copies nothing, so the buffer and the vec share their samples |
| `dhvani_buffer_silence()` | `buffer` | Constructor allocates |
| `mix()`, `clone()` | `buffer` | A new buffer per call, for good. In a render loop use `mix_into()` and `copy_into()` (2.12.0) |
| `resample_linear()` / `resample_sinc()` / `resample_multistage()` | `buffer::resample`, `resample_hq` | Allocates output buffer; use `DhResampler` (`resample_rt`, 2.8.0) on the RT thread |
| `dhvani_time_stretch()` / `dhvani_pitch_shift()` | `stretch` (2.4.0) | Offline: allocates the output and O(window) scratch per call (2.7.0). The real-time form is `Stretcher` (2.4.1) |
| `Graph::compile()` | `graph` | Allocates the plan: the sorted order, a copy of the node table, and the vecs that hold each node's inputs and latency |
| `ParametricEq::new()` | `dsp::eq` | Allocates band vector |
| `spectrum_fft()` | `analysis::fft` | Allocates work buffers |
| `measure_r128()` | `analysis::loudness` | Allocates K-weighted copy |
| `RoutingMatrix::apply()` | `dsp::routing` | Allocates output buffer |
| `AutomationLane::add()` | `dsp::automation` | May reallocate breakpoint vector |

## Memory That Comes Back

`alloc()` gives nothing back, so all of the above is there until the program ends. A program that makes sounds again and again
takes the forms with `_a` (2.12.8, [ADR 028](../decisions/028-an-allocator-in-the-constructors.md)) and an arena for each:

```cyr
var arena = arena_allocator(0x100000);
var r = dhvani_resampler_new_a(arena, 44100, 48000, 2, DH_RESAMPLE_GOOD, 1024);
if (r == 0) { return 1; }                   # bad arguments, or the arena has no more
# ... dhvani_resampler_process(r, in, out), which allocates nothing ...
reset_via(arena);                           # r is gone, and its memory is back
```

- Buffers and the pool, the clock, the limiter, the graph with all its nodes, and the resamplers have them. The other processors
  don't yet.
- What an object takes later comes from its Allocator too: a graph's tables and plans, a processor's buffers and delay lines. So
  a processor that lives long and gets new plans grows its arena by each. `dhvani_graph_compile_a(al, graph)` puts a plan
  elsewhere, and it may go once a cycle has taken in the next one.
- They work beside running threads. `alloc_push` leads the forms without `_a` into an arena as well, but refuses for good once
  the program has started a thread.

## RT-Thread Pattern

The device sink is a vani ALSA PCM (see `production.md`); the RT loop feeds it
through a lock-free ring **Player** whose scratch and ring are pre-allocated
off the hot path:

```cyr
# Setup (off the RT path): pre-allocate the ring + reusable scratch once.
# ring_bytes = ring capacity, max_frames = largest block, 2 channels.
var player = dhvani_player_new(65536, 1024, 2);   # 16-bit PCM by default
var dev = dhvani_playback_open_default_fmt(48000, 2, 16);   # 0 if no device

# RT loop: push producer blocks, then drain to the device.
# dhvani_player_push_from packs into the reusable scratch and writes the vani ring —
# zero bytes allocated per block. It returns the FRAMES written, fewer than the block's
# when the ring is full: go on from there next cycle, or that audio is lost.
var block = produce_block();                # a pre-sized AudioBuffer you own
var done = 0;
while (running) {
    var n = dhvani_player_push_from(player, block, done);
    if (n > 0) { done = done + n; }
    dhvani_player_drain(player, dev);       # vani_play_from_ring, no alloc
    if (done == dhvani_buffer_frames(block)) { block = produce_block(); done = 0; }
}
```

`dhvani_playback_open_default_fmt` is in `src/device.cyr`, which is not in the bundle: include
it after the bundle, with yukti and vani (and what they need) before both. With the bundle and
vani alone, open an endpoint you know: `dhvani_playback_open_fmt(card, device, 48000, 2, 16)`.

For a graph render, compile the plan off the RT path (`compile()` allocates)
and hand it over with the non-blocking swap handle; the RT `process()` is
allocation-free and returns a reference to the processor's internal buffer.

A compiled plan's total latency and compensation delays hold until a node's latency
moves: an IR loaded or emptied, the denoiser's or the multiband compressor's own bypass, a
pitch change or a re-primed pitch shift, or a node bypassed in the graph (which then
reports 0). Poll `dhvani_plan_is_stale(plan)` at control rate (it allocates nothing), and
when it says 1, compile again off the RT path and swap (2.8.2, ADR 019). The plan reports
`dhvani_plan_connection_delay()` per connection, and `dhvani_graph_proc_set_compensation(proc, 1)` has the
processor apply it (2.12.3, ADR 026). It is off in a new processor, as in rust-old. The first cycle after it is
turned on, or after a swap, allocates when a node has to wait longer than its own line and every spare one are
long, when the nodes and the connections that wait need more blocks together than were ever made, or when more
connections wait than there was room for. A plan with a longer delay than any before does, and so can one with a shorter. With or without it, so does a swap to a plan with
more nodes, or more inputs into one node, than any before.
Recompiling allocates, so do not follow every step of a pitch automation lane with one
(2.8.3).

## Guidelines

1. **Pre-allocate everything** before entering the RT loop
2. **Never call** `dhvani_buffer_from_interleaved()`, `dhvani_buffer_silence()`, `mix()` or `resample_*()` from the RT thread: they allocate, and the free-less allocator never reclaims it. For live rate conversion, build a `DhResampler` off the RT thread and `process()` on it
3. **`AutomationLane::render_fast()`** is RT-safe if the lane is pre-built
4. **Parameter changes** are RT-safe where they redesign in place: `set_frequency()`, `set_band()`, and the `set_params()` of the biquad, SVF, EQ (2.11.6), compressor, limiter, de-esser and reverb. **Four allocate:**
   - `dhvani_eq_set_params()` when the band count changes. With the same count it allocates nothing, but it restarts every band's filter, which can click: to move one band under a signal, use `dhvani_eq_set_band()`
   - `dhvani_moddelay_set_params()` allocates when the delay gets longer
   - `set_sample_rate()` on the reverb and the modulated delay rebuilds the rings
   - `dhvani_conv_set_ir()` allocates for a longer IR

   **Bypass toggles** are too: leaving a bypass restarts the processor's stream in place, allocation-free (2.8.3, ADR 005), so call `set_bypass` between blocks on the render thread, as any setter

   **A block with fewer channels** than the last resets the channels it does not carry, in the biquad, SVF, EQs, delays and reverb (2.11.6, ADR 005). It allocates nothing, but a delay or reverb clears those rings in that one block
   **A sample rate past 768,000** changes nothing: every `set_sample_rate()` answers `DHVANI_ERR_INVALID_SAMPLE_RATE` (2.11.7)
5. **Graph plan swaps** happen between cycles on the render thread; there is no lock (the oracle's `try_lock` became a plain pending cell)
6. **`SvfFilter`** is preferred over `BiquadFilter` for modulated parameters (no coefficient discontinuities)
