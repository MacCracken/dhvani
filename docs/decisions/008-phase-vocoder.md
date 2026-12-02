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
