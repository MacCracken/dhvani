# ADR 013: MIDI sync is stated in samples on the AudioClock's own timeline

## Status
**Accepted** (2026-12-01, 2.5.1). This is the second item of the 2.5.x "MIDI advanced"
line (`roadmap.md`). rust-old has no sync code, so there is no oracle. The references are
the MIDI 1.0 specification (Timing Clock, Start / Continue / Stop, Song Position Pointer,
MIDI Time Code quarter-frame and full-frame messages), the SMPTE drop-frame rule, and
`DhAudioClock` itself. Amended in 2.6.3 (the close-out sweep), 2.9.1 (reverse-play
quarter frames, MTC user bits and cueing), 2.9.2 (the system messages as UMP), 2.9.5
(the 2.9.x close-out sweep), and 2.11.5 and 2.11.7 (the review of 2.11.4).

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
  - reverse-play quarter frames (pieces 7..0); *done in 2.9.1, see below;*
  - MTC cueing / user bits; *done in 2.9.1;*
  - MIDI 2.0 UMP system messages (2.5.2 covers SysEx framing); *done in 2.9.2.*

## Amended in 2.6.3 (the 2.6.x close-out sweep)

- **The clock follower starts on the first clock after start or continue,** as MIDI 1.0
  has a receiver do.
  - **Running:** FA / FB arm it. `is_running` becomes 1 at that clock, so a slave
    applied in between waits at the cue.
  - **Position:** `clocks()` is unchanged, the position the next clock plays. But
    `apply()` now places a running slave at the master's position at the last clock
    (clocks − 1), and a stopped or armed one at the cue (clocks). It placed a running
    slave one clock ahead, 1000 samples at 120 BPM and 48 kHz.
- **Start, continue and stop break the tempo's interval chain,** so the time across a
  pause is not an interval. A 10 s pause read 5.7 BPM for a beat.
- **Negative timestamps give a tempo.** A flag replaces the −1 "no tick yet"
  sentinel.
- **The tick generator refuses what used to loop forever:** a clock rate below 1, and
  a tick shorter than one sample. So a call gives at most one tick a sample.
- **MTC bounds and error returns:**
  - `mtc_qf_into` and `mtc_count_from_samples` refuse sample positions past 2^45 (1.45
    years at 768 kHz), where the arithmetic overflowed and the walk never ended.
  - `mtc_count_to_samples` refuses a count that would overflow.
  - `mtc_from_samples` returns −1 on bad arguments; it returned 0, a valid timecode.
  - `mtc_follow_position_samples` returns −1 for a rate below 1.
- **Dead state removed:** the MTC follower's piece mask (always complete at piece 7)
  and its unread arrival sample.

## Amended in 2.9.1 (MIDI 1.0 gaps)

The first two items "Not done" listed are done: reverse-play quarter frames, and MTC user
bits and cueing. The MMA's MTC text was not reachable; the references are published
copies of it, each named below, cross-checked against one another.

### Reverse-play quarter frames

- **What the references say:**
  - "When MTC is running in reverse …, these are sent in the opposite order, ie, the
    Hours High Nibble is sent first and the Frames Low Nibble is last", and "The arrival
    of the 0xF1 0x0n and 0xF1 0x4n messages always denote where SMPTE Frames actually
    occur in realtime" (the MTC page of the Teragon / Glatt MIDI technical notes);
  - "If the MIDI data stream is being rewound, the piece numbers count backward. Again,
    piece 0 is transmitted at the coded moment" (Wikipedia, "MIDI timecode");
  - a transport rocked by hand turns the order with the tape (Teragon, "Cue Mode").
- **Reverse play walks the forward grid down.** QF q is on the greatest sample at or
  before q quarter frames, the first one reverse play reaches: the forward rule mirrored, and carries the byte it carries in forward
  play. That satisfies every statement above at once:
  - a cycle's pieces go out 7..0;
  - piece 0 is on the frame its cycle codes, the coded moment;
  - pieces 0 and 4 are on frame starts.
- **`mtc_qf_reverse_into(start, frames, sample_rate, rate, offsets, bytes)`.** Block offset
  i plays sample start − i. Samples below 0 hold no quarter frame. Like the forward form
  it is stateless, so any split of a reverse run into blocks gives the same messages.
- **The follower takes either direction:**
  - pieces 0..7 complete a forward timecode, and 7..0 a reverse one;
  - a piece 0 that does not complete a reverse cycle starts a forward one, and a piece 7
    that does not complete a forward one starts a reverse one;
  - any other piece out of order drops the cycle;
  - a byte outside 0..127 is not a quarter frame's data: it changes nothing (2.9.5).
  - At a turn the quarter frame on the turning point can go out twice, once each way. A
    cycle cut by a turn gives nothing, since neither direction's eight pieces arrive in
    order.
