# Production Deployment Guide

## Build and packaging

There are no Cargo features. Build with the cyrius toolchain (what ships is the bundle):

```sh
cyrius deps                              # resolve/vendor deps into lib/
cyrius build src/main.cyr build/dhvani    # compile the smoke binary
cyrius distlib --all                     # (re)build the consumer bundles in dist/
```

`dist/dhvani.cyr` is the flat consumer surface. It **externalizes** abaco and
the synthesis siblings (naad/svara/…): a consumer includes the sibling bundles
it actually uses, in dependency order, alongside `dist/dhvani.cyr`. Dead-code
elimination drops what it doesn't reach, and the compiler warns of each function whose
sibling is missing. The `playback` bridge is in the bundle too, and needs vani. The
`device` enumeration module is separate (not bundled). Link the vani/yukti stack when
you want device I/O (see below). Do not edit what is in `dist/`; regenerate it with
`cyrius distlib --all`.

**Without the synthesis stack and the sound card,** take `dist/dhvani-core.cyr` (2.12.5, ADR 027). It needs abaco
alone, and beside abaco it compiles without a warning on x86_64, aarch64 and Windows:

```toml
[deps.abaco]
git = "https://github.com/MacCracken/abaco.git"
tag = "2.11.0"
modules = ["dist/abaco.cyr"]

[deps.dhvani]
git = "https://github.com/MacCracken/dhvani.git"
tag = "2.12.5"
modules = ["dist/dhvani-core.cyr"]
```

`cyrius deps` vendors dhvani's other `[deps]` all the same, and a build compiles them: 18.9 MB of source with the core
and abaco, of the 24 MiB that a program may have. `dce = true` in `[build]` keeps them out of the program. They bring
warnings of their own: `detect_format`, which sankoch and shravan both define, and on Windows `is_err`, which shravan calls,
and the size of the relocation table. Those are not dhvani's (roadmap, item 5).

## SIMD

Since 2.3.2 the buffer kernels run on Cyrius's packed verbs: 2-lane `f64v_*`
everywhere, and 4-lane `f64v256_*` on x86 CPUs that report AVX2. The choice is made
at runtime from CPUID, so there is nothing to toggle (`simd.md`). Capture hot-path
`.bcyr` numbers (`cyrius bench`) before shipping to catch regressions.

## Real-time audio guidelines

### RT-safe (no allocation, no locks)
- `dhvani_buffer_apply_gain()`, `dhvani_buffer_clamp()`, `dhvani_buffer_peak()`, `dhvani_buffer_rms()`
- All DSP `process()` paths (each reuses pre-allocated per-instance state; the reverb, the de-esser, an EQ
  with a dry mix and the convolution make part of it on their first block, `rt-safety.md`), and since
  2.3.3 their parameter setters (`set_params`, `set_band`, …), which rewrite the existing
  coefficients in place. The exceptions, which allocate: `dhvani_eq_set_params()` for
  another band count (2.11.6), `dhvani_moddelay_set_params()` for a longer delay,
  `set_sample_rate()` on the reverb and the modulated delay, and `dhvani_conv_set_ir()` for a
  longer IR
- `dhvani_meter_peak_store()`, and the allocation-free readers `dhvani_meter_peak_left/right()`,
  `dhvani_meter_bank_left/right()` and the `*_into` forms (2.3.3). `dhvani_meter_peak_load()` /
  `bank_load()` / `read_all()` return a fresh vec, so poll with the readers instead.
- The graph `process()`, and a plan swap, which since 2.3.3 reuses the processor's buffers
  (a plan with more nodes, or more inputs into one, than any before allocates). With latency compensation on
  (2.12.3), a swap also allocates for a longer wait than the node's line and the spare ones hold, when the
  nodes and the connections that wait need more blocks together than were ever made, or when more connections
  wait than there was room for
- `dhvani_gate_set_params()` (2.12.2), which copies the settings into the gate; its gain goes on
  from where it is
- `dhvani_input_graph_node_push()`, and the gain and mixer nodes' `_set_gain()` (2.12.1), on the
  thread that calls `process()`
- The RT ring `dhvani_player_push()` / `dhvani_player_drain()`, `dhvani_recorder_fill()`,
  and `dhvani_recorder_read()` (2.3.3: it decodes into a buffer the recorder owns and
  reuses, valid until the next read)
- The MIDI `_into` queries and transforms (`dhvani_midi_clip_events_in_range_into`,
  `dhvani_midiroute_filter_event_into`, `dhvani_miditx_*_into`, 2.3.3)

