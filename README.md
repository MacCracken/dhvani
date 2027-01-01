# dhvani

**Core audio engine for Cyrius.**

Buffers, DSP, resampling, mixing, analysis, synthesis, and device I/O — in a single bundle (but for `src/device.cyr`, the device list, which needs yukti), or without the synthesis stack in a core bundle that needs only abaco. The Cyrius port of a 23,695-line Rust library (frozen at `rust-old/` as the parity oracle).

> **Name**: Dhvani (ध्वनि, Sanskrit) — sound, resonance.

[![CI](https://github.com/MacCracken/dhvani/actions/workflows/ci.yml/badge.svg)](https://github.com/MacCracken/dhvani/actions/workflows/ci.yml)
[![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-blue.svg)](LICENSE)

---

## What it does

dhvani is the **audio processing core** — it owns the audio math so nobody else has to. Applications build their audio features on top of dhvani.

| Capability | Details |
|------------|---------|
| **Audio buffers** | `AudioBuffer` — f64 interleaved, channel-aware, sample-rate-aware, buffer pool |
| **Mixing** | Sum N sources with channel/rate validation, into a new buffer or, for a live mixer, into the caller's with a gain per source that can ramp across the block, at no allocation |
| **Resampling** | Linear + sinc (Blackman-Harris window, Draft/Good/Best quality); multi-stage up to 768 kHz with a stated 60 / 100 / 130 dB spec, offline or streamed (`DhResampler`, alloc-free, the offline output bit for bit), in a linear-phase or a low-latency (IIR halfband) plan; streaming 2× / 4× oversampling for nonlinear stages, linear or minimum phase |
| **Format conversion** | i16, i24, i32, f32, f64, u8, i8, G.711 A-law / µ-law with roundtrip fidelity, µ-law ↔ A-law transcoding (Tables 3 / 4) and Appendix I packet-loss concealment; dithering (TPDF + noise-shaped); DSD over PCM (DoP 1.1: pack, unpack, detect, idle) for DSD DACs |
| **DSP effects** | Biquad EQ, SVF filter, parametric/graphic EQ, compressor, multiband compressor, limiter, reverb, convolution reverb, delay, de-esser, panner, noise gate (attack, hold, release, hysteresis), streaming noise suppression, time stretch and pitch shift (offline and real-time; opt-in stereo phase lock, transient handling and formant preservation), automation curves, routing matrix |
| **Analysis** | FFT spectrum, STFT, EBU R128 loudness, dynamics (true peak), chromagram, onset/beat/key detection |
| **Synthesis** | Subtractive, FM, additive, wavetable, granular, physical modeling, drum, vocoder, sampler (via [naad](https://github.com/MacCracken/naad)/[nidhi](https://github.com/MacCracken/nidhi)) |
| **Voice synthesis** | Glottal source, formant filtering, phoneme sequencing, prosody (via [svara](https://github.com/MacCracken/svara)) |
| **Spatial audio** | Ambisonics in AmbiX (ACN / SN3D) at orders 0–7: encoding of moving sources, sound-field rotation (head tracking), sampling decoders (basic / max-rE / in-phase), SN3D ↔ N3D and FuMa conversion |
| **Acoustics** | Room IR generation, convolution/FDN reverb, ambisonics decode, room presets (via [goonj](https://github.com/MacCracken/goonj)) |
| **MIDI** | MIDI 1.0/2.0, voice management, clip operations, routing, translation |
| **Transport clock** | Sample-accurate position, tempo/beats, PTS timestamps for A/V sync |
| **Audio graph** | RT-safe graph with topological execution, latency compensation for each connection (reported, and applied when asked), double-buffered plan swap; nodes report latency live and a plan says when it is stale; node forms of the compressor, limiter, saturator, convolution, denoiser, oversampler, pitch shift and multiband compressor, and of a mixing desk: input queue, gain, pan, EQs, gate, de-esser, delay, reverb, mixer and meters, whose gains and pans glide over a block |
| **Metering** | Peak/RMS/LUFS metering, peak hold with decay |
| **Device I/O** | ALSA PCM via [vani](https://github.com/MacCracken/vani) (raw `/dev/snd` ioctls, no FFI) — blocking play/record, lock-free RT ring player/recorder, DoP to a DSD DAC; device enumeration via [yukti](https://github.com/MacCracken/yukti), in `src/device.cyr` beside the bundle |

---

## Quick start

Build against the consumer bundle:

```sh
cyrius deps                              # resolve/vendor deps into lib/
cyrius build src/main.cyr build/dhvani   # compile the smoke binary (the tests compile the modules)
cyrius test                              # run every suite under tests/
```

```cyr
include "dist/dhvani.cyr"

# Create buffers (f64 interleaved) from sample vecs
var vocals = dhvani_buffer_from_interleaved(samples_a, 2, 44100);
var drums  = dhvani_buffer_from_interleaved(samples_b, 2, 44100);

# Mix — dhvani_buffer_mix takes a vec of buffer handles
var sources = vec_new();
vec_push(sources, vocals);
vec_push(sources, drums);
var mixed = dhvani_buffer_mix(sources);
# (in a render loop, dhvani_buffer_mix_into(out, sources, gains) allocates nothing)

# Compress: (threshold_db, ratio, attack_ms, release_ms, makeup_db, knee_db, mix).
var params = dhvani_compparams_new(-18.0, 4.0, 10.0, 100.0, 3.0, 6.0, 1.0);
var comp = dhvani_comp_new(params, 44100);
dhvani_comp_process(comp, mixed);

# Analyze: a spectrum (of the mean of the channels), and the EBU R128 loudness
var spectrum = dhvani_fft_spectrum(mixed, 4096);
var lufs = dhvani_r128_integrated_lufs(dhvani_loudness_measure_r128(mixed));

# Bring it to -16 LUFS; returns the gain it applied, in dB
var gain_db = dhvani_ops_normalize_to_lufs(mixed, -16.0);

# Resample for output
var output = dhvani_buffer_resample_linear(mixed, 48000);
```

---

## Layers

There are no Cargo-style feature flags. Every ported module but `device.cyr` ships in the
single `dist/dhvani.cyr` bundle; the synthesis/voice/acoustics layers are wrappers that
**externalize** their sibling bundles (naad, svara, …). A consumer links only the
sibling bundles it uses. The compiler warns of each function whose sibling is missing.

`dist/dhvani-core.cyr` has the first five layers below, the default features of the Rust crate, and needs
[abaco](https://github.com/MacCracken/abaco) alone. It compiles without a warning, and gives the same bits: its modules are those of the full
bundle ([ADR 027](docs/decisions/027-core-bundle.md)). Include one of the two, never both. The layers:

| Layer | Sibling bundle | Provides |
|-------|----------------|----------|
| Core | — | Buffers, mixing, resampling, clock, format conversion. These, the limiter and the graph can take their memory from an `Allocator` of yours ([ADR 028](docs/decisions/028-an-allocator-in-the-constructors.md)) |
| DSP | — | EQ, compressor, multiband compressor, limiter, reverb, convolution, delay, de-esser, time stretch, pitch shift, panner, oscillator, LFO, envelope, SVF, automation, routing |
| Analysis | — | FFT, STFT, R128 loudness, dynamics, chromagram, onset/beat/key detection |
| MIDI | — | MIDI 1.0/2.0 events, voice management, routing, translation, Standard MIDI File read/write (strict or salvaging broken files; per-track tempo maps), MIDI clock / SPP / MTC sync as bytes or UMP (forward and reverse play, cueing, user bits), SysEx (1.0 + UMP SysEx7 / SysEx8 / Mixed Data Set; universal message catalogue, device inquiry), MPE (zones, per-note expression, channel allocation, Modes 3 / 4, the MIDI-CI MPE Profile), MIDI-CI (discovery, profile configuration) |
| Graph | — | RT-safe audio graph, metering |
| Device I/O | [vani](https://github.com/MacCracken/vani) | ALSA PCM play/record, RT ring player/recorder |
| Device enumeration | [yukti](https://github.com/MacCracken/yukti) | The PCM endpoints, and opening the default one (`src/device.cyr`, not in the bundle) |
| Synthesis | [naad](https://github.com/MacCracken/naad) | Subtractive, FM, additive, wavetable, granular, drum, vocoder |
| Voice | [svara](https://github.com/MacCracken/svara) | Glottal source, formant, phoneme, prosody |
| Creature | [prani](https://github.com/MacCracken/prani) | Creature/animal vocals |
| Environment | [garjan](https://github.com/MacCracken/garjan) | Environmental sounds |
| Mechanical | [ghurni](https://github.com/MacCracken/ghurni) | Mechanical sounds |
| Sampler | [nidhi](https://github.com/MacCracken/nidhi) | Sample playback |
| Acoustics | [goonj](https://github.com/MacCracken/goonj) | Room IR, convolution/FDN reverb, ambisonics, presets |

> **Not ported yet:** personality/mood voice mapping (via bhava, itself in Cyrius since
> its 3.0.0). `g2p` (via shabda) is ported since 2.2.0. The buffer kernels are
> SIMD-accelerated again since 2.3.2, on Cyrius's packed verbs (SSE2 / AVX2 / NEON). See
> [`docs/guides/simd.md`](docs/guides/simd.md).

---

## Architecture

```
src/                (flat bundle — one namespace, dhvani_* prefix)
├── buffer.cyr       AudioBuffer, format conversion, mixing, resampling, dithering
├── clock.cyr        Sample-accurate transport, tempo, beats, PTS
├── dsp.cyr …        Biquad, SVF, EQ, compressor, multiband, limiter, reverb, convolution, delay, automation, routing
├── analysis.cyr …   FFT, STFT, R128 loudness, dynamics, chromagram, onset/beat/key detection
├── midi.cyr …       MIDI 1.0/2.0, voice management, routing, translation
├── graph.cyr        RT-safe audio graph, topological execution, latency compensation
├── graph_nodes.cyr  Graph-node forms of the processors, and a mixer's input, gain and mixer nodes
├── meter.cyr        Peak/RMS/LUFS metering, shared peak levels
├── playback.cyr     AudioBuffer ↔ vani PCM (S16/S24/S32) play/record + RT ring player/recorder
├── device.cyr       ALSA device enumeration (via yukti) + default-open (via vani); not in the bundle
├── synthesis.cyr    Synth engines via naad (subtractive, FM, additive, wavetable, granular, drum, vocoder)
├── voice_synth.cyr  Voice synthesis via svara (glottal, formant, phoneme, prosody)
├── acoustics.cyr    Room acoustics via goonj (IR generation, convolution, FDN, ambisonics, presets)
├── creature.cyr     Animal vocals via prani
├── environment.cyr  Nature sounds via garjan
├── mechanical.cyr   Mechanical sounds via ghurni
└── sampler.cyr      Sample playback via nidhi
```

Full details: [docs/architecture/overview.md](docs/architecture/overview.md)

---

## Consumers

| Project | Usage |
|---------|-------|
| **[shruti](https://github.com/MacCracken/shruti)** | DAW — all audio math (mix, DSP, analysis, transport, synthesis) |
| **[jalwa](https://github.com/MacCracken/jalwa)** | Media player — playback EQ, spectrum visualizer, resampling, normalization |
| **[aethersafta](https://github.com/MacCracken/aethersafta)** | Compositor — ALSA capture (via vani), audio mixing for streams |
| **[kiran](https://github.com/MacCracken/kiran)** | Game engine — game audio, spatial sound, creature/environment synthesis |

---

## Dependency stack

Every dependency is a `[deps]` entry in `cyrius.cyml`, pinned by tag. `cyrius deps`
puts them into `lib/` (committed) and locks their hashes in `cyrius.lock`. Consumers
supply the sibling bundles for the layers they use, alongside `dist/dhvani.cyr`; the
stdlib modules that bundle needs are named in `dist/dhvani.deps`. `cyrius deps` in a consumer
brings every one of these siblings, for the core bundle too (ADR 027).

```
dhvani (audio engine)
├── abaco  (DSP math: amplitude/dB, poly_blep, panning, filters)
├── vani   (ALSA PCM device I/O) + yukti          → device I/O
├── naad   (synthesis engines)                    → synthesis
├── svara  (voice synthesis)                       → voice
├── goonj  (room acoustics)                        → acoustics
├── prani  (creature vocals)                        → creature
├── garjan (environmental sounds)                   → environment
├── ghurni (mechanical sounds)                      → mechanical
├── nidhi  (sample playback)                        → sampler
├── shabda · shabdakosh · varna  (text to phonemes)  → g2p
└── sakshi · hisab · shravan · sankoch · patra  (shared support: logging, math, audio codecs, compression, file reads)
```

---

## Building from source

```bash
git clone https://github.com/MacCracken/dhvani.git
cd dhvani

cyrius deps                              # resolve/vendor deps into lib/
cyrius build src/main.cyr build/dhvani   # compile the smoke binary
cyrius test                              # run every suite under tests/ (CI)
cyrius distlib --all                     # (re)build the consumer bundles in dist/
bash scripts/bundle-gate.sh              # they are current, and the core compiles clean on three targets
```

Device I/O is via [vani](https://github.com/MacCracken/vani) — raw `/dev/snd`
ALSA PCM through ioctls, no libpipewire/libasound, no FFI. Hardware tests live
in `tests/hw/`. `cyrius test` runs them too; without a sound card they skip the
parts that need one, by name.

---

## License

GPL-3.0-only. See [LICENSE](LICENSE) for details.

A program built with dhvani holds shabdakosh's English word list, even one that never uses the
text-to-speech. The list comes from the
[CMU Pronouncing Dictionary](https://github.com/cmusphinx/cmudict), Copyright (C) 1993-2015
Carnegie Mellon University. Its licence asks a program's documentation to carry the notice: it is in
[LICENSE-CMUDICT](LICENSE-CMUDICT), and has to stay with every copy of the program.

It also holds the audio codecs of shravan, which are ported in part from libopus, libFLAC, FFmpeg and others.
Their notices are in [LICENSE-THIRD-PARTY](LICENSE-THIRD-PARTY). It has to stay with every copy of the program
too, and so does the text of the GPL, which that file calls `COPYING` and which is [LICENSE](LICENSE) here.
