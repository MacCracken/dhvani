# ADR 008: time stretch and pitch shift are a phase vocoder with identity phase locking

## Status
**Accepted** (2026-11-20, 2.4.0). **Amended by ADR 009** (2.4.1): the per-frame code is
shared with the real-time stretcher, and the pitch read-back reads its kernel from a table. This is the first item of the 2.4.x "Advanced DSP" line
(`roadmap.md`). rust-old has no time stretch or pitch shift, so there is no oracle. This
ADR is the reference that `src/stretch.cyr` and `tests/stretch.tcyr` hold to.

## Context

The backlog carried "pitch shift / time stretch (phase vocoder / WSOLA)" from the Rust
roadmap. dhvani already has the parts a frequency-domain method needs:
- a power-of-two FFT (`src/fft.cyr`), table-driven since 2.3.3;
- the STFT framing (`src/stft.cyr`);
- a Blackman-Harris windowed sinc (`dhvani_resample_windowed_sinc`).

**Phase vocoder or WSOLA.**
- WSOLA (time-domain overlap-add with a similarity search) is cheap and good on speech.
  On polyphonic music it smears and stutters, and it has no natural pitch path.
- A phase vocoder handles tones of any count, and gives pitch shift by stretching and
  resampling.

## Decision

1. **A phase vocoder, buffer to buffer.**
   - **API:**
     - `dhvani_time_stretch(buf, ratio)` and `_win(buf, ratio, window_size)`;
     - `dhvani_pitch_shift(buf, semitones)`;
     - `dhvani_pitch_shift_ratio(buf, factor)` and `_win`.
   - **Ranges:** ratios and factors 0.25–4 (two octaves either way), semitones ±24. The
     window is a power of two in 256–65536, 2048 by default.
   - **Result:** a new buffer, or 0 on bad arguments. The input is never modified.
   - **Not real time.** It allocates the output plus O(window + output) scratch per call.
     The real-time streaming form is 2.4.1.
2. **Framing.**
   - Periodic Hann frames, with the synthesis hop fixed at N/4. Frame m reads the input
     at round(m · Hs / ratio), centred, with zeros outside the buffer.
   - Because the hop is fixed on the synthesis side, the output length is exactly
     round(frames · ratio) and the average ratio is exact.
   - Synthesis applies the same window, overlap-adds, and divides each sample by the
     summed squared window there. That also normalizes the edges.
3. **Phase propagation with identity phase locking** (Laroche & Dolson, 1999).
   - Peaks are the local maxima of each frame's magnitudes.
   - A peak's phase advances at its measured frequency:
     w = w_k + wrap(phi_m − phi_(m−1) − w_k · ha) / ha, over the actual analysis hop ha.
   - Every other bin takes its region's peak phase plus its own analysis offset from that
     peak. A region ends at the lowest bin between two peaks.
   - **Why locking is in 2.4.0, not deferred.** Without it, each bin's phase advances on
     its own. The cross-bin phase pattern of frame 0, which straddles the buffer start (half
     zeros), is then carried into every later frame, and the overlapping frames no longer
     add up.
     - Measured on a stationary sine: 0.87 of the level at 2×, 0.16–0.34 at 4×, and a 7%
       frequency error at 0.25×.
     - With locking, the worst case over 110 Hz–5 kHz and every ratio from 0.25 to 4 is a
       3e-6 frequency error and 0.9943 of the level.
   - Ratio 1 makes every synthesis phase the analysis phase (mod 2π), so the output is
     the input to rounding.
4. **Pitch shift = stretch by p, then read back at p samples per output sample.**
   - The read-back is a Blackman-Harris windowed sinc, 16 zero crossings each side. It is
     low-passed at 1/p when p > 1, so a tone shifted past Nyquist is removed, not aliased.
     Each output is normalized by its weight sum.
   - Frequencies scale by p, and the length is the input's.
5. **Channels are processed independently**, each with its own phases. A silent channel
   stays exactly silent.
