# ADR 011: multiband extras — a linear-phase crossover, a sidechain, band solo / mute, a graph node

## Status
**Accepted** (2026-12-01, 2.4.3). **Amended in 2.8.1:** a low-delay FIR crossover,
`new_low_delay()`, in place of the planned minimum-phase one. **Amended in 2.8.2:** the
graph node in that mode, and its latency while bypassed. This amends ADR 007, and closes the 2.4.x "Advanced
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

## Amended in 2.8.1 (a low-delay FIR crossover)

The "Not done" list above had "a minimum-phase FIR option (lower latency, not linear)".
The roadmap scheduled it for 2.8.1. Measured first, a minimum-phase FIR crossover cannot
work, and a low-delay one can.

### Why not minimum phase

Measured on Blackman-Harris windowed-sinc lowpasses at 48 kHz.
- **Bands made minimum phase one by one.**
  - They keep the linear-phase isolation, about −157 dB.
  - But each band gets its own delay: with crossovers at 100 / 400 / 2000 / 8000 Hz and
    4,095 taps, the low band peaks about 680 samples in and the top band 4.
  - So uncompressed, the bands no longer add back to flat. The sum has notches at the
    crossovers: −0.6 dB with two crossovers, −17.7 dB with four, −42 dB with seven.
- **Bands as differences of minimum-phase lowpasses.**
  - The sum stays exact, since the bands telescope.
  - But a minimum-phase lowpass lags in phase across its own passband. So the top band,
    the input minus the last lowpass, keeps the lows at only −10 dB.
- **Neither fixes the latency.** A steep low crossover is long whatever its phase.

A split sums to a pure delay only when its bands share one phase response. Linear phase is
one such case. The Linkwitz-Riley IIR tree is the other, with flat magnitude through
shared allpasses.

### Decision

1. **`dhvani_mbcomp_new_low_delay(crossovers, sample_rate, channels, taps, delay)`.** It is
   the linear-phase split with every lowpass centred at `delay` frames (1 .. (taps − 1) / 2)
   instead of the half-length.
   - The window rises over the first `delay` frames and falls over the rest. Each half is
     the Blackman-Harris window of that half-width, so `dh_mbc_fir_design` gained a centre
     argument.
   - In its passband the lowpass is close to a pure delay of `delay` frames. That makes
     each band, the difference of two lowpasses, close to the band itself.
2. **The bands still telescope.** Uncompressed, the sum is the input delayed by exactly
   256 + `delay` frames (`latency_frames()`, as the graph node reports it), to rounding.
   What `delay` costs is isolation:

   | crossover, taps | delay | latency at 48 kHz | top band at fc / 4 | low band at 4 fc |
   |---|---:|---:|---:|---:|
   | 2 kHz, 1,023 | 511 (linear) | 16 ms | −137 dB | −142 dB |
   | 2 kHz, 1,023 | 255 | 10.6 ms | −73 dB | −97 dB |
   | 2 kHz, 1,023 | 127 | 8 ms | −60 dB | −84 dB |
   | 2 kHz, 1,023 | 63 | 6.6 ms | −46 dB | −72 dB |
   | 100 Hz, 4,095 | 2,047 (linear) | 48 ms | −130 dB | −142 dB |
   | 100 Hz, 4,095 | 1,023 | 27 ms | −42 dB | −69 dB |
   | 100 Hz, 4,095 | 511 | 16 ms | −31 dB | −56 dB |

   The latencies include the convolver's 256-frame block. For comparison, the IIR
   crossover (LR4, 0 ms) is about −48 dB a quarter of the crossover away.
3. **At `delay` = (taps − 1) / 2 it is `new_linear_phase()`, bit for bit.**
   - `is_linear_phase()` reports 1 for any FIR crossover centred on its half-length.
   - `is_low_delay()` reports 1 for one centred before it.
   - The sidechain's twin, `set_crossovers` and `set_sample_rate` keep the centre.
4. **The linear-phase crossover is unchanged.** An A/B against the 2.8.0 module, compiled
   beside it under other names, gave the same bits over 24 configurations (1–4
   crossovers, mono and stereo, 255–1,279 taps, active band settings, one with the
   sidechain enabled).

### Verification

`tests/multiband.tcyr`, `low_delay`, 27 assertions:
- the refusals and the latency;
- the half-length case equal to linear phase, bit for bit;
- the uncompressed sum a pure delay (≤ 1e-9) with 2, 4 and 8 bands, delays 1–300;
- isolation at the documented points, and the trade against linear phase;
- the low band's impulse peaking at 256 + `delay`;
- DC at gain 1;
- the self-keyed sidechain equal to `process()`;
- `set_crossovers` keeping the delay, and 0 bytes per call;
- after `reset`, the output of a new instance at the moved crossovers;
- host blocks of any size giving the same bits.

**Mutation check:** 12 mutants (the window's two halves, the delay line's length, the
centre kept through the sidechain, redesign and constructors, the bounds and the two
predicates), all caught.

## Amended in 2.8.2 (the node in the low-delay mode)

- **The graph node is unchanged.** Its latency is fixed per instance, so the fixed field
  is right; `set_crossovers` and `set_sample_rate` keep it.
- **Bypassed, it reports latency 0** (ADR 019): the graph copies input 0 through it
  undelayed.
- `tests/graph_nodes.tcyr` runs it in the 2.8.1 low-delay mode (delay 127: latency 383)
  against the compressor itself, bit for bit.

## Amended in 2.8.3 (the 2.8.x close-out sweep)

- **The node's latency is asked live.** The 2.8.2 text above says the fixed field is
  right. It was not under the compressor's own bypass (`dhvani_mbcomp_set_bypass`), which
  leaves buffers undelayed: the node kept reporting 256 + delay, and a plan never went
  stale. The node now reports `latency_frames()`, or 0 while that bypass is on, as the
  denoiser's node does (ADR 019).
- **Leaving the bypass restarts the compressor** (ADR 005, the 2.8.3 bypass rule).
  - The bypass froze the FIR delay line and convolvers, or the IIR filters, and the band
    envelopes. Un-bypassed, the compressor replayed them: 383 frames of a 0.8 tone at
    full level, 2 s after the tone ended (low delay, delay 127). Its bands applied the
    gain reduction from before the bypass.
  - On 1 → 0, `set_bypass` now runs `reset()`: the main and key splitters and every band
    envelope. Solo / mute and every setting are kept, as `reset()` keeps them. The output
    starts as a fresh stream's.
  - A band's own `set_band_bypass` 1 → 0 resets that band's compressor envelope, through
    the compressor's rule.
  - The node registers `reset()` as its graph reset, so leaving the graph's bypass
    restarts it too (ADR 019).
  - Setting the state the compressor already has changes nothing. It allocates nothing.
- **Docs:**
  - `latency_frames()` is DH_MBC_FIR_BLOCK plus the lowpasses' centre: (taps − 1) / 2,
    or `delay`.
  - The low-delay example gives the latency: 383 frames (8 ms) at delay 127.
- **Tests:** `tests/multiband.tcyr` +21:
  - the node under the own bypass: latency 0, an impulse at frame 0, a stale plan;
  - exact zeros after un-bypass on silence, for low delay, linear phase, IIR and keyed;
  - after un-bypass the envelopes are at rest, and the output equals a reset twin's, keyed
    too;
  - 0 → 0 and 1 → 1 changing nothing;
  - 0 bytes.
- **Checked clean by the sweep:**
  - 27 bad-argument cases;
  - the low-delay design bit for bit against 2.8.0's at the half-length;
  - the bands' sum, exact at 256 + d;
  - NaN input, as 0;
  - the isolation figures above.
