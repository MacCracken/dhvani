# dhvani — Roadmap

> Open work only. What shipped is in [`CHANGELOG.md`](../../CHANGELOG.md): every line from
> 2.4.x through 2.11.x is done, and 2.11.3 closed the last with its sweep. **Next is the
> review and gap analysis below.** No release is scheduled until it reports. Live state is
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

## Next: a review and gap analysis (scheduled 2026-12-04)

Two passes over the engine as it stands at 2.11.3: 75 source files, about 29.8k lines and
1,268 public functions, nearly three times what the 2.3.3 sweep read. Each sweep since
(2.6.3, 2.8.3, 2.9.5, 2.10.3, 2.11.3) audited only what was added after the one before it.
Nothing has audited the whole since 2.3.3, and the 2.7.x debt line's changes fell between
two sweeps. The review goes first, since fixes come before new work.

1. **Review: a P(-1) audit of the whole engine,** by the sweep method: parallel read-only
   audits, every claim proved with a probe on the 2.11.3 bundle, and every fix with a test
   that fails on 2.11.3. It looks for what a sweep of one line can miss:
   - **the cross-cutting rules, on every public entry point:**
     - bounds that reject NaN (`dh_in_range`);
     - no bad sample kept in state past its block (ADR 005);
     - no allocation per sample or per block on a hot path;
     - no path to `vec_get`'s `exit(1)`;
     - packed SIMD only through the `dh_simd_row_*` helpers;
   - **the seams between modules:**
     - the graph-node forms over each processor (ADR 019);
     - the playback and capture glue;
     - each feature-gated layer's calls, resolving to the sibling bundle they mean (a
       deleted name rebinds silently);
   - **the 2.7.x debt line's changes,** which no sweep has read;
   - **the docs against the code:** the ADRs' claims, `state.md`, `port-audit.md`, the
     README and the guides;
   - **a full benchmark run,** as the baseline the next line measures against.
2. **Gap analysis: what the engine lacks, against four references:**
   - **`rust-old`:** every public function and `#[test]` accounted for, as ported, dropped
     with its reason, or blocked (bhava).
   - **The consumers.** Each call shruti and aethersafta make into the Rust dhvani mapped to
     the bundle, so their ports find nothing missing. On 2026-12-01 shruti used `dsp`,
     `buffer`, `meter`, `graph`, `capture` and a little `midi`, and aethersafta `dsp` and
     `graph`. For jalwa: what moving its pin from 2.7.2 to the current release needs.
   - **The Goal** (`CLAUDE.md`): each area it names checked for what an engine consumer
     would expect and not find. The areas are buffers, formats, mixing, resampling, DSP,
     MIDI, analysis, the graph, metering, device I/O and the synthesis layers.
   - **Upstream:** the waits below (packed min / max verbs, vani's DSD formats), and newer
     tags of each dependency (`dependency-watch.md`).

**What it produces:** a findings ledger in `docs/development/`.
- Defects ship as 2.11.x patches from 2.11.5, each by the usual release process.
- Gaps re-rank the demand-gated list below, and the line at its top is scheduled here.
- The write-up rides with the first release that follows.

## Later, demand-gated

These are unscheduled until a consumer asks, or until the gap analysis schedules one. They
are listed most likely first, and each says who would ask.

- **`voice_synth/bhava_bridge`,** the `bhava-voice` feature (881 lines, 38 oracle tests):
  mood, stress, energy and personality mapped to voice parameters. It is the last `rust-old`
  module that can port. It waited for bhava, which is in Cyrius since its 3.0.0
  (2026-12-11), so what is left is dhvani's own work:
  - port the module one-for-one against bhava's `dist/bhava-f64.cyr`;
  - check bhava's names against the rest of the stack, as each bundle's were;
  - its 38 tests, a `[deps.bhava]` entry, and an ADR amendment if a mapping has to differ.
- **Multiband dynamics extras** (ADR 011), for a DAW mixer (shruti):
  - per-band lookahead;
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
    codes (1.3.2 does not);
  - DSD → PCM conversion (a decimation filter), to play DSD on a DAC without DoP;
  - polarity inversion (a bitwise NOT of the DSD bytes before packing).
- **True-envelope formants** (ADR 008's 2.10.2 section), for a vocal tool (shruti): an
  iterated cepstrum with its order set from a pitch track. On a vowel it holds the envelope
  to 0.1–1.8 dB where the one pass holds 2.3–5.6, at 7–42 times the envelope's cost.

## 2.x.x — waiting on something outside dhvani

These are listed by how soon each could unblock. The cyrius item comes first, since that
toolchain is the most active upstream. Each was rechecked on 2026-12-26 at cyrius 6.7.24,
which has the stdlib AVX2 fix (taken in 2.11.4) but no packed min / max / compare verb.

| Item | Waits on | Then |
|------|----------|------|
| Packed `peak_abs` / `clamp` / `noise_gate` | cyrius packed min / max / compare verbs | vectorize them, keeping each `_scalar` form as the oracle (`docs/guides/simd.md`). |
| Consumers on the bundle | each consumer's own port | see below. |
| f32 lane path (`f32v8_*`, 8 lanes) | a consumer that wants f32 throughput over f64 precision | add it beside the f64 kernels. |
| JACK backend | a Cyrius JACK client (its socket protocol) or FFI | a device backend beside vani. |
| CoreAudio / WASM | Cyrius FFI and those targets | backends beside vani. |
| WASAPI | a consumer on Windows. A Cyrius program can import from any DLL since 6.7.20 (`#pe_import`); calling WASAPI's COM interfaces from one is untried | a device backend beside vani. |

Consumers on the bundle:
- **jalwa** pins dhvani 2.7.2, on cyrius 6.7.18 and abaco 2.8.0. It calls only the graphic
  EQ, a few buffer helpers and `dhvani_analysis_suggest_gain`; its decoding goes through
  shravan. It stayed at 2.7.2 because 2.11.2 took its build past cyrius's limit of 512
  `#derive` registrations, a limit cyrius dropped in 6.7.19. Moving it to 2.11.4 means
  cyrius 6.7.23 or newer, abaco 2.11.0 and the sibling tags in `dependency-watch.md`, in one
  step; that is jalwa-side work.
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