### Non-RT types (may allocate or block)
- `Graph::compile()`: the topological sort and the node-table snapshot allocate
- `dhvani_buffer_from_interleaved()` / `silence()` / `clone()` / `mix()` / `resample_*()`
- The allocating forms of the MIDI clip queries and translators (use `_into`)
- `dhvani_acoustics_convolve_multiband()` and `dhvani_conv_render()`: offline, aligned
  (they allocate a padded copy, and the former builds a convolver per call). For
  per-block use, keep one convolver and stream it with `dhvani_conv_process()`, which is
  0 bytes per block and delays by `dhvani_conv_latency_frames()` (one block)
- `dhvani_devices_list()`: enumerates endpoints via yukti (/dev/snd, /proc/asound, sysfs)

Under the free-less bump allocator these never reclaim their memory, so keep
them off the render loop entirely — allocate up front, reuse the RT ring
(`Player`/`Recorder`) on the hot path.

### Thread safety
- DSP effect structs hold per-instance mutable state: give each RT thread its own
- Pass a compiled plan to the render thread through the graph swap handle. The port has
  no locks or atomics (the oracle's `try_lock` / atomic loads became plain fields), so
  swap between cycles on the thread that calls `process()`
- Make all graph nodes and processors on one thread, or under a lock of yours: they take their numbers
  from one counter (2.12.4). `process()` does not touch it, and a node belongs to one processor at a time
- `dhvani_playback_write` and the capture reads share one grow-only scratch per
  direction: one thread per direction

## Buffer sizes

Typical configurations:
- **Low latency** (music production): 64-256 frames at 44100/48000 Hz
- **Standard** (media playback): 512-1024 frames
- **High throughput** (offline processing): 4096+ frames

Larger buffers amortize per-buffer overhead but increase latency.

## Limits, and what a constructor answers

Every constructor answers a handle, or 0 for arguments it cannot use, so test for 0 before the
handle goes to the render thread. Two limits hold everywhere (`error.cyr`, 2.11.7; the offline stretch and pitch
shift keep whatever rate a buffer has):

- **`DH_MAX_CHANNELS`, 1,024.** A buffer, a processor, a routing matrix (inputs and outputs) or a
  graph processor for more is refused.
- **`DH_MAX_SAMPLE_RATE`, 768,000 Hz.** Rates are integers: `44100`, not `44100.0`. The f64 reads
  as a number near 4.7e18, and it is refused like any other rate past the limit.

A processor given a buffer whose header claims more than its samples hold works on the frames that
are there.

## Device I/O (vani / ALSA)

The Rust dhvani did device I/O via PipeWire (an FFI backend). The Cyrius port
supersedes it (see `docs/decisions/004-pipewire-feature-gated.md`): device I/O
is now **FFI-free** via **vani** (dh(vani)'s sibling), which talks to raw
`/dev/snd` ALSA PCM through ioctls — no libpipewire, no libasound, no PipeWire
daemon. No `-dev` package on the build host, no runtime daemon.

Link the vani stack alongside `dist/dhvani.cyr` when you need device I/O; the
`device` module additionally pulls yukti for enumeration. The runtime
requirement is just permission to open `/dev/snd/*` (typically the `audio`
group). Blocking and RT-ring paths:

```cyr
# Open the default playback endpoint, 48 kHz stereo 16-bit (0 if none). This one is in
# src/device.cyr, not in the bundle, and needs yukti; with vani alone, open a known
# endpoint: dhvani_playback_open_fmt(card, device, 48000, 2, 16)
var dev = dhvani_playback_open_default_fmt(48000, 2, 16);

# Blocking write of one AudioBuffer
dhvani_playback_write(dev, buf);

# ...or the lock-free RT ring. push_from returns the frames it took: when the ring is full
# that is fewer than the block's, and the rest has to be pushed again (see rt-safety.md)
var player = dhvani_player_new(65536, 1024, 2);
var done = dhvani_player_push_from(player, buf, 0);
dhvani_player_drain(player, dev);
if (done < dhvani_buffer_frames(buf)) { dhvani_player_push_from(player, buf, done); }
```

Enumerate endpoints without hardcoding card/device numbers via
`dhvani_devices_list()` and the `dhvani_device_*` accessors.

## Memory usage

- Each `AudioBuffer` of 1 second stereo at 48kHz uses 768 KB (48000 * 2 * 8 bytes)
- DSP effects pre-allocate internal state at construction time
- Reverb delay lines: 111 KB at 44100 Hz (4 combs + 2 allpasses, stereo)
- MeterBank: 24 bytes per slot, two f64 levels and a handle (2.11.7; about 32 before)