- **`mtc_follow_direction`** reports the last timecode's direction. In reverse,
  `mtc_follow_position_samples` is the sample piece 0 went out on: the frame's first
  sample, or the one before when the frame starts between samples. Forward is unchanged:
  the frame plus seven quarter frames.
- **Checked:**
  - against a model that finds each QF's sample from the ceiling and an exactness test,
    at every rate, at 48 kHz, 44.1 kHz and 96 Hz (several QFs a sample);
  - generator → follower in reverse at every rate, across a 29.97 DF minute and down to
    sample 0;
  - a transport rocking at random, 400 legs per rate. Every timecode the follower
    completes holds its direction's rule, and both directions complete.

### MTC user bits

- **`F0 7F dev 01 02 u1 .. u9 F7`.** u1..u8 carry SMPTE binary groups 1..8, one per low
  nibble, and u9 = `000000ji` the two binary group flag bits. The source is the MIDI
  spec's text as two published copies give it.
- **`mtc_user_bits_write(p, bits, flags, device)` / `_read(p, n)`.** `bits` is the spec's
  "aaaabbbb ccccdddd eeeeffff gggghhhh" read as one 32-bit integer, so u1 is the top
  nibble. `flags` is 0..3, and a read returns `(flags << 32) | bits`.
- **The reader refuses bits set where the spec writes 0:** above u1..u8's low nibbles, or
  above u9's low two bits.

### MTC cueing

- **The layouts,** from the copies of the spec text and MIDI.org's universal SysEx table:
  - **Set-up (non-real-time):** `F0 7E dev 04 type hr mn sc fr ff sl sm [info] F7`.
  - **Real-time:** `F0 7F dev 05 type sl sm [info] F7`. It has no time, since it takes
    effect on receipt, and no deletes: 03, 04, 09, 0A and 0D are reserved there.
- **The fields:**
  - `hr mn sc fr` is a full-frame time, with `hr = rate << 5 | hours`. `ff` is hundredths
    of a frame, 0..99.
  - `sl sm` is the 14-bit event number, LSB first. For the Special type (00) it names the
    action: time code offset 0, enable event list 1, disable 2, clear 3, system stop 4,
    event list request 5. Events 6..16383 are reserved there: the writers refuse them,
    and the readers read them as sent, time unchecked, for a caller to ignore (2.9.5).
  - **Additional information** goes only with types 07, 08, 0C and 0E: MIDI data, or ASCII
    for an event name, each byte as two nibbles, the low one first.
- **The Specials' time.** Corrected in 2.9.5. Teragon's copy says the first five Specials
  ignore the time field, but the Time Code Offset's time is the offset itself, and the
  midi-msg crate (citing MMA0001) gives it a time code too. Only Enable, Disable and
  Clear Event List and System Stop (01..04) ignore it.
  - **A time code** (every other type, and the Event List Request): the writer and reader
    both need it valid at its rate, with a fraction 0..99.
  - **A duration** (the Time Code Offset): both need its fields in range, with a fraction
    0..99, but not a frame label: at 29.97 DF, 00:01:00;00 is a valid one-minute offset
    though not a frame. 2.9.1's reader took any offset, 31:127:127:127.127 included.
  - **Ignored:** the reader reads it as sent; the writer still asks for fields in range,
    so write 0 there.
- **`mtc_cue_write`, `mtc_cue_rt_write` and `mtc_cue_read`** (into a `DhMtcCue` from
  `mtc_cue_new`, whose information is a vec refilled by each read). A refused read leaves
  the cue as it was.
- **`mtc_cue_to_samples(tc, fraction, sample_rate, rate)`** is a cue's first sample,
  ceil((100 n + fraction) × sample_rate / (100 fps)) in integers. With fraction 0 it is
  `mtc_to_samples` (at every sample rate either takes since 2.9.5; before, it refused
  results that fit above about 35.6 MHz).
- **No event list is kept.** A slave's list of cues, and acting on them, belong to the
  consumer, a DAW's transport. dhvani reads and writes the messages and gives the sample.

### Checked, and the cost

- **+130 assertions** (`tests/midi_sync.tcyr`): `reverse_quarter_frames_2_9_1`,
  `user_bits_2_9_1` and `cueing_2_9_1`.
- **Mutation:** part of 2.9.1's 87 mutants, all caught but two equivalents. The one here is
  `qf_reverse_into`'s check for a block of 0 or fewer frames: the walk lists nothing for
  one anyway. It is kept as the stated contract, as in the forward form.
