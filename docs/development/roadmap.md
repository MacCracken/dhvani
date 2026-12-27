# dhvani — Roadmap

> Open work only. What shipped is in [`CHANGELOG.md`](../../CHANGELOG.md): every line from
> 2.4.x through 2.11.x is done, and 2.11.3 closed the last with its sweep. The review and
> gap analysis of 2.11.4 has reported, and 2.11.5 to 2.11.7 shipped its repairs. **The 2.12.x line,
> the mixer building blocks, is open** since 2.12.0. Live state is
> in [`state.md`](state.md), per-module parity in
> [`port-audit.md`](port-audit.md), and each module's decisions in
> [`docs/decisions/`](../decisions/).
>
> Rules for the work below:
> - **No oracle.** None of it exists in `rust-old/`, so each new module gets an ADR that
>   names its reference, as ADR 007 does for the multiband compressor. Work on an existing
>   module amends that module's ADR.
> - **Ordered by who uses it.** A line that a consumer's code touches goes before one that
>   nothing uses yet. Within a line, foundations go before what builds on them. The
>   versions are targets: a consumer's demand can reorder the lines, and each release's
>   scope is fixed when it starts.
> - **One change at a time.** Every bullet is its own change, tested and benched before
>   the next.
> - **Each feature line closes with a sweep:** a P(-1) audit of everything the line added,
>   as 2.3.3 and 2.6.3 did.
> - **Docs are not a release of their own.** Documentation work rides with the code release
>   in progress. Since 2.7.1 `cyrius audit` passes whole, and every release keeps it so: a
>   new fn lands with its doc comment.
> - **Shipped work leaves this file.** When a release ships, its entry goes to the
>   CHANGELOG and comes out of here.

## 2.12.x — mixer building blocks

For aethersafta's pipeline and shruti's effects, in the order the maintainer settled on 2026-12-26.
2.12.0 shipped the mixing calls, the gain ramps and the delay's setters (ADRs 023 and 005).

- **2.12.1: graph-node forms** of gain, pan, the parametric and the graphic EQ, de-esser, delay, reverb,
  a mixer and a meter, in ADR 019's pattern.
  - Gain and mixer build on 2.12.0's ramps: a change moves across the next block.
  - The delay node reports latency 0. `dhvani_delay_latency_frames()` is the echo's time, and
    compensating for it would hold every other path back by it.
  - To settle when it starts: an input node, which hands a captured buffer to the graph.
    aethersafta's graph begins with one, and the gap analysis did not list it.
- **2.12.2: a gate with attack, hold and release,** and its node. Today's `noise_gate` stays as it is, for
  parity. It zeroes samples at every zero crossing: 201 holes a second in a 100 Hz tone 14 dB over the
  threshold, 13 % of the samples.
- **2.12.3: a delay that applies the compensation a plan reports,** off by default.
  - `dhvani_plan_compensation_delay()` holds one delay a node, which is wrong for a node that feeds two
    paths: with 100 frames needed into one and 40 into the other, it says 40. So the delay has to be
    worked out for each connection, beside that call, which stays as rust-old has it.
- **2.12.4: the closing sweep.**

## Later, demand-gated

These are unscheduled until a consumer asks. The gap analysis re-ranked them on 2026-12-26 by who
would use each: first what a consumer's code already does without dhvani, then what a consumer's
roadmap names, then the rest ([`review-2.11.4.md`](review-2.11.4.md), Part 2). The first is
the 2.12.x line above.

What a consumer's code needs today:

1. **Mixer building blocks:** the 2.12.x line above.
2. **Live loudness,** for aethersafta's master bus, shruti's meters and jalwa's normalizer:
   - a streaming EBU R128 meter: momentary, short-term, integrated, range. The level meter's
     `lufs` has no K-weighting;
   - true peak by BS.1770's filter (`analyze_dynamics` reads 1.1 dB low at a quarter of the rate);
   - a lookahead limiter that holds it: at a −1 dBFS ceiling today's lets +2.1 dB through
     between samples.
3. **32-bit float PCM,** which shruti's file and device paths use. `DH_FMT_F32` names a format
   that nothing encodes: `dhvani_convert_f64_to_f32` copies. Bytes both ways, then FLOAT_LE in
   the device glue, which vani already opens.
4. **Analysis into a caller's buffer,** for jalwa's visualizer and shruti's analyzers. A
   4,096-point `dhvani_fft_spectrum` allocates 98 KB a call, 5.9 MB a second at 60 frames.
5. **Device events and capabilities,** for aethersafta's capture: hot-plug, overruns, and the
   rates and channels a device takes. `DH_CEVENT_*` exist and nothing emits them.

What a consumer's roadmap names:

6. **A core bundle without the synthesis stack** (jalwa). The core links with abaco alone, but a
   consumer vendors all 18 dependencies. Check first whether `cyrius deps` can resolve a
   `[lib.<profile>]` without the manifest's other `[deps]`.
7. **MIDI-CI property exchange** (shruti, ADR 020), and with it the other MIDI-CI items: process
   inquiry, and a discovery state machine (timeouts, MUID collisions).

What no consumer's code or roadmap asks for yet:

8. **`voice_synth/bhava_bridge`,** the `bhava-voice` feature (881 lines, 38 oracle tests), the last
   `rust-old` module that can port. It was first in this list. It goes below the lines above by
   the ordering rule: no consumer calls it. Nothing blocks it: bhava 3.1.3's `bhava-f64` bundle
   shares no name with dhvani or the 19 vendored bundles (checked 2026-12-26). What is left is the
   module's seven functions, its 38 tests, a `[deps.bhava]` entry, and an ADR amendment if a
   mapping has to differ.
9. **Multiband dynamics extras** (ADR 011), for a DAW mixer: per-band lookahead (after 2's
   limiter), and a stereo-linked key from a different channel count.
10. **Pitch tracking and true-envelope formants** (ADR 008's 2.10.2 section), for a vocal tool:
    dhvani has no monophonic pitch tracker, and the iterated cepstrum sets its order from one. On a
    vowel it holds the envelope to 0.1–1.8 dB where the one pass holds 2.3–5.6, at 7–42 times
    the envelope's cost.
11. **Variable-ratio resampling,** to follow the clock drift between two devices (capture into
    playback). It builds on 2.8.0, for a consumer that runs two clocks at once.
12. **The other MIDI extras** (ADRs 012–015, 020); each ADR's "Not done" list says why it waits:
    - the MPE Profile on manager channels other than 1, and its 14-bit bipolar controllers;
    - the other universal SysEx codecs: sample dump, tuning, General MIDI, MMC, MSC;
    - UMP JR timestamps, and Flex Data tempo and time signature;
    - RIFF RMID unwrapping in the SMF reader.
13. **Ambisonics extras** (ADR 022), for game audio. kiran's code pans in stereo today:
    - AllRAD or energy-preserving decoders for uneven layouts (5.1, 7.1, hemispheres);
    - binaural decoding (an HRIR set, a convolution per virtual speaker);
    - mixed-order and horizontal-only (2D) layouts, and FuMa above first order;
    - mirroring and zoom effects, and a slerped rotation for large jumps within a block.
14. **DSD extras** (ADR 021), for a media player:
    - native DSD output (ALSA `DSD_U8` / `DSD_U16` / `DSD_U32`), once vani has those format
      codes (1.3.4 does not);
    - DSD → PCM conversion (a decimation filter), to play DSD on a DAC without DoP;
    - polarity inversion (a bitwise NOT of the DSD bytes before packing).
15. **8× oversampling and beyond** (ADR 018), for a stage whose harmonics 4× cannot hold.
16. **G.711.1 wideband, and concealment extras** (ADR 016), for a telephony consumer: 5 ms packets
    or 16 kHz (the Appendix I constants rescaled, and checked anew), and the Hanning
    overlap-adds the Appendix offers in place of triangles.

## 2.x.x — waiting on something outside dhvani

These are listed by how soon each could unblock. The cyrius item comes first, since that
toolchain is the most active upstream. Each was rechecked on 2026-12-26 at cyrius 6.7.24, the
pin, and against the changelog of 6.8.4, the newest: neither has a packed min / max / compare verb.

| Item | Waits on | Then |
|------|----------|------|
| Packed `peak_abs` / `clamp` / `noise_gate` | cyrius packed min / max / compare verbs | vectorize them, keeping each `_scalar` form as the oracle (`docs/guides/simd.md`). |
| Consumers on the bundle | each consumer's own port | see below. |
| MIDI device I/O, which shruti's roadmap names | a MIDI endpoint in vani or yukti (ALSA rawmidi or the sequencer); neither has one | feed it to `midi`, `midi_sync` and `sysex`, which read bytes and UMP words already. |
| f32 lane path (`f32v8_*`, 8 lanes) | a consumer that wants f32 throughput over f64 precision | add it beside the f64 kernels. |
| JACK backend | a Cyrius JACK client (its socket protocol) or FFI | a device backend beside vani. |
| CoreAudio / WASM | Cyrius FFI and those targets | backends beside vani. |
| WASAPI | a consumer on Windows. A Cyrius program can import from any DLL since 6.7.20 (`#pe_import`); calling WASAPI's COM interfaces from one is untried | a device backend beside vani. |

Consumers on the bundle:
- **jalwa** is on it: its manifest pins 2.11.6, with cyrius 6.7.24. It calls the graphic EQ, a few buffer
  helpers and `dhvani_analysis_suggest_gain`; its decoding goes through shravan.
- **shruti** (dhvani 0.21.3), **aethersafta** (1.x) and **kiran** (1.1, optional) are still Rust, on
  the Rust dhvani. Every call they make is mapped to the bundle in
  [`G-consumers.tsv`](review-2.11.4/G-consumers.tsv). Seven have no replacement, and items 1 and
  5 above cover the ones worth adding.

dhvani keeps the consumer surface stable: `state.md` lists jalwa's calls, so grep a
consumer before changing one.

## Not planned

- **`ffi` (C ABI).** Consumers link the bundle once they are ported, and the free-less allocator breaks the
  `*_free` model. Re-architect it as an in-language handle table only if a C boundary is
  ever needed.
- **`capture/pw` (PipeWire capture).** It is superseded by vani's device I/O (ADR 004).
- **Out of scope, as in the Rust project:**
  - audio file I/O (shravan / tarang);
  - plugin hosting, composition / sequencing / timeline and the DAW UI (shruti);
  - streaming protocols (aethersafta);
  - neural TTS and text-to-phoneme ML models (hoosh).
