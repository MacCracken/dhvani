# G-parity: rust-old accounting and consumer mapping (dhvani 2.11.4)

Tables: `G-functions.tsv` (677 rows), `G-tests.tsv` (663), `G-consumers.tsv` (773).
Scripts: `probes/parity/`. Probes: `probes/par1.cyr`, `par2.cyr`, `par3.cyr`.

## Totals

| rust-old item | ported | dropped, reason recorded | blocked (bhava) | MISSING | all |
|---|---:|---:|---:|---:|---:|
| functions, methods, trait methods | 535 | 75 | 7 | **1** | 618 |
| enums, pub-field structs, consts, traits, types | 55 | 4 | 0 | 0 | 59 |
| **public items** | **590** | **79** | **7** | **1** | **677** |
| `#[test]` (632) and serde macro tests (31) | **563** | **62** | **38** | **0** | **663** |

- `rust-old/tests` does not exist: the integration, property and serde tests are in `src/tests/`.
  `rust-old/src` is byte-identical to the published crate 1.1.0.
- The dropped items: 17 in capture/pw, 16 in ffi, 28 in simd/x86 and aarch64, 8 in `AudioBufferRef`,
  4 in environment (traits), 6 others. The dropped tests: 34 serde, 13 ffi, 9 pw, 3 Send / Sync,
  and `error_from_boxed`, `key_result_display`, `parallel_process_matches_sequential`.
- `simd::*` is crate-private in Rust; its 14 functions are counted once, not once per `cfg` arm.
- **How it was matched.** A script paired each item with a symbol in `src/`. I then read the
  Rust modules beside the Cyrius ones, except ffi, pw, the intrinsics and bhava (accounted by file) and
  midi/v2 (by signature). No ported function computes something else on valid input, beyond what
  ADR 005 records.
- **Tests:** 304 of the 563 ported pairs were read side by side. The other 259 were compared by
  script only: assertion counts, constants, and each comparison's operator and bound.

## MISSING

### In rust-old: one
- **`Spectrum::peak_bin()`** (analysis/mod.rs:127), the index and magnitude of the loudest bin.
  No Cyrius function gives the index, and no reason is recorded. No consumer calls it. It can be derived:
  `DhSpectrum_peak_frequency / freq_resolution`, rounded, then `dhvani_spectrum_magnitude(self, k)`.

### For the consumers: seven

| # | Consumer | What it calls | What is there | What it would need |
|---|---|---|---|---|
| 1 | aethersafta `capture.rs:69-70` | `PwCapture::new(cfg)`, `start()`: capture on its own thread | `dhvani_capture_open_fmt` + `dhvani_recorder_new_fmt` / `_fill` / `_read` | a thread of its own: `_fill` blocks on the device. `_read` never blocks, so it is the `try_recv` |
| 2 | aethersafta `capture.rs:126` | `try_recv_event()` (added, removed, overflow) | `DH_CEVENT_*` codes and constructors; **nothing emits one** | an event source: poll the device list, and turn vani's Err into Overflow |
| 3 | aethersafta `capture.rs:144` | `is_running()` | nothing | its own flag |
| 4 | aethersafta `main.rs:176` | `AudioDevice.id`, `.channels`, `.sample_rate` | card, index, direction and name only | a device id from (card, index), and the rates and channels a device takes |
| 5 | aethersafta `graph.rs:66` | `*output = buf`: a node replaces its output, of any length | a fixed `channels x buffer_frames` buffer | copy frames in, and re-block sources whose blocks are not `buffer_frames` long |
| 6 | shruti `effects/delay.rs:70-71` | live delay feedback and mix, by rebuilding the line every block | only the derived `DhDelayLine_set_feedback` / `_set_mix`, which do not clamp | `dhvani_delay_set_feedback(self, x)` and `_set_mix(self, x)` |
| 7 | shruti `analysis/dynamics.rs:21` | a `DynamicsAnalysis { .. }` literal as fallback | no constructor | `dhvani_analyze_dynamics` of an empty buffer: the same values, but `dynamic_range_db` is NaN, not 0.0 |

1–3 follow from a recorded decision (ADR 004, vani in place of PipeWire). aethersafta's default
feature set includes `pipewire`, so they are in its normal build.
6 is the one worth adding to dhvani. The oracle lacks the setter too, which is why shruti rebuilds.

kiran's seven calls (`Graph::new` and the type, `AudioClock` new / start / advance / position_secs)
are all present.

## Findings (all P-3)

### G-1 — a ported stress test does not run its high-pass
- **Where:** `tests/integration_advanced.tcyr:121`, `dhvani_biquad_new(DH_BQ_HIGHPASS, 0, 80.0, 0.707, f64_from(lsr), 2)`.
  The rate argument is an integer. Rust passes `sr` (tests/mod.rs:445).
- **Expected / actual** (`par1`), a 20 Hz tone through that filter:
  ```
  HP 80 Hz, rate 44100 (int):   gain at 20 Hz 0.062971021
  HP 80 Hz, rate 44100.0 (f64): gain at 20 Hz 1.000000000
  ```
