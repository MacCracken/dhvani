# ADR 010: noise suppression is minimum statistics plus a decision-directed Wiener gain, streamed

## Status
**Accepted** (2026-12-01, 2.4.2). This is the third item of the 2.4.x "Advanced DSP" line
(`roadmap.md`). rust-old has no streaming suppressor, so there is no oracle. This ADR is the
reference that `src/denoise.cyr` and `tests/denoise.tcyr` hold to.

## Context

The 2.0 `noise_reduction` port (`dhvani_noise_reducer_process`) averages a channel's
magnitude spectrum over the **whole buffer** before gating it. It cannot run on a live
stream, and it has no notion of a noise floor that changes. The roadmap asked for a
suppressor that:
- tracks the noise floor online;
- applies a smoothed Wiener-style gain;
- allocates nothing per block;
- reports its latency.

## Decision

1. **STFT with an exact-reconstruction window pair.**
   - The window is the sine window w[n] = sin(πn/N), the square root of periodic Hann, for
     both analysis and synthesis. The hop is N/2.
   - w² is Hann, and Hann sums to exactly 1 at hop N/2, so with every gain at 1 the output
     is the input, delayed, to rounding (5e-15 measured).
   - The default window is 1024 (21 ms at 48 kHz); any power of two from 128 to 16384 is
     accepted.
2. **Latency N − 1, sample-synchronous.** `process(buf)` works in place on blocks of any
   size.
   - Each input sample goes into an N-sample history; every hop a frame runs; the first
     hop of the overlap-added result is final and queues for output.
   - The queue starts with hop − 1 zeros, which is the least that keeps one output sample
     ready per input sample. That makes output sample j the input sample j − (N − 1).
   - `latency_frames()` reports N − 1. Any block split gives the same bits (checked for
     blocks of 1, 7, the hop and 1000).
3. **The noise floor: minimum statistics** (after Martin, 2001), per bin.
   - The frame power is the channel mean of |X|². It is smoothed with α = 0.85 per
     frame, and its minimum is tracked over the last 96 frames: 8 sub-windows of 12, so
     the search costs 8 compares per bin per frame.
   - The minimum of a noisy power is biased low. Over 20 s runs of white noise, at levels
     1 to 0.001 and windows 512 to 2048, it sat 2.99–3.06 dB under the true power
     (σ² · N/2 for the sine window), with a 0.8 dB spread.
   - The estimate is the minimum × 2.0 (+3.01 dB). It then sits within −0.05 to +0.02 dB
     of the truth.
   - The search spans 96 frames: 1.02 s at 48 kHz, 1.11 s at 44.1 kHz with the default
     window.
   - A floor that falls is followed at the smoothing rate (within 3 dB after 0.3 s for a
     12 dB drop). A floor that rises is followed once the old minimum ages out, about one
     search span.
   - **Anything stationary for longer than the search counts as noise.** That includes a
     tone held for seconds, which is attenuated like the noise. Speech and music have
     gaps, and the tests use tone bursts.
4. **The gain: Wiener on the decision-directed a priori SNR** (Ephraim & Malah, 1984).
   - The a priori SNR is ξ = 0.98 · |G·X|²(previous frame) / λ + 0.02 · max(γ − 1, 0),
     where γ = |X|² / λ. It is floored at −30 dB.
   - The gain is G = ξ / (1 + ξ), clamped to [10^(−reduction/20), 1].
   - `set_reduction_db` takes 0–80 dB; 20 dB is the default, and 0 dB is an exact delay.
   - The same gain applies to every channel, from the channel-mean power, so a stereo
     image does not move. The gains are scale-invariant: a channel's level alone does not
     change them.
