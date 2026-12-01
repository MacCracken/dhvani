# ADR 013: MIDI sync is stated in samples on the AudioClock's own timeline

## Status
**Accepted** (2026-12-01, 2.5.1). This is the second item of the 2.5.x "MIDI advanced"
line (`roadmap.md`). rust-old has no sync code, so there is no oracle. The references are
the MIDI 1.0 specification (Timing Clock, Start / Continue / Stop, Song Position Pointer,
MIDI Time Code quarter-frame and full-frame messages), the SMPTE drop-frame rule, and
`DhAudioClock` itself.

## Context

dhvani's transport is `DhAudioClock`, which holds a sample position, a sample rate, one
tempo and a running flag. Its beat position is samples × bpm / (60 × rate). Two kinds of
consumer need MIDI sync:
- **Masters** (shruti driving external gear): send MIDI clock and MTC that match where
  the clock is.
- **Slaves** (dhvani following a sequencer or tape machine): turn received bytes back
  into a tempo and a position.

Both need it sample-accurate, block by block, without allocating.

## Decision

1. **Everything is a sample position on the clock's timeline.** The generators read the
   clock, and never advance it. They list the messages inside the next block as offsets
   into it, refilling caller-owned vecs, so a call allocates nothing.
2. **MIDI clock: tick k is on the first sample whose beat position reaches k / 24.**
   - The tick length is rate × 60 / (bpm × 24) samples. Tick k falls on ceil(k × length),
     with 1e-7 of a sample of tolerance so an exact boundary is not pushed one late.
   - Generating a block is stateless, so any split of the timeline into blocks gives the
     same ticks (checked for blocks of 1 to 4096 frames).
   - Each tick is checked against the clock's own formula: its beat position reaches
     k / 24, and the sample before does not.
   - There are no ticks at a tempo of 0 or below.
3. **Song Position Pointer.** The clock's position in MIDI beats (sixteenth notes, 6
   clocks), floored and held to 0 – 16383. It is written as F2 lsb msb and decoded back.
   `spp_to_samples` gives the sample position a received pointer means.
4. **A byte-level clock follower.** It takes each received byte with the sample it arrived
   at.
   - **Transport:** F8 clock, FA start (song position 0, running), FB continue, FC stop.
   - **Song position:** F2 plus two data bytes. A realtime byte (F8–FF) may sit between
     them, as MIDI allows, and any other status cancels a pending one.
   - **Position:** it advances one clock per F8 while running.
   - **Tempo:** the mean of the last 24 tick intervals, which is one beat. A tempo change
     is exact after a beat of new ticks; jitter averages out (±30 samples of jitter: within
     0.5%).
   - `clockfollow_apply` moves an AudioClock to the received tempo, position and running
     state.
5. **MTC timecodes as packed integers.**
   - The packing is (h << 24) | (m << 16) | (s << 8) | f. The rate codes are those of the
     hours byte: 24, 25, 29.97 drop-frame, 30.
   - **Frames and labels.** Frame counts convert to labels and back. At 29.97 drop-frame
     the labels ;00 and ;01 are skipped at every minute except each tenth (17,982 frames
     per ten minutes), with hand-checked anchors: 1800 → 00:01:00;02, 17,982 →
     00:10:00;00.
   - **Validity.** `mtc_valid` refuses out-of-range fields and dropped labels.
   - **Samples.** Frames convert to samples in integers: frame n starts at
     ceil(n × rate / fps), with 29.97 as 30000/1001. That is exact, with no drift over a
     day.
6. **Quarter frames.**
   - **Timing.** QF q is on the first sample at or after q quarter frames.
   - **Content.** It is piece q mod 8 of the cycle that began at frame (q − piece) / 4. A
     cycle spans two frames from an even frame count, and carries that frame's timecode
     with the rate in piece 7, as the spec lays out.
   - **The follower** assembles pieces 0..7 in order; a piece out of order drops the
     cycle. It reports the timecode and the sender's position when piece 7 went out (the
     frame plus seven quarter frames).
   - **Checked.** Generator → follower recovers every cycle at all four rates, including
     a drop-frame minute boundary, sample for sample.
   - **An equivalent mutant.** Building pieces 4–7 from the frame of their own quarter
     frame rather than the cycle's frame cannot be told apart. The minute and hour
     boundaries fall on even frame counts at every rate, so the two frames of a cycle
     always share those fields.
7. **Full frame:** F0 7F dev 01 01 hr mn sc fr F7, with hr = rate << 5 | hours, written and
   read. A read refuses wrong framing, sub-IDs, data bytes ≥ 0x80 and timecodes not valid
   at their rate.

## Consequences

- **Cost:** a 512-frame block takes about 70 ns for clock ticks and 155 ns for 29.97
  quarter frames. A follower byte is a few compares.
- **The clock's tempo model is global.** An AudioClock's beat position assumes one tempo
  from sample 0 (that is the ported rust-old behaviour), so a tempo change moves every
  beat. The generator follows the clock exactly, which means a tempo change mid-song
  makes the tick grid jump with it. A tempo map in the clock would be a change to
  `src/clock.cyr`, not to sync.
- **Not done, demand-gated:**
  - reverse-play quarter frames (pieces 7..0);
  - MTC cueing / user bits;
  - MIDI 2.0 UMP system messages (2.5.2 covers SysEx framing).