- **Sibling:** `tests/bundle.tcyr:22` has the same slip, and only checks that the handle is non-zero.
  A scan of every `dhvani_*` call in `tests/`, `src/` and jalwa for a float in an integer argument (or
  the reverse) found no third. `meter.tcyr:372` does it on purpose.
- **Repair:** pass `lsr` and `44100`. Assert something the filter changes.

### G-2 — twelve constructors accept a rate no buffer can have
- **Where:** `dhvani_biquad_new`, `_svf_new`, `_eq_new`, `_geq_new`, `_deesser_new`, `_osc_new`, `_lfo_new`,
  `_env_new`, `_clock_new`, `_delay_new`, `_reverb_new`, `_buffer_silence`. `_comp_new`, `_lim_new`,
  `_meter_level_new` and `_buffer_from_interleaved` refuse a rate outside 1 .. 768,000.
- **Input:** the rate 44100.0, an f64's bits. Rust's `u32` cannot hold it. ADR 005 records the refusal for the
  compressor, limiter and level meter. For the others it covers only negative and too-low rates.
- **Actual** (`par1`, `par3`): every one returns a handle. `dhvani_moddelay_new` was not run; it builds on
  `_delay_new` and has no check of its own. Then:
  - the biquad passes everything (above);
  - `440 Hz sine, 1 s, at rate 44100.0: peak 0.000000000`;
  - the 10 ms delay: `sample 0 out 1.000000000`, `sample 441 out 0.000000000`, so no delay;
  - `envelope (10 ms attack) ... level after 1 s 0.000000000`.
- **Why it matters:** it hid G-1, and shruti keeps every sample rate as a float, so its port meets it first.
- **Repair:** the compressor's check (`< 1` or `> DH_MAX_SAMPLE_RATE` gives 0) in each constructor and
  `set_sample_rate`. A consumer above 768 kHz would then be refused, so it is a contract change.

### G-3 — other ported tests weaker than Rust's
| Test | Weaker by | Reason given |
|---|---|---|
| `proptest.tcyr` db_roundtrip_accurate | `amp * 0.01` for `amp * 0.001` | "~0.5-1% error" in abaco: **no longer true**. The worst over 13,163 amplitudes is 1.4e-15 (`par1`) |
| `simd.tcyr` clamp_basic | 5 of 9 inputs, 4 checked, to 1e-4 where Rust is exact | none |
| `simd.tcyr` peak_abs | 5 of 9 inputs (the 9th reaches the SIMD tail), 1e-4 for 1.2e-7 | none |
| `simd.tcyr` u8_f32_roundtrip | the way back is not run | none; convert.tcyr and u8_parity run it |
| `proptest.tcyr` hard_limiter_bounds_output | slack 1e-4 for 1.2e-7 | none |

- Two more differ without weakening the suite: `sidechain_buffer_reused` compares a length where Rust compares the
  capacity (another test there asserts 0 bytes), and `modulated_delay_produces_output` drops an assert that
  cannot fail in Rust.
- **28 more** use 1e-4 or 1e-6 where Rust has `f32::EPSILON` or equality. The recorded rule allows it
  ("where bit-exactness isn't meaningful"), but most of these values are exact in f64. They are in the TSV.
- **`key_result_display` was dropped for a wrong reason** (`tests/key.tcyr:5`, "a Display/string-content test").
  It reads `result.key`, which is ported, and no test calls `dhvani_key_result_key`. It is correct for all
  24 keys (`par3`: `24 profiles, wrong root or name: 0`). One assertion would restore it.
- **Repair:** tighten these five, restore the key test.

### G-4 — statements in the docs that are wrong
- `roadmap.md:57-60`: shruti does not use `capture`, and does use `analysis` and `clock`; aethersafta also
  uses `buffer`, `meter` and `capture`.
- `roadmap.md:138-139`: "kiran has no code to check yet". `kiran/src/audio.rs` holds a dhvani `Graph` and
  `AudioClock`. `state.md:701` says it may have no checkout here.
- `roadmap.md:132` and `state.md:683, 924`: jalwa pins 2.7.2. It pins 2.11.4 now.
- `src/buffer.cyr:8` cites roadmap.md and CHANGELOG [2.0.0] for `AudioBufferRef`; neither mentions it.
  port-audit.md:366 does. Its reason ("the same handle") covers `from_buffer`, not `from_slice`, a view
  over part of a vec, which has no counterpart.
- `docs/guides/rt-safety.md:32`: the smoother's method is `dhvani_gs_smooth`, not `next()`.
- `port-audit.md:345`: serde_tests has 31 tests, not 32.
- `docs/guides/getting-started.md`: "a flat `dhvani_*` surface". Four Spectrum reads exist only as
  `DhSpectrum_magnitude_db`, `_sample_rate`, `_fft_size` and `_peak_magnitude_db`; shruti reads all four.

## Seams: what a consumer's port would not find as it expects

