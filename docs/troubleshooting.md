# Troubleshooting

## Build errors

### The pinned toolchain is not installed
```
error: cyrius.cyml pins version X.Y.Z but cyrius binary is not installed at …
  run: cyrius install X.Y.Z
```
The toolchain is pinned in `cyrius.cyml [package].cyrius` — that manifest is the source of
truth, not a CI YAML or an env override. `cyrius` runs the pinned version when it is
installed. Install it (`cyrius install X.Y.Z`) rather than editing the pin.

### Benign warnings (safe to ignore)
The following warnings are expected and do **not** indicate a broken build:
- **Duplicate fn `detect_format`** — sankoch and shravan both define it, and the last
  one included wins. dhvani calls neither
  ([`dependency-watch.md`](development/dependency-watch.md)). A second duplicate is a
  finding, not noise.
- **Unreachable fns, and "large static data"** — the siblings' functions and tables that
  dhvani never uses. `CYRIUS_DCE=1` drops them from the binary.

A consumer can see one more kind:
- **`undefined function 'svara_…'`, `'crvoice_…'`, `'shabda_…'`, `'n_engine_next_sample'`** and so on — `dist/dhvani.cyr`
  has a wrapper for a sibling that the program lacks. The build goes through as long as nothing reaches it. A program that
  doesn't want these features takes `dist/dhvani-core.cyr` (2.12.5), which has none of the wrappers.

### Concurrent `cyrius` calls corrupt `cyrius.lock`
Every `cyrius build/test/deps` re-resolves deps and races on `cyrius.lock`.
Serialize toolchain calls behind a file lock:
```bash
flock <scratch>/dhvani-build.lock cyrius test tests/buffer.tcyr
```

## Runtime issues

### Device I/O: `dhvani_devices_list()` returns empty
Device I/O runs over **vani** (raw `/dev/snd` ALSA PCM via ioctls — no PipeWire,
no libasound, no FFI). Enumeration is via yukti (`src/device.cyr`).
- Verify the sound subsystem exposes PCM nodes: `ls /dev/snd/`
- Check your user is in the `audio` group: `groups`
- List cards directly: `cat /proc/asound/cards`

### Capture produces silence
- Check the target card/device index matches an active capture device
- Verify the PCM format matches (dhvani bridges S16/S24/S32 little-endian PCM)
- Confirm the default-capture open picked a real device
  (`dhvani_capture_open_default`)

### DSP output contains NaN or Infinity
- Check input samples for NaN/Inf before processing
- Check every handle: a constructor given a bad parameter or sample rate returns 0
- As a safety net, end with the envelope limiter (`dhvani_lim_process()`), which writes 0 for
  any sample that is not finite. `dhvani_dsp_hard_limiter()` clamps an Inf, but passes a NaN
  through

### FFT returns all zeros
- Input may be silence — check the buffer peak is nonzero
- Window size must be a power of 2 for `dhvani_fft_spectrum()` (it rounds down
  automatically)
- For very short buffers, use `dhvani_analysis_spectrum_dft()` which handles any
  size

## Performance issues

### Audio glitches/dropouts
- Increase the ring/buffer size on the RT player/recorder
- Avoid allocation in the audio path — the free-less bump allocator leaks any
  per-block allocation
- Use the RT ring **player**/**recorder** (`dhvani_player_*` / `dhvani_recorder_*`)
  for real-time-safe I/O
- Check CPU usage with `htop` during processing

### Benchmarks slower than expected
- Run the hot-path benches: `cyrius bench tests/hotpath.bcyr`
- Close other CPU-intensive applications
- Check thermal throttling: `sensors`
- The buffer kernels run on packed f64 lanes (SSE2 / AVX2 / NEON); the effects with
  feedback are scalar f64 — see [`performance.md`](performance.md)
- Compare with the newest section of [`BENCHMARKS.md`](../BENCHMARKS.md). The Rust-vs-Cyrius
  gap in [`benchmarks-rust-v-cyrius.md`](benchmarks-rust-v-cyrius.md) is that of 2.3.2, and
  later releases are faster