5. **Bad input (ADR 005's rule).**
   - A non-finite input sample is taken as 0. The output is bit for bit the output for 0
     there.
   - A frame power over 1e30 is held at 1e30, so the smoothed floor cannot become Inf.
   - A non-finite accumulator or output sample becomes 0.
   - A channel-count mismatch is refused untouched.
6. **Real time.** Everything is allocated in `new()`: the window, history, accumulators,
   output queue, spectra rows and per-bin state, plus a warm-up FFT for the twiddle table.
   `process`, the setters and `reset` allocate nothing, which the suite asserts.

## Consequences

- **Measured on white noise** (`tests/denoise.tcyr`):
  - 10 and 20 dB settings take noise alone down 9.96 and 19.92 dB.
  - Tone bursts at about 30 dB SNR keep their level within 0.45 dB, and the gaps come
    down 20 dB.
  - Eleven mutants are each caught.
- **Past about 30 dB the setting stops biting on stationary noise.**
  - A random noise peak (γ of 5–10) gets the decision-directed gain of about 0.1, not the
    floor. Measured: 30 dB set gives 27.6 dB, 40 gives 29.6, 60 gives 29.7.
  - A speech-presence probability (soft-decision gain, or MMSE log-spectral amplitude)
    would push it further. That is a demand-gated follow-up, as is a tonal-noise
    detector for hum.
- **Cost:** a 512-frame stereo block is about 0.48 ms at 44.1 kHz. One second of stereo is
  41 ms, about 4% of one core (`BENCHMARKS.md`, 2.4.2).
- **The 2.0 `noise_reduction` stays** for offline cleanup of a whole buffer, as rust-old
  had it. This module is the live path.

## Amended in 2.6.3 (the 2.6.x close-out sweep)

- **An overflowed frame is not noise evidence.** One f64::MAX sample overflows its frames'
  FFT. Their power was held at the 1e30 cap and fed to the minimum-statistics tracker. The
  smoothed power then took about 400 frames to decay, and once the older minima aged out
  of the 96-frame search, the noise estimate sat near +210 dB. Every bin got the floor gain
  for about 3 s, 17–19.5 dB down at the default setting.
  - A frame with any bin at the cap, or a NaN, now skips the tracker; it still gets a gain
    of about 1.
  - The stream after the spike matches the clean stream's within 0.5 dB.

## Amended in 2.8.2 (a graph node)

`dhvani_denoiser_graph_node(dn)` (ADR 019) wraps the denoiser. Its latency, asked live, is
`latency_frames()` (window − 1), or 0 while `dhvani_denoiser_set_bypass()` has it bypassed,
since that leaves buffers untouched. A compiled plan goes stale when the bypass is toggled.
The node's output is the denoiser's, bit for bit.

## Amended in 2.8.3 (the 2.8.x close-out sweep)

- **Leaving the bypass empties the stream.**
  - The bypass froze the STFT history. Un-bypassed on silence, the denoiser replayed it:
    1,024 non-zero frames at window 1024.
  - On 1 → 0, `set_bypass` now clears the input ring, the overlap-add accumulator, the
    output queue (back to hop − 1 zeros) and the decision-directed memory of the last
    frame's clean power (`dh_dn_clear_stream`).
  - The minimum-statistics tracker is kept: the smoothed power, the sub-window minima,
    the noise estimate and the frame count. The settings are kept too. The estimate
    takes up to about 1 s to learn again, and the noise does not change because the host
    bypassed.
  - `reset()` still clears everything. Setting the state the denoiser already has
    changes nothing, and the clear allocates nothing.
- **Tests:** `tests/denoise.tcyr` +8:
  - exact zeros after un-bypass on silence, mono and stereo;
  - the output equals a twin whose stream was emptied by hand;
  - the estimate kept;
  - 0 → 0 and 1 → 1 changing nothing;
  - 0 bytes.

## Amended in 2.11.6 (the review of 2.11.4)

- **A click is not the noise floor.** The 2.6.3 rule above begins at the 1e30 cap, so it missed
  every spike under about 1e14. One sample of 8,388,608 (a 24-bit integer sample in a float
  stream) had the stream 19.5 dB down for a second; one of 1e14, for the rest of it.
  - The cause is the same: the smoothed power falls 0.7 dB a frame, and 96 frames later the
    minima from before the spike are gone while the spike is still in it.
  - The tracker now counts a bin's power for at most 100 times its smoothed power (or the
    1e-30 floor, after silence), so the smoothed power rises 12 dB a frame at the most. A
    spike lands in two or three frames: 36 dB, whatever its size, which is gone in about 50.
    The limit is relative, so the gains stay scale-invariant.
  - **Measured** on the 2.6.3 test's tone bursts, the worst 0.25 s window against the
    spike-free stream:

    | Spike | 2.11.5 | 2.11.6 |
    |---|---:|---:|
    | one sample, 1e4 | −0.24 dB | −0.17 dB |
    | one sample, 1e6 to 1e14 | −19.5 dB | −0.17 dB |
    | 256 samples, 1e6 to 1e10 | −19.5 dB | −0.16 dB |
    | 2,048 samples or more, 1e6 to 1e10 | −19.5 dB | −19.4 dB |

    A limit of 30 also held 2,048 samples, and 1000 let 256 through at −0.8 dB. A burst of
    several windows is taken for a signal, as it should be.
  - **Unchanged:** noise that is stationary, which never reaches the limit, keeps its estimate
    bit for bit. A rise that lasts is followed long before the 96-frame search is up: a floor
    60 dB higher is learned as fast as before.
  - **The cost:** after digital silence the smoothed power starts from the 1e-30 floor, so the
    noise that follows is learned about a quarter of a second later than it was.
  - **Not covered:** a spike in the stream's first frame, whose power seeds the estimate.
