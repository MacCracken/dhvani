# Threat Model

## Attack surface

Dhvani is a Cyrius audio-processing engine. Its attack surface is limited to:

1. **Audio data** — untrusted f64 sample buffers from external sources
2. **MIDI data** — untrusted event sequences (note numbers, velocities, CC values),
   Standard MIDI Files, SysEx and MIDI-CI payloads
3. **ALSA device I/O** — PCM exchange with the kernel sound layer (`/dev/snd`) via vani

There is **no FFI boundary**: dhvani is Cyrius-native with no C-ABI exports and no
C callers. Device I/O uses vani's raw ioctl ALSA backend, not libpipewire/libasound.

## Trust assumptions

| Boundary | Trust level | Rationale |
|----------|-------------|-----------|
| Audio samples (f64) | Untrusted | May contain NaN, Inf, out-of-range values |
| MIDI events | Untrusted | May have invalid note numbers, velocities |
| Kernel sound layer (`/dev/snd`) | Trusted | System device, same user, accessed via vani ioctls |
| Vendored/`[deps]` bundles | Audited | AGNOS bundles maintained in-house; `lib/` committed, `cyrius.lock` holds a hash of every file in it |

## Mitigations

### Audio data
| Threat | Mitigation |
|--------|-----------|
| NaN/Inf in samples | DSP effects check finiteness (`dhvani_is_finite`), sanitize to 0.0 |
| **NaN corrupting a running peak** | Below cyrius 6.7.21 `f64_max` is asymmetric on NaN (`f64_max(x, NaN)` → NaN, `f64_max(NaN, x)` → x), so a naive fold under-reported the peak and `dhvani_dsp_normalize` over-amplified. Every running-max fold over samples goes through `dh_max_ignore_nan` or makes its test inline (`f64_gt` is 0 for a NaN), matching Rust's NaN-ignoring `f32::max` (2.2.3) |
| Extreme amplitudes | `dhvani_dsp_hard_limiter(buf, ceiling)` bounds output |
| Buffer length mismatch | `dhvani_buffer_mix` validates channels/rate before processing |
| Zero channels/rate | `dhvani_buffer_from_interleaved` returns 0 (sentinel), not a handle |
| A header that claims more than it holds | Every constructor refuses more than 1,024 channels or a rate past 768,000 (2.11.7), and so does all that makes a buffer from others' headers (2.12.4), but for `clone()` and the offline stretch and pitch shift, which keep it. The processors, the mixing calls, the graph, the measurements and the PCM conversions run on min(frames, samples / channels). `dhvani_buffer_apply_gain`, `_clamp` and the `dhvani_dsp_*` calls go over every sample there is, and none past them |

### Numerics / memory model
| Threat | Mitigation |
|--------|-----------|
| Buffer overrun | Explicit length checks; block loops handle non-aligned tails |
| Hot-path allocation | Free-less bump allocator ⇒ process loops are alloc-free; RT player/recorder reuse struct-owned scratch (0 bytes/block) |
| No SIMD tail overruns | Every packed verb is called through `dh_simd_row_*`, which pass whole lanes only and finish the odd element in scalar code (below cyrius 6.7.19 a verb given an odd `n` wrote one past `dst`). `tests/simd.tcyr` sweeps sizes 0–20 / 63–67 / 255–257 / 511–513 / 1025 with canary slots past `len`, on both lane widths. The 256-bit path is CPUID-gated (SIGILL otherwise) |

### Device I/O (ALSA via vani)
| Threat | Mitigation |
|--------|-----------|
| Device unavailable | `dhvani_devices_list` (over yukti) returns an empty list, no panic |
| Malformed PCM data | Byte ↔ f64 conversion (S16/S24/S32) with bounds checks |
| **Device buffer sized with the wrong width** | ⚠ The *packed* width (`dh_pcm_bytes`, 3 for S24 — rust-old parity) is NOT the ALSA *storage* width (`dh_pcm_store_bytes`, 4 for `S24_LE`). Every vani-facing allocation MUST use the storage width, or the kernel reads/writes past it. Fixed + regression-tested in 2.2.3; `tests/playback.tcyr` asserts the storage width agrees with `vani_bytes_per_sample`. |
| Device depth ≠ emitted depth | `dhvani_playback_write` reads the negotiated depth off the handle rather than assuming S16 (2.2.3) |
| RT ring under/overrun | Lock-free/alloc-free ring; `dhvani_player_*` / `dhvani_recorder_*` over vani's ring drain, sentinel returns (no unwinding) |

### Sentinel discipline (the port's sharpest edge)

Rust used typed `&mut` references and `Result` at these seams, which made an
error value **unrepresentable**. The Cyrius port flattens both to `i64` handles
that share their value space with negative error codes, so every guard Rust got
from the type system has to be written out by hand.

A handle is dereferenced with raw `load64`/`store64` — **no bounds check stands
behind it** — so an unchecked negative or null handle is a genuine wild access,
unlike a bad `vec` index (which `_vec_die()`s cleanly). Both sentinel shapes must
be tested: `svara_is_err` only checks `code < 0`, so `0` needs its own test.

## Error model

Cyrius has **no panic or unwinding**, and dhvani's own API returns sentinels rather than
`Result`/`Option`: negative error codes, NaN, or `0`/null handles, which callers must
check. What can still end the process is the stdlib's own guard on a vec: an index out of its
range, or a push that finds no memory. The known ways to reach either from bad input are
closed (2.11.5 to 2.11.7), and the fuzz harness (`tests/dhvani.fcyr`) looks for more.

**With no memory left,** a call on the render path answers 0 or an error, or leaves the block as it is, and goes on when
there is memory again. So does a call or a constructor whose comment says what it answers for a refused allocation
(2.12.4, `tests/refused_memory.tcyr`). `dhvani_graph_compile()` answers 0 or ends the process, and so may the constructors that say nothing.

## Unsafe / sensitive surface inventory

| Location | Purpose | Safety note |
|----------|---------|-------------|
| `src/simd.cyr` | Packed kernels over raw element storage | Whole lanes only, through the row helpers; the 256-bit path opens only where CPUID and XCR0 allow it; each kernel has its `_scalar` oracle |
| `src/playback.cyr` | vani PCM bridge (play/record + RT ring) | Scratch owned by the player / recorder, or one grow-only block per direction for the blocking calls; sentinel returns |
| `src/device.cyr` | Device enumeration / default-open over yukti | Empty-list on discovery failure |
| `lib/vani.cyr` (vendored) | Raw `/dev/snd` ALSA ioctls | Kernel PCM boundary; committed + auditable |
