# Dhvani Architecture

> Core audio engine — buffers, DSP, resampling, mixing, analysis, and device I/O.
>
> **Name**: Dhvani (ध्वनि, Sanskrit) — sound, resonance.
> Cyrius port of a 23,695-line Rust library (frozen at `rust-old/` as the parity oracle). Consumed as a standalone, reusable bundle.

---

## Design Principles

1. **f64 internally** — all processing in 64-bit float; format conversion at I/O boundaries only (i16/i24/i32/f32/f64/u8/i8, G.711 A-law / µ-law)
2. **Sample-accurate** — clock, mixing, and DSP operate at sample granularity
3. **Zero-allocation hot path** — mixing and DSP reuse buffers; the free-less bump allocator makes per-frame alloc a leak
4. **Packed kernels** — mixing, gain, RMS, resampling and the stereo biquad run on Cyrius packed verbs (SSE2/AVX2/NEON), each with its scalar form kept as the parity oracle (`docs/guides/simd.md`)
5. **FFI-free device I/O** — Linux audio capture/output via vani (raw `/dev/snd` ALSA PCM over ioctls, no libpipewire/libasound)

---

## Module Structure

Every module is a flat `src/<name>.cyr` unit in one bundle namespace: public functions
are `dhvani_*`, internal ones `dh_*`, constants `DHVANI_*` or `DH_*`, structs `Dh*`.
Modules never `include` each other: `[lib].modules` in `cyrius.cyml` orders them, in
dependency order. Grouped below by the original Rust layer:

```
src/
├── main.cyr           Smoke binary: prints "dhvani ready", includes no module
├── error.cyr          DHVANI_ERR_* codes (was NadaError enum), f64 tolerances/sentinels
│   buffer layer
├── buffer.cyr         AudioBuffer, SampleFormat, Layout, mix(), copy / add / mix into a caller's buffer with gain ramps (2.12.0, ADR 023), BufferPool
├── convert.cyr        i16/i24/i32/f32/f64/u8/i8, interleaved/planar, mono/stereo, 5.1 downmix
├── g711.cyr           G.711 A-law / µ-law codecs and converters, 16-bit scale (2.6.0, ADR 016)
├── resample.cyr       Linear + sinc resampling (Blackman-Harris window)
├── resample_hq.cyr    Multi-stage resampling: halfband stages + a polyphase stage, to a stated spec (2.6.1, ADR 017)
├── resample_rt.cyr    The multi-stage resampler, streamed: push / pull, alloc-free (2.8.0, ADR 017)
├── resample_mp.cyr    The low-latency (IIR halfband) multi-stage plan (2.8.1, ADR 017)
├── oversample.cyr     Streaming 2x / 4x oversampling for nonlinear stages + a tanh saturator (2.6.2, ADR 018)
├── dither.cyr         Dither for bit-depth reduction
├── dop.cyr            DSD over PCM (DoP): pack, unpack, detect, idle (2.11.0, ADR 021)
├── ambisonics.cyr     AmbiX (ACN / SN3D): encode, rotate, decode, orders 0–7 (2.11.1, ADR 022)
├── ops.cyr            Crossfade, fades, normalize to a loudness
│   dsp layer
├── dsp.cyr            noise_gate, hard_limiter, normalize, soft_knee_gain
├── biquad.cyr         BiquadFilter (8 types, Bristow-Johnson cookbook)
├── svf.cyr            State-variable filter
├── eq.cyr            ParametricEq (N-band cascade)
├── graphic_eq.cyr     GraphicEq
├── compressor.cyr     Compressor (envelope follower, soft knee, makeup gain)
├── multiband.cyr      MultibandCompressor (LR4 or linear-phase crossovers, a compressor per band, sidechain, solo / mute, graph node; ADR 007, 011)
├── stretch.cyr        time stretch + pitch shift (phase vocoder, offline; 2.4.0, ADR 008)
├── stretch_rt.cyr     Stretcher: the vocoder streamed, push / pull, alloc-free (2.4.1, ADR 009)
├── denoise.cyr        Denoiser: streaming noise suppression, min statistics + Wiener (2.4.2, ADR 010)
├── limiter.cyr        EnvelopeLimiter (brick-wall)
├── gate.cyr           Noise gate: attack, hold, release, hysteresis, range (2.12.2, ADR 025)
├── reverb.cyr         Reverb (Schroeder/Freeverb, 4 combs + 2 allpasses)
├── delay.cyr          DelayLine + ModulatedDelay (chorus/flanger)
├── deesser.cyr        DeEsser (biquad sidechain)
├── envelope.cyr       ADSR envelope generation
├── oscillator.cyr     PolyBLEP synthesis (sine, saw, square, triangle, noise)
├── lfo.cyr           LFO (6 shapes, sample-and-hold, tempo sync)
├── pan.cyr           StereoPanner (constant-power law)
├── gain_smoother.cyr  Gain smoothing
├── noise_reduction.cyr  Spectral noise reduction (STFT gating)
├── convolution.cyr    Convolution reverb: partitioned FFT, streamed
├── routing.cyr        N×M channel routing matrix
│   analysis layer
├── analysis.cyr       Spectrum type, spectrum_dft, loudness_lufs, is_silent
├── fft.cyr           Radix-2 Cooley-Tukey FFT
├── loudness.cyr       EBU R128 (K-weighting, gating, LRA)
├── dynamics.cyr       True peak (4x), crest factor, dynamic range
├── chroma.cyr         Chromagram (12 pitch classes)
├── key.cyr           Key detection
├── onset.cyr          Onset detection (spectral flux)
├── beat.cyr          Beat tracking
├── zcr.cyr           Zero-crossing rate
├── stft.cyr           STFT spectrograms
├── waveform.cyr       Downsampled min/max for UI visualization
│   clock / automation
├── clock.cyr          AudioClock (position, tempo, beats, PTS, seek)
├── automation.cyr     Parameter automation
│   midi layer
├── midi.cyr           NoteEvent, ControlChange, MidiEvent, MidiClip
├── midi_v2.cyr        MIDI 2.0 / UMP types
├── voice.cyr          VoiceManager (a pool the caller sizes; steals the oldest, quietest or lowest voice, or none)
├── midi_routing.cyr   VelocityCurve, MidiRoute, CcMapping
├── translate.cyr      MIDI 1.0 ↔ 2.0 conversion
├── smf.cyr          Standard MIDI Files: reader, writer, tempo map, clip conversion (2.5.0, ADR 012)
├── midi_sync.cyr    MIDI clock / SPP / MTC on the AudioClock timeline, followers (2.5.1, ADR 013)
├── sysex.cyr        SysEx: MIDI 1.0 framing, UMP SysEx7 / SysEx8 encoders + assembler (2.5.2, ADR 014)
├── mpe.cyr          MPE: zones (MCM / RPN), per-note bend / pressure / timbre into voices, channel allocator (2.5.3, ADR 015)
├── midi_ci.cyr      MIDI-CI: discovery, profile configuration, the MPE Profile (2.9.4, ADR 020)
│   graph / meter
├── graph.cyr          AudioNode, Graph, ExecutionPlan, GraphProcessor; live node state, stale plans (2.8.2), latency compensation (2.12.3, ADR 026)
├── graph_nodes.cyr    Graph-node forms of the streaming processors (2.8.2, ADR 019) and of a mixer's parts: input, gain, pan, EQs, gate, de-esser, delay, reverb, mixer, meters (2.12.1, ADR 024; the gate 2.12.2)
├── meter.cyr          PeakMeter, MeterBank, LevelMeter
│   device I/O layer  (vani/ALSA, no PipeWire)
├── capture.cyr        CaptureConfig, OutputConfig, AudioDevice descriptors
├── record.cyr         RecordManager, LoopRecordManager (accumulate in fixed-size chunks)
├── playback.cyr       AudioBuffer ↔ vani PCM (S16/S24/S32): blocking + RT ring player/recorder
├── device.cyr         Device enumeration + default-device open (via yukti)
│   compute
├── simd.cyr           Audio kernels: packed (f64v_* / f64v256_*) + their `_scalar` oracles
│   feature layers (wrap sibling bundles; not in dist/dhvani-core.cyr, and neither is playback)
├── synthesis.cyr      Synth engines via naad (subtractive, FM, additive, wavetable, granular, drum, vocoder)
├── voice_synth.cyr    Voice synthesis via svara (glottal, formant, phoneme, prosody, vocal tract) — bhava_bridge not ported yet
├── creature.cyr       Animal/creature vocals via prani
├── environment.cyr    Nature/environmental sounds via garjan
├── mechanical.cyr     Mechanical sounds via ghurni
├── sampler.cyr        Sample playback via nidhi
├── acoustics.cyr      Room acoustics via goonj (IR, convolution, FDN, ambisonics, presets)
└── g2p.cyr            Text → phonemes via shabda / shabdakosh / varna

tests/                 tests/*.tcyr (one per module) + proptest.tcyr;
                       tests/hw/ = hardware tests, skipped by name without a sound card;
                       *.bcyr = benchmarks
```

