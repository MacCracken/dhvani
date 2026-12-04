# dhvani — Roadmap

> Open work only, in release order. What shipped is in [`CHANGELOG.md`](../../CHANGELOG.md):
> the 2.4.x through 2.10.x lines are done (2.7.0 – 2.7.2 paid the debt; 2.8.3 closed the
> live path, 2.9.5 the MIDI line and 2.10.3 the vocoder line, each with its sweep), and
> 2.11.0 – 2.11.2 shipped the formats line's items (DSD over PCM, ambisonic layouts, the
> G.711 extras); its sweep is next. Live state is in
> [`state.md`](state.md), per-module parity in
> [`port-audit.md`](port-audit.md), and each module's decisions in
> [`docs/decisions/`](../decisions/).
>
> Rules for the work below:
> - **No oracle.** None of it exists in `rust-old/`, so each new module gets an ADR that
>   names its reference, as ADR 007 does for the multiband compressor. Work on an existing
>   module amends that module's ADR.
> - **Reorderable.** The versions are targets. A consumer's demand can reorder the lines,
>   and each release's scope is fixed when it starts.
> - **One change at a time.** Every bullet is its own change, tested and benched before
>   the next.
> - **Each feature line closes with a sweep:** a P(-1) audit of everything the line added,
>   as 2.3.3 and 2.6.3 did.
> - **Docs are not a release of their own.** Documentation work rides with the code release
>   in progress. Since 2.7.1 `cyrius audit` passes whole, and every release keeps it so: a
>   new fn lands with its doc comment.
> - **Shipped work leaves this file.** When a release ships, its entry goes to the
>   CHANGELOG and comes out of here.

## How the order is set

1. **By who uses it.** Consumer use was checked in each consumer's code on 2026-12-01:
   - **shruti (DAW):** its Rust code uses `dsp`, `buffer`, `meter`, `graph` and
     `capture`, and a little `midi`.
   - **aethersafta (compositor):** `dsp` and `graph`.
   - **jalwa (media player, on the bundle):** the graphic EQ and buffer helpers.
   - **Nothing uses the phase vocoder yet.**
   - **kiran (game audio):** nothing to check yet.

   So the work goes in this order:
   - the graph and live rate conversion, which existing use touches;
   - MIDI, which shruti uses;
   - vocoder quality, a feature already shipped that nothing uses yet;
   - new formats, which no consumer has asked for.
2. **Within a line, foundations before what builds on them.** Each line says which item
   waits on which.

## 2.11.x — Formats and spatial audio

- **2.11.3 — Close-out sweep.** A P(-1) audit of what 2.11.0 – 2.11.2 added: DoP, ambisonics
  and the G.711 extras.

## Later, demand-gated

These are unscheduled until a consumer asks. They are listed most likely first, and each
says who would ask.

- **Multiband dynamics extras** (ADRs 007, 011), for a DAW mixer (shruti):
  - per-band lookahead;
  - a sidechain input;
  - band solo / mute for metering UIs;
  - a stereo-linked key from a different channel count.
- **MIDI extras** (ADRs 012–015, 020), for a DAW (shruti) or an instrument (kiran); each
  ADR's "Not done" list says why it waits:
  - MIDI-CI property exchange and process inquiry, and a discovery state machine
    (timeouts, MUID collisions);
  - the MPE Profile on manager channels other than 1, and its 14-bit bipolar controllers;
  - the other universal SysEx codecs: sample dump, tuning, General MIDI, MMC, MSC;
  - UMP JR timestamps, and Flex Data tempo and time signature;
  - RIFF RMID unwrapping in the SMF reader.
- **Variable-ratio resampling,** to follow the clock drift between two devices (capture
  into playback). It builds on 2.8.0, for a consumer that runs two clocks at once.
- **8× oversampling and beyond** (ADR 018), for a stage whose harmonics 4× cannot hold.
- **G.711.1 wideband** (ADR 016). It is a codec of its own, for a telephony consumer.
- **G.711 concealment extras** (ADR 016, 2.11.2), for a telephony consumer: 5 ms packets
  or 16 kHz (the Appendix I constants rescaled, and checked anew), and the Hanning
  overlap-adds the Appendix offers in place of triangles.
- **Ambisonics extras** (ADR 022), for game audio (kiran):
  - AllRAD or energy-preserving decoders for uneven layouts (5.1, 7.1, hemispheres);
  - binaural decoding (an HRIR set, a convolution per virtual speaker);
  - mixed-order and horizontal-only (2D) layouts, and FuMa above first order;
  - mirroring and zoom effects, and a slerped rotation for large jumps within a block.
- **DSD extras** (ADR 021), for a media player (jalwa):
  - native DSD output (ALSA `DSD_U8` / `DSD_U16` / `DSD_U32`), once vani has those format
    codes;
  - DSD → PCM conversion (a decimation filter), to play DSD on a DAC without DoP;
  - polarity inversion (a bitwise NOT of the DSD bytes before packing).
- **True-envelope formants** (ADR 008's 2.10.2 section), for a vocal tool (shruti): an
  iterated cepstrum with its order set from a pitch track. On a vowel it holds the envelope
  to 0.1–1.8 dB where the one pass holds 2.3–5.6, at 7–42 times the envelope's cost.

## 2.x.x — waiting on something outside dhvani

These are listed by how soon each could unblock. The cyrius items come first, since that
toolchain is the most active upstream.

| Item | Waits on | Then |
|------|----------|------|
| AVX2 gate in the stdlib | cyrius fixing the issue filed 2026-11-19 | bump the toolchain and drop dhvani's local check (2.4.0). |
| Packed `peak_abs` / `clamp` / `noise_gate` | cyrius packed min / max / compare verbs | vectorize them, keeping each `_scalar` form as the oracle (`docs/guides/simd.md`). |
| `voice_synth/bhava_bridge` (881 LOC, 38 oracle tests): the `bhava-voice` feature | bhava porting to Cyrius (it is still Rust) | port it one-for-one. It is the last `rust-old` module that can port. |
| Consumers on the bundle | each consumer's own port | see below. |
| f32 lane path (`f32v8_*`, 8 lanes) | a consumer that wants f32 throughput over f64 precision | add it beside the f64 kernels. |
| JACK backend | a Cyrius JACK client (its socket protocol) or FFI | a device backend beside vani. |
| CoreAudio / WASAPI / WASM | Cyrius FFI and those targets | backends beside vani. |

Consumers on the bundle:
- **jalwa** pins dhvani 2.2.4. It calls only the graphic EQ, a few buffer helpers and
  `dhvani_analysis_suggest_gain`; its decoding and resampling go through tarang. Moving
  it to 2.3.4 or later means bumping its pins to cyrius 6.7.18 and abaco 2.8.0; that is
  jalwa-side work.
- **shruti** and **aethersafta** are still Rust, on the Rust dhvani. **kiran** has no
  code to check yet.

dhvani keeps the consumer surface stable: `state.md` lists jalwa's calls, so grep a
consumer before changing one.

## Not planned

- **`ffi` (C ABI).** Consumers are Cyrius-native, and the free-less allocator breaks the
  `*_free` model. Re-architect it as an in-language handle table only if a C boundary is
  ever needed.
- **`capture/pw` (PipeWire capture).** It is superseded by vani's device I/O (ADR 004).
- **Out of scope, as in the Rust project:**
  - audio file I/O (shravan / tarang);
  - plugin hosting, composition / sequencing / timeline and the DAW UI (shruti);
  - streaming protocols (aethersafta);
  - neural TTS and text-to-phoneme ML models (hoosh).
