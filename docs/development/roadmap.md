# dhvani — Roadmap

> Open work only, in release order. What shipped is in [`CHANGELOG.md`](../../CHANGELOG.md):
> the 2.4.x, 2.5.x and 2.6.x lines are done, and 2.6.3 closed the last of them. Live state
> is in [`state.md`](state.md), per-module parity in [`port-audit.md`](port-audit.md), and
> each module's decisions in [`docs/decisions/`](../decisions/).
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
>   as 2.3.3 and 2.6.3 did. The 2.7.x debt line needs none, because each of its changes is
>   checked against the output as it stands.
> - **Shipped work leaves this file.** When a release ships, its entry goes to the
>   CHANGELOG and comes out of here.

## How the order is set

1. **Debt before features, in the order that avoids rework.**
   - The one resource defect goes first.
   - The refactors come next, so the features that rework those modules start from the
     new code.
   - The docs come last, so they describe the code as it ends up. The audit gate is
     still green before any feature work starts.
2. **Then by who uses it.** Consumer use was checked in each consumer's code on 2026-12-01:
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
3. **Within a line, foundations before what builds on them.** Each line says which item
   waits on which.

## 2.7.x — Debt

- **2.7.0 — Phase-vocoder offline memory** (amends ADR 008). The offline vocoder's
  span-long accumulators move to the real-time path's window-sized ones, which takes the
  memory from O(span) to O(window).
  - That saves about 1.8 GB on a 10-minute ×4 pitch shift.
  - The 2.6.3 output is the oracle, and the release carries a memory bench.
  - It goes first because it is a resource defect, not a refactor. The 2.10.x quality
    work then builds on the window-sized form.
- **2.7.1 — The 2.6.3 sweep's untaken refactors** (CHANGELOG `[2.6.3]`, *Not taken*):
  - the halfband decimator's interior / edge split, before 2.8.0 reuses those stages;
  - a single NaN scrub in the multiband FIR split;
  - the denoiser's locals;
  - a running clock-follower sum;
  - a single-pass MPE Reset All Controllers;
  - the stretcher's per-sample accessor hoist;
  - direct G.711 i16 loops.

  Each one stays only with a bench win and bit-identical output. The others are dropped,
  with the numbers recorded.
- **2.7.2 — Docs debt.**
  - Document every fn that `cyrius audit`'s docs check flags: 463 at 2.6.3.
    - 333 are in `src/`, most of them in `midi_v2`, `midi`, `capture` and `graph`.
    - The rest are test and bench helpers.
  - The audit then passes whole, and from then on a release adds no undocumented fn.

## 2.8.x — The live path

- **2.8.0 — Streaming resampler** (amends ADR 017). Today dhvani resamples only whole
  buffers. `DhResampler` does live rate conversion:
  - a fixed source → target ratio;
  - blocks of any size, with state across blocks;
  - 0 bytes per block, and a reported latency.

  It runs ADR 017's halfband and exact-phase polyphase stages. The offline
  `dhvani_resample_multistage` is its oracle: the output must match it sample for sample
  once the latency is trimmed.
- **2.8.1 — Low-latency filter options:**
  - a minimum-phase design for 2.8.0's resampler (ADR 017);
  - minimum-phase (IIR allpass) halfbands for the oversampler (ADR 018);
  - a minimum-phase FIR multiband crossover (ADR 011).

  Each trades phase linearity for latency. The linear-phase forms stay the default.
- **2.8.2 — Graph-node forms.** Only the multiband compressor has one (2.4.3). Add a node
  form, reporting its latency so the graph's delay compensation lines up, for:
  - the oversampler with its stage;
  - the denoiser;
  - convolution;
  - the real-time pitch shift, with the stretch fixed at 1;
  - the zero-latency stages: compressor, limiter and saturator.

  This comes after 2.8.1, so each node wraps its processor's final form and is tested in
  both phase modes. Each amends its processor's ADR. The resampler stays outside the
  graph, which runs at one rate.
- **2.8.3 — Close-out sweep.**

## 2.9.x — MIDI completeness (ADRs 012–015)

- **2.9.0 — SMF extras** (ADR 012). This is what a DAW meets first when it imports and
  exports files:
  - a lenient reading mode that salvages broken files;
  - per-track tempo maps for format 2;
  - pitch bend, pressure and program changes kept in a clip, on a richer clip model.
- **2.9.1 — MIDI 1.0 gaps:**
  - Modes 3 / 4 (CC126 / 127 on the basic channel, ADR 015);
  - data increment / decrement (CC96 / 97) for RPNs (ADR 015);
  - reverse-play MTC quarter frames (pieces 7..0), and MTC cueing and user bits (ADR 013).
- **2.9.2 — UMP system messages.** Clock, SPP and MTC as MIDI 2.0 system packets, so
  `midi_sync` speaks UMP as well as bytes (ADR 013).
- **2.9.3 — SysEx content** (ADR 014):
  - the SysEx8 Mixed Data Set (statuses 8 and 9), which is refused today as a malformed
    packet;
  - the universal SysEx catalogue, starting with device inquiry.
- **2.9.4 — MIDI-CI.** Discovery and profile configuration, with the MPE profile and
  negotiated per-note controllers (ADRs 014, 015). MIDI-CI messages are universal SysEx,
  so this waits on 2.9.3.
- **2.9.5 — Close-out sweep.**

## 2.10.x — Phase-vocoder quality (ADRs 008, 009)

- **2.10.0 — Stereo phase lock.** Lock phase across the channels, so a wide image stops
  wobbling.
- **2.10.1 — Transients.** Detect onsets and reset the phase at them, offline and in real
  time, so a transient stops smearing over about one window (46 ms at 2048 / 44.1 kHz).
  - The reset hits every channel at once, inside 2.10.0's locked model.
  - The offline path can use `onset.cyr`. The real-time path needs a streaming detector.
- **2.10.2 — Formant preservation** for pitch shift. The spectral envelope stays in place
  while the pitch moves.
- **2.10.3 — Close-out sweep.**

## 2.11.x — Formats and spatial audio

- **2.11.0 — DSD over PCM (DoP).** Pack and unpack DSD64 / DSD128 in 24-bit PCM frames
  with the DoP marker bytes, for DACs that take it. It is first because the one consumer
  on the bundle is a media player.
- **2.11.1 — Ambisonic channel layouts,** for game audio. ACN order with SN3D
  normalization. First-order encode, decode and rotation, with higher orders on the same
  layout.
- **2.11.2 — G.711 extras** (ADR 016). No consumer has asked for these yet:
  - Appendix I packet-loss concealment;
  - µ-law ↔ A-law transcoding by Tables 3 and 4;
  - the optional µ-law zero suppression of §3.2.
- **2.11.3 — Close-out sweep.**

## Later, demand-gated

These are unscheduled until a consumer asks. They are listed most likely first, and each
says who would ask.

- **Multiband dynamics extras** (ADRs 007, 011), for a DAW mixer (shruti):
  - per-band lookahead;
  - a sidechain input;
  - band solo / mute for metering UIs;
  - a stereo-linked key from a different channel count.
- **Variable-ratio resampling,** to follow the clock drift between two devices (capture
  into playback). It builds on 2.8.0, for a consumer that runs two clocks at once.
- **8× oversampling and beyond** (ADR 018), for a stage whose harmonics 4× cannot hold.
- **G.711.1 wideband** (ADR 016). It is a codec of its own, for a telephony consumer.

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