1. **Rebuilding a processor inside `process()` leaks.** shruti does this in the compressor, limiter, de-esser and
   delay. Per 512-frame block (`par2`): 152, 96, 8,792 and **3,840,256 bytes**, about 360 MB a second for the
   delay. Through the setters all of them, with the reverb and EQ, allocate 0 bytes over 100 blocks.
   Rebuilding also resets the state, so by reading, shruti's Rust delay cannot echo from one block to the next
   today (`effects/delay.rs:47-48`), and its compressor's envelope restarts every block.
2. **`DhDelayLine_set_feedback(1.5)` is stored as given** and runs away (`par2`: peak 2.1e37 in block 20).
   The constructor stores 0.99.
3. **Sample rates are integers.** shruti holds floats, and `LevelMeter::new` took one in Rust. See G-2.
4. **Graph nodes:** a trait object is an fn pointer and state; `process(state, inputs, output)`.
   - Storing a source's samples vec into `output` works for one cycle; the next clears it.
     `source buffer s1 peak before the idle cycle 0.400000000`, after it `0.000000000` (`par2`).
   - `inputs` are live buffers, not clones: read only (documented in graph.cyr).
   - Copying through `dhvani_simd_add_buffers` runs aethersafta's gain and mixer nodes at 0 bytes a cycle.
5. **No copy-into or mix-into for buffers.** `dhvani_buffer_mix` and `_clone` cost 16.4 KB per call at 1,024
   stereo frames, for good, and aethersafta calls both every block. `port-audit.md`'s table promises a
   caller-owned form of `mix`; only the kernel exists.
6. **`compile()` per gain or pan change** (aethersafta `update_source`) allocates the graph and plan again.
   Change the node's state instead.
7. **Device enumeration is not in the bundle.** `dhvani_devices_list` and the default-device open are in
   `src/device.cyr`, linked with yukti and vani. It returns yukti descriptors, not `DhAudioDevice`.
8. **`DhCaptureConfig`, `DhOutputConfig`, `DhAudioDevice` and `DhCaptureEvent` are used by nothing.** The open
   calls take (card, device, rate, channels, depth). aethersafta's `device_id: Option<u32>` has no meaning there.
9. **No builders and no field writes.** `with_*` chains and `p.freq_hz = x` become derived setters
   (`DhCompressorParams_set_ratio(p, x)`), or the all-field constructor.
   `GraphicEqSettings.enabled` has only `DhGraphicEqSettings_set_enabled`.
10. **`from_interleaved` keeps the caller's vec.** The Rust consumers copy in and out; a port can process in
    place, and must not expect a private copy.
11. **Meters are for one thread.** aethersafta holds `Arc<PeakMeter>` in its nodes and its pipeline; here the handle
    is a plain struct (documented). shruti only re-exports `MeterBank` and `SharedMeterBank`.
12. **Read these through scalars:** `PeakMeter::load()` and `read_all()` allocate; use `_peak_left` / `_right` or `_into`.
13. **Renamed:** `compute_stft` -> `dhvani_stft`, `spectrum_fft` -> `dhvani_fft_spectrum`, `chromagram` ->
    `dhvani_chroma_chromagram`, `i16_to_f32` -> `dhvani_simd_i16_to_f32(src, dst)`. `amplitude_to_db`,
    `db_to_amplitude` and `sanitize_sample` are abaco's own.
14. **shruti is on 0.21.3**, before the 1.x API: public fields, and constructors that return values. Its port
    crosses both changes at once.
15. **serde and `Clone`.** No consumer serialises a dhvani type. They clone `AudioBuffer` (aethersafta, item 5),
    `ModulatedDelayParams` and `GraphicEqSettings` (shruti). shruti's wrappers derive `Clone` over dhvani
    processors, which have no clone here; I found no call that uses it.

## jalwa

- `cyrius.cyml` tag 2.11.4; `cyrius.lock` commit `9cbd5c1`, tag 2.11.4, sha256 `d1cf6f0d…557`.
  `lib/dhvani.cyr` has that hash and is byte-identical to dhvani's `dist/dhvani.cyr`.
- It uses 23 functions and one derived setter, `DhGraphicEqSettings_set_enabled`. **All exist with the arity called,**
  and no call passes a float for an integer or the reverse. The 17 its `src/` calls are the 17 state.md lists.
- The comment above its `[deps.dhvani]` still says dhvani is held at 2.7.2.
- Nothing was built or run: this is a source check. Other work was changing jalwa's tree during the audit; the
  facts above were rechecked at the end.

## Checked and sound

- All 21 enums have a code per variant; all 28 pub-field structs have an accessor and setter per field.
- The 9 graphic EQ preset tables, the six room presets, and every default parameter set equal Rust's.
- Each of the 241 names Rust re-exports from the siblings was looked up in the vendored bundles by script: 191 match by
  name. The other 50 are mostly enum and error types, integer codes there. I did not check those 50 one by one.

## Suspicions not proven

- `dhvani_reverb_new` at an absurd rate gives combs with an empty ring. Silence plus an impulse ran without a
  fault (`par3`), but I did not follow the store into an empty vec.
- 259 test pairs were compared only by script. It would miss a changed input signal that uses the same numbers.