- **Cost** (`BENCHMARKS.md`, 2.9.1): a 512-frame reverse block at 29.97 takes 118 ns,
  against 162 ns forward.

### Fixed

- **`mtc_full_frame_write` refuses a device outside 0..127.** It masked the device to 7
  bits, so a device of 0x80 addressed device 0. The new writers refuse it too.

## Amended in 2.9.2 (UMP system messages)

The last item "Not done" listed is done: the system messages as MIDI 2.0 Universal MIDI
Packets, so `midi_sync` speaks UMP as well as bytes.

- **Reference:** the UMP and MIDI 2.0 Protocol specification, M2-104-UM v1.1.1 (the AMEI
  copy, read from the PDF).
  - §7.6: "The same messages in the UMP Format are formatted to fit in a single 32-bit
    UMP. Messages shorter than 3 bytes in the MIDI 1.0 Protocol have unused bytes in the
    UMP. These unused bytes are Reserved, shall be set to zero, and shall not be used
    because they might be defined by MMA/AMEI in future revisions."
  - Its Table 17 lists the messages and reserves F0, F4, F5, F7, F9 and FD. SPP keeps "LSB
    before MSB, as in the MIDI 1.0 Protocol".
  - §7.6.1: "System Common and System Real Time may be sent to any Group. A Device selects
    which Timing Clock(s) it is using from Timing Clocks received on different Groups."
  - §7.7: SysEx goes as SysEx7, "discarding the 0xF0 and 0xF7 bytes".
- **One word a message:** message type 1, group, status, then the MIDI 1.0 data bytes.
  - `dhvani_ump_system_word(group, status, d1, d2)` writes the ten messages: quarter
    frame, SPP, song select, tune request, clock, start, continue, stop, active sensing
    and reset. It refuses a reserved status, a data byte past 127, and a byte the message
    does not use that is not 0, since the sender sets those to zero.
  - `dhvani_ump_system_read(w)` reads one. It **ignores the bytes a message does not use**:
    the spec reserves them for future revisions, so a later use must not make the
    message unreadable. A byte the message does use, past 127, is not MIDI 1.0 data, and
    is refused.
  - `dhvani_midisync_spp_ump(group, pos)` holds the position to 0..16383, as `spp_write`
    does.
- **`dhvani_mtc_qf_to_ump(group, bytes)`** turns the data bytes either quarter-frame
  generator listed into words, in place, so the offsets go with words. It allocates
  nothing, and changes nothing when it refuses.
- **The followers take a group** (§7.6.1): `dhvani_clockfollow_ump(f, w, group, at)` and
  `dhvani_mtc_follow_ump(f, w, group, at)`.
  - Words on other groups, of other message types, or malformed ones change nothing.
  - **A UMP message goes through the byte path as the bytes it carries,** so one
    follower has one behaviour on both transports. An SPP arrives whole in one packet.
- **The SysEx MTC messages travel as UMP SysEx7,** through `sysex.cyr`:
  - To send one, write it, then encode its payload: `ump_sysex7_encode_into(group, p + 1,
    n - 2, out)`.
  - To read one, use the readers' payload forms, `mtc_full_frame_read_payload`,
    `mtc_user_bits_read_payload` and `mtc_cue_read_payload`, which take the bytes between
    F0 and F7. Both of `sysex.cyr`'s assemblers give exactly that, from a MIDI 1.0 byte
    stream as from UMP, so before 2.9.2 neither one's output could be read directly.
  - The framed readers check the framing and hand the payload over: one decoding path.