6. **Bad input (ADR 005's rule).** A non-finite input sample is read as 0, so the output
   is bit for bit the output for 0 there. A non-finite output sample comes out as 0.

## Consequences

- **What the references check.** `tests/stretch.tcyr` (66 assertions) checks the analytic
  references, since there is no oracle:
  - ratio 1 identity (≤ 1e-9);
  - frequency (≤ 1e-4) and level (≤ 1.5%) at 4 tones × 7 ratios and 3 other window sizes;
  - two tones keeping their amplitudes and over 99% of the energy;
  - pitch moves of ±12, +7, −5, ±24 and +0.5 semitones;
  - no alias past Nyquist;
  - channel independence and non-finite input.

  Eight mutants are each caught, among them removing the locking.
- **Cost, offline.** On the bench box, one second of stereo at 44.1 kHz takes 137 ms to
  stretch 1.25× and 454 ms to pitch-shift +3 semitones.
  - The pitch read-back dominates the second figure: every tap's weight costs four trig
    calls.
  - The table-driven kernel landed in 2.4.1 (ADR 009). The same call takes 182 ms, and
    offline stretch is unchanged.
- **Known limits, all demand-gated follow-ups:**
  - Transients smear by about one window (46 ms at the default 2048 / 44.1 kHz); a
    smaller window trades tone smoothness for sharper attacks.
  - There is no transient detection or phase reset.
  - Stereo phase is not locked across channels, so a wide image can wobble slightly.
  - Formants move with the pitch, so there is no formant preservation.

## Amended in 2.6.3 (the 2.6.x close-out sweep)

- **Phase rows can no longer carry NaN forward.** The analysis phases and the synthesis
  phase accumulator are carried from frame to frame. Samples near f64::MAX overflow one
  frame's FFT and give NaN phases, which the phase locking then spread to every locked
  bin of every later frame: the rest of the buffer came out silent.
  - A non-finite phase is now cleared when it is stored. The frame that overflowed is
    lost, and the frames after it are the clean signal's.
  - Finite input is unchanged bit for bit. The real-time stretcher shares this code
    (ADR 009).

## Amended in 2.7.0 (window-sized scratch)

- **The offline calls run the streaming engine.** `dhvani_time_stretch*` and
  `dhvani_pitch_shift*` now feed the whole buffer through ADR 009's stretcher one window
  at a time, pulling into the output as it comes, then call `finish()` and pull the rest.
  - They moved to `src/stretch_rt.cyr`, after the engine.
  - `src/stretch.cyr` keeps what both paths run per frame and per output sample: the
    analysis and synthesis frame, the phase locking and the read-back kernel.
- **Memory is O(window), plus the output.** Decision 1 above said O(window + output)
  scratch. In fact the scratch was O(output):
  - two output-long accumulators (the overlap-added frames and the summed squared
    window);
  - for a pitch shift, also the whole stretched signal, factor × the input, every
    channel.

  Now the scratch is the engine's: its FIFOs, phase rows and one window of accumulator per
  channel, whatever the length. Measured for 2 s of stereo at 44.1 kHz, window 2048, ×4
  (the output is 1.41 MB for the pitch shift and 5.64 MB for the stretch):

  | call | 2.6.3 | 2.7.0 |
  |------|------:|------:|
  | pitch shift ×4 | 12.85 MB | 2.02 MB |
  | time stretch ×4 | 11.44 MB | 6.26 MB |

  That is about 0.6 MB of scratch in place of 11.4 MB. A 10-minute stereo pitch shift at ×4
  needed about 3.4 GB of scratch on top of its 0.42 GB output.
- **The output is unchanged, bit for bit, but for pitch exactly 1.**
  - At pitch 1 every output position is whole, and the engine reads the stretched sample
    itself.
  - The whole-buffer path ran the sinc read-back there. The read-back's weights at whole
    crossings are sin(πk) / (πk), about 1e-17 rather than 0, so it was off by up to
    1.1e-16.
  - The real-time stretcher already did this, so the two paths now agree there too.
- **Checked.**
  - `tests/stretch.tcyr` keeps the 2.6.3 whole-buffer loop as its reference. It runs
    135 calls (1–3 channels, lengths either side of the window, factors 0.25–4) plus
    edge cases, all bit for bit: 1 s stereo at the default window, NaN / Inf / 1e300
    samples, frames short of the storage, and rates 1 and 50 MHz.
  - It also asserts that the scratch is the same for 1 s and 2 s. On 2.6.3 the scratch
    doubled, from 2.97 MB to 5.79 MB for a pitch shift ×2.
  - A one-off A/B against the 2.6.3 module, compiled beside the new one under other
    names, compared 788 calls: bit for bit, and within 1.1e-16 at pitch exactly 1.
- **Rates.** The engine stores the sample rate but never reads it. The offline calls build
  it without `new()`'s 768 kHz cap, so they still take any rate ≥ 1, as before.
- **Cost: 3–5% slower offline** (`BENCHMARKS.md`, 2.7.0). That is the price of scratch
  that no longer grows with the length.
  - About half of it is the engine reading each input sample through an accessor call.
    Hoisting that read is a 2.7.1 item.
  - The rest is the engine's FIFO copies and accumulator slides.

## Amended in 2.7.1

- **The 2.7.0 cost is gone.** `dh_str_pump` now reads its window and writes its hop into
  the stretched FIFO without an accessor call per sample. The offline vocoder runs 1–4%
  faster than 2.6.3, where 2.7.0 had left it 3–5% slower (`BENCHMARKS.md`, 2.7.1). The
  output is the same bits.