### Distribution

`cyrius distlib` concatenates every ported module but `device.cyr` in dependency
order into `dist/dhvani.cyr` — the single-file bundle a consumer links (do not
hand-edit it; rebuild with `cyrius distlib --all`). The sibling engines (abaco, naad, svara,
prani, garjan, ghurni, goonj, nidhi, sakshi, hisab, shravan, vani, yukti) are
`[deps]` entries, pinned by tag and vendored into `lib/`; the tests `include` them in
dependency order. A consumer supplies only the sibling bundles for the
feature layers it uses (synthesis, voice, sampler, acoustics, device I/O), and the
compiler warns of each function whose sibling is missing. That holds for
`playback.cyr` too: it is in the bundle and reaches vani through functions only, so a
program without device I/O links neither vani nor yukti. `device.cyr` alone stays outside, because it
names yukti constants, which do not prune: a consumer that wants enumeration or
the default device links it with the yukti and vani bundles.

`dist/dhvani-core.cyr` (`[lib.core]`, 2.12.5, [ADR 027](../decisions/027-core-bundle.md)) is the same without the
feature layers and `playback.cyr`: 65 modules, which need abaco and no other sibling and compile without a warning.
A consumer includes one of the two.

---

## Pipeline

```
Input (file, capture, synthesis, MIDI)
    │
    ▼
AudioBuffer (f64 interleaved, channels, sample_rate)
    │
    ├──▶ DSP chain (EQ → compress → gate → limit → reverb → delay)
    │
    ├──▶ Analysis (FFT spectrum, R128 loudness, dynamics, chromagram, onsets)
    │
    ├──▶ Audio graph (topological execution, double-buffered plan swap)
    │
    ├──▶ Mix (sum multiple sources with gain)
    │
    ├──▶ Resample (linear + sinc, 44.1k ↔ 48k ↔ 96k)
    │
    ├──▶ Meter (peak/RMS/LUFS)
    │
    ▼
Output (encode via shravan, play via vani/ALSA device I/O, sync via clock PTS)
```

---

## Key Types

### AudioBuffer
Core sample buffer. Holds f64 interleaved samples with channel count, sample rate, and frame count. Provides peak/RMS/gain/clamp operations. Fallible constructors return a valid handle or `0` (null) on error.

### AudioClock
Sample-accurate transport. Tracks position in samples, converts to seconds/ms/beats/PTS. Tempo-aware for DAW integration. Generates PTS timestamps for A/V sync with aethersafta.

### Spectrum
FFT magnitude analysis. Provides frequency bins, dominant frequency detection, and per-bin access. Radix-2 Cooley-Tukey FFT (O(n log n)) for production use; simple DFT available for small windows.

---

## Consumers

| Project | Usage |
|---------|-------|
| **shruti** | DAW — all audio math (mix, DSP, analysis, transport, synthesis) |
| **jalwa** | Media player — playback EQ, spectrum visualizer, resampling, normalization |
| **aethersafta** | Compositor — ALSA device capture (via vani), audio mixing for streams |
| **kiran** | Game engine — game audio, spatial sound, creature/environment synthesis |