- **`midi_sync` names the message type itself** (`DH_MSYNC_UMP_SYSTEM`, equal to
  `midi_v2`'s `DH_UMP_SYSTEM_COMMON`), since `midi_v2` comes later in the bundle.
- **Not done, demand-gated:**
  - JR Timestamps (UMP utility messages), which time a word to within 32 µs on a UMP
    transport. The generators give sample offsets, which a block-based consumer uses
    directly.
  - Flex Data's tempo and time-signature messages (message type D).
- **Checked:**
  - +76 assertions (`ump_system_2_9_2`);
  - twin followers, one fed bytes and one UMP words, equal after every event. The UMP
    followers also see other groups' clocks and quarter frames, channel-voice words, and
    other system messages on their own group, and ignore them;
  - every song position against `spp_write`;
  - the SysEx MTC messages read from both assemblers' payloads;
  - 46 mutants, all caught. The followers' group-range check and the framed readers'
    data-byte check were redundant and are gone.
- **Cost** (`BENCHMARKS.md`, 2.9.2): a UMP clock word takes 55 ns through the follower,
  against 39 ns for the byte, and a 512-frame block's quarter frames as words 195 ns,
  against 162 ns as bytes. No existing path changed.

## Amended in 2.9.5 (the 2.9.x close-out sweep)

- **The MTC functions take sample rates of 1..768,000** (`DH_MSYNC_MAX_RATE`, buffer.cyr's
  `DH_MAX_SAMPLE_RATE`, named here since buffer.cyr comes later in the bundle). Up to it every
  product stays inside i64. Past it, some wrapped:
  - the overflow check in `mtc_count_to_samples` and `mtc_to_samples` overflowed its own
    divisor: at a rate of 2^62 it divided by zero (SIGFPE), and at 2^62 + 1 it passed a
    wrong value;
  - `mtc_follow_position_samples` came out negative above about 8.9e8 Hz at 29.97;
  - `mtc_cue_to_samples` checked an intermediate product rather than its result, so it
    refused answers that fit above about 35.6 MHz. Under the ceiling no product passes
    2^59, and that check is gone.

  `spp_to_samples` refuses the same rates, with 0 as for a tempo ≤ 0; a result past i64
  at a tiny tempo still saturates. The clock follower and the clock tick generator are
  f64 throughout, and nothing there wraps.
- **The MTC follower refuses a byte outside 0..127.** It masked the byte into a piece, so
  an EOX (F7) after pieces 0..6 completed a timecode (01:02:03:04 read as 17:02:03:04),
  and a clock (F8) started a reverse cycle. The UMP path already refused them; one
  behaviour on both transports again.
- **The cue messages' time and events** (see "The Specials' time" and "The fields" above).
- **No generator lists more messages than a vec holds.** The quarter-frame generators, both
  directions, and the clock tick generator count a block's messages before they push any,
  and refuse a block of more than `VEC_CAP_MAX` (2^28), where `vec_push` aborts: at a
  rate of 1 Hz and 30 fps that is about 2.3 M frames.
- **Docs:** the reverse grid's "first sample at or before" now says the greatest such
  sample, the first one reverse play reaches; the allocation sentence names the
  constructors and the cue's information vec.
- **Checked by the sweep and found sound:**
  - both generators against an exact model at 4 frame rates and 7 sample rates, from
    starts near 2^45, with several quarter frames a sample;
  - the day wrap both ways;
  - the follower at every turn: no completion mixes two cycles without a jump;
  - 20,000 cue round trips; the framed and payload readers agreeing on 60,000 mutated
    messages;
  - 200,000 UMP words, and a UMP follower twinned with a byte follower over 50,000;
  - 0 bytes allocated over 5,000 warmed rounds of every 2.9.1 / 2.9.2 entry point.

## Amended in 2.11.5 (the review of 2.11.4)

- **`spp_from_clock` answers on the tick grid.** It floored samples / rate × bpm / 15, whose
  rounding put an exact boundary one sixteenth low at some tempos: sixteenth 17 at 100 BPM and
  48 kHz (sample 122,400) read 16, as did 153 of the first 1,999 there. A sixteenth p now
  begins on the sample `clock_ticks_into` gives tick 6p, so a master's song position and the
  clocks after it agree.
- **The follower counts intervals of 0.** Clocks stamped with one sample, which a host that
  stamps by block gives whenever a clock is shorter than its block, were left out of the mean:
  120 BPM in 2,048-frame blocks read 58.6. They count now, so the error is the stamps' own,
  under one block in 24 clocks. The tempo is NaN while every interval held is 0. A clock
  stamped before the last one is still no interval.

## Amended in 2.11.7 (the review of 2.11.4)

- **`spp_to_samples` answers on the tick grid too,** with the sample `clock_ticks_into` gives tick 6p.
  It gave the nearest sample, which is one early wherever it rounds down: 23,718 of 56,259
  positions read back one sixteenth low. Every position now comes back, and an answer is 0 or 1
  sample later than it was. The position is held to 0 .. 16383, a 14-bit value.
- **A song position received while running is a new cue.** The follower kept that it had played a
  clock, and `clockfollow_apply` counts from the last one played, so a position of 0 put the clock
  at sample −1,000. The next clock plays the cue.
- **`clockfollow_apply` places the clock before it knows a tempo.** It left the position alone until
  two clocks had come. It uses the clock's own tempo until then, and without one only position 0
  can be placed.
- **The timeline ends at sample 2^62** (`DH_MSYNC_END`). A block that reached past 2^63 wrapped, and
  one that ended exactly there never returned from `clock_ticks_into`. A block past the end holds
  the ticks before it.
