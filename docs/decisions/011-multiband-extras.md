# ADR 011: multiband extras — a linear-phase crossover, a sidechain, band solo / mute, a graph node

## Status
**Accepted** (2026-12-01, 2.4.3). This amends ADR 007, and closes the 2.4.x "Advanced
DSP" line (`roadmap.md`). There is no rust-old oracle. The references are the 2.4.2
module itself (the IIR path must not move a bit) and analytic properties: telescoping
bands, symmetric impulse responses, and self-keying equal to plain processing.

## Context

ADR 007 left four extras for later: a sidechain input, band solo and mute, a graph-node
wrapper, and a linear-phase (FIR) crossover with its latency reported. They share one
change to the module's shape. The crossover becomes an object, a splitter, that can be
built two ways, and that a sidechain can have a twin of.

## Decision

1. **A splitter object (`DhMbSplit`)** owns the crossover state and the band scratch. It
   is built as IIR (`new()`, the 2.3.4 Linkwitz-Riley tree) or as FIR
   (`new_linear_phase()`).
   - The compressors, the summing and the settings work on either.
   - The IIR path keeps its exact arithmetic. Checked against the 2.4.2 module, loaded side
     by side:
     - 1–7 crossovers, mono and stereo;
     - blocks of 1–777 frames;
     - `set_crossovers`, `set_sample_rate` and `reset`;

     with identical output bits.
2. **The linear-phase crossover: lowpasses whose differences are the bands.**
   - **The lowpasses.** Each crossover f[j] gets a linear-phase lowpass: a Blackman-Harris
     windowed sinc, `taps` long (odd, 63–65535), centred, its window spanning the whole
     length, scaled to DC gain 1.
   - **The bands.** Band 0 is lowpass 0. Band k is lowpass k minus lowpass k−1. The top
     band is the input, delayed to match, minus the last lowpass.
   - **They telescope.** Uncompressed, the sum is the input delayed by `latency_frames()`
     to rounding (≤ 1e-9 measured, 2–8 bands). A band's impulse response is symmetric
     about that latency (≤ 1e-12), which is linear phase.
   - **The engine.** The lowpasses run on the existing partitioned convolver with mix 1:
     pure wet, one fixed 256-frame block of latency at any host block size.
   - **The latency** is 256 + (taps − 1) / 2. For 4095 taps that is 2,303 frames, 48 ms at
     48 kHz, with a transition band of about 5.5 × rate / taps = 64 Hz. The IIR crossover
     reports 0.
   - **No allocation after the constructor.** The constructor makes each convolver's
     per-channel state, so the first `process()` allocates nothing.
   - **Moving crossovers.** `set_crossovers` refills each convolver's IR in place (same
     length, same partitions, no allocation) and restarts it from silence. The output is
     a delay again one window later.
3. **A sidechain: a twin splitter for the key.**
   - `enable_sidechain()` is the one setup call that allocates. It builds a second
     splitter like the main one.
   - `process_sidechain(buf, key)` splits both signals. Each band's compressor detects on
     the key's same band (`dhvani_comp_process_keyed`, new in `src/compressor.cyr`) and
     applies its gain to the main band.
   - Keyed by itself, it equals `process()` bit for bit, IIR and FIR. That works because
     the twin splitter computes the same bands, and the keyed compressor loop is the plain
     loop with the detector pointer moved. The compressor's own guard test, bit-identical
     to the 2.3.2 loop, still passes.
   - The key needs the instance's channel count and at least the buffer's frames.
     Otherwise it is refused and `buf` is left untouched.
4. **Solo and mute.**
   - A band reaches the output when it is not muted, and is soloed if any band is.
   - Mute wins over solo. With no audible band the output is silence.
   - Every band's compressor runs either way, so un-muting finds its envelope current.
   - The setters allocate nothing.
5. **The graph node.**
   - `graph_node()` wraps the instance as a `DhGraphNode`. Input 0 is the signal; with the
     sidechain enabled, input 1 is the key. The graph orders inputs by connection, so
     connect the signal first.
   - The node copies input 0 into its output and processes it in place.
   - It supports bypass: the processor copies input 0 through.
   - Its latency is `latency_frames()`, which the plan's compensation reads.

## Consequences

- **Cost** (`BENCHMARKS.md`, 2.4.3): the linear-phase crossover costs a partitioned
  convolution per crossover per channel. The keyed path costs a second split.
- **The library's dependencies.** `src/multiband.cyr` now draws on resample (the FIR
  design kernel), convolution and graph. A suite that includes it needs those modules.
  The bundle order is unchanged, since functions resolve across the flat bundle.
- **Not done, demand-gated:**
  - a minimum-phase FIR option (lower latency, not linear);
  - per-band lookahead;
  - a stereo-linked key from a different channel count.
