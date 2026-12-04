# ADR 008: time stretch and pitch shift are a phase vocoder with identity phase locking

## Status
**Accepted** (2026-11-20, 2.4.0). **Amended by ADR 009** (2.4.1): the per-frame code is
shared with the real-time stretcher, and the pitch read-back reads its kernel from a table.
Amended in 2.6.3, 2.7.0, 2.7.1, 2.10.0 (an opt-in lock of the channels' phases) and 2.10.1
(transients, ADR 009). This is the first item of the 2.4.x "Advanced DSP" line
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
   stays exactly silent. (Still the default; 2.10.0 adds an opt-in channel lock, below.)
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
  - There is no transient detection or phase reset. (2.10.1 adds both, with a ratio-1
    hold, as an option: ADR 009.)
  - Stereo phase is not locked across channels, so a wide image can wobble slightly.
    (2.10.0 adds the lock as an option, with a trade-off: see below.)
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

## Amended in 2.10.0 (the channel lock)

### What independent channels lose

Each channel's phases advance at its own measured peak frequencies. Where two channels
carry overlapping partials in different proportions, their peaks follow different partials
(each channel's louder one), so the phase difference between the channels drifts. That is
the "wide image" wobble decision 5 accepted, and it costs mono compatibility: a downmix of
the output is no longer the input's downmix stretched. Rubber Band documents the same
behaviour for its default: "the highest quality for the individual channels but a more
diffuse stereo image, an unnatural increase in "width", and generally a loss of mono
compatibility (i.e. mono mixes from stereo can sound phasy)" (`OptionChannelsApart`).
Mixxx reported the mono-compatibility loss as a broadcast problem (mixxx issue 11361), and
Rubber Band 3.2 reworked its `OptionChannelsTogether` to be mono-compatible.

### Decision: the lock shares each region's rotation across the channels

Identity phase locking (decision 3) already gives every bin of a peak's region one rotation:
its synthesis phase is its own analysis phase plus the peak's psi_p − phi_p. The lock makes
that rotation the same in every channel:
- the regions are found once, on the channels' summed magnitudes;
- each peak's phase is propagated from the channel loudest at that bin (the first of
  equals), from that channel's own previous phases;
- every channel's bins in the region take that rotation:
  psi_c,k = psi_p + phi_c,k − phi_r,p.

Each channel keeps its magnitudes, and every channel's synthesis spectrum is its analysis
spectrum turned by one angle per bin, the same in all channels. So any linear relation
between the input's channels holds in the output, to rounding: a mono downmix, mid and
side, a channel that is a mix of others. With one channel the lock is decision 3's
locking, bit for bit.

### The trade-off, and the default (a user decision, 2026-12-03)

Measured on the default window (2048) at 44.1 kHz, stretch 1.25:
- **What the lock gives:** with L = u + 0.6 v and R = 0.3 u + v (u and v tones 12 Hz
  apart, with noise), a third channel M = (L + R) / 2 comes out as the mean of L's and
  R's outputs to −310 dB. Each channel alone, it is +2 dB away: the phase relation is
  scrambled, at stretches 0.75, 1.25 and 2 and pitch shifts alike.
- **What it costs:** a channel's partial within about 3 bins of a louder partial in
  another channel takes that partial's rotation, so its overlapping frames no longer add
  up. 452 Hz alone in R beside 440 Hz (louder) in L drops from 0.40 to 0.05 (−18 dB);
  470 Hz is gone; 520 Hz (3.7 bins away) keeps its level. Each channel alone keeps all
  of them. This is what a mono vocoder already does to two close partials in one channel.
- **Where it matters little:** a source common to both channels, with independent noise
  around it, drifts at most 0.01–0.12 rad between the channels unlocked.

So the lock is a setting, off by default (the user's decision, matching Rubber Band's
default): existing multi-channel output is unchanged, bit for bit, and a caller who
needs mono compatibility (broadcast, DJ use) turns it on.

### API

- `dhvani_stretcher_set_channel_lock(st, on)` / `dhvani_stretcher_channel_lock(st)`. It is a
  setting: `reset()` keeps it, and it takes effect from the next vocoder frame.
- `dhvani_time_stretch_locked_win(buf, ratio, window_size)` and
  `dhvani_pitch_shift_ratio_locked_win(buf, factor, window_size)`: the offline calls, locked.
- The frame code is split so both paths run the lock: `dh_pv_analyze` (every channel's
  magnitudes and phases), `dh_pv_lock_frame` (the lock, then the phase rows stored), and
  `dh_pv_resynth` per channel. `dh_pv_synth`, one channel alone, runs the same pieces in
  its old order.

### Checked, and the cost

- **The default is unchanged:** 391,140 samples of 1–3 channel stretches and pitch shifts,
  offline and streamed with a pitch change mid-stream, hash the same through the 2.9.5
  and 2.10.0 bundles.
- **+43 assertions** (`stereo_lock_2_10_0` in `tests/stretch.tcyr` and
  `tests/stretch_rt.tcyr`):
  - the downmix identity, locked, to 1e-12 at stretches 0.75 and 1.25 and pitch +3;
    unlocked it is off by more than 0.1;
  - mono, two equal channels (also with silent gaps), a silent channel beside a tone or
    noise, and the louder of two scaled channels across a gap: each the mono stretch, bit
    for bit;
  - the loudest of three channels keeping its level, and the trade-off both ways (452 Hz
    beside 440 Hz: kept unlocked, below half its level locked);
  - ratio 1 across a silent gap, non-finite input, refusals;
  - streaming locked in any blocks equals the locked offline calls; the lock toggled
    mid-stream allocates nothing.
- **The whole-buffer reference** now runs frame by frame, every channel per frame, locked
  or not: 270 comparisons, bit for bit.
- **Mutation:** 38 mutants, 32 caught and 6 equivalent: the peak and region rules' exact
  ties (unchanged since 2.4.0, and now shared by both locks), a zero-magnitude peak in a
  silent frame (it can only turn the phase after a silence by one constant angle), the
  first of equally loud channels as reference, and mono through the locked path.
- **Cost** (`BENCHMARKS.md`, 2.10.0): the default path is within noise of 2.9.5, and the
  lock costs nothing measurable (141.7 ms locked against 141.8 ms for 1 s of stereo).

## Amended in 2.10.1 (the offline options)

- **`dhvani_time_stretch_opts(buf, ratio, window_size, opts)` and
  `dhvani_pitch_shift_ratio_opts(buf, factor, window_size, opts)`** take the vocoder's
  options as one word: `DH_PV_OPT_LOCK` (the channel lock, 2.10.0) and
  `DH_PV_OPT_TRANSIENTS` (attacks kept as played: ADR 009's 2.10.1 section), or-ed. Options
  0 is `*_win` and `DH_PV_OPT_LOCK` is `*_locked_win`, bit for bit; an unknown bit is
  refused.
- **The frame code** gains the transient detector (`dh_pv_rose`, `dh_pv_onset`,
  `dh_pv_transient`), the attack's two estimates (`dh_pv_onset_offset`, the centre of its
  energy; `dh_pv_onset_at`, its onset) and one phase step for every case
  (`dh_pv_phase_step`: a reset, the lock across channels, or each channel alone).
  `dh_pv_synth` and `dh_pv_lock_frame` are gone; with transients off every path is
  2.10.0's, bit for bit.
