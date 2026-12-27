# D-midi: midi, voice, midi_routing, midi_v2, translate, mpe, smf, midi_sync, sysex, midi_ci

Base 2.11.4. Probes in `probes/`: sync, edges, more, modes, hang, mds, model, scale.
14 findings: 2 P-1, 5 P-2, 7 P-3.

Severity note: D-1 and -2 are P-1 by the brief's wording (wrong output on valid input).
D-3 hangs and D-6 / -7 kill the process, but only from hostile or enormous arguments,
so they are P-2.

---

## D-1 (P-1) `spp_from_clock` is one sixteenth low on exact boundaries at common tempos
`src/midi_sync.cyr:143-150`

- **Wrong.** It floors `position_beats * 4` with no tolerance. Where the clock sits exactly on a
  sixteenth, f64 rounding of samples / rate x bpm / 60 can give 4.2499999..., and the floor drops a
  whole sixteenth. `clock_ticks_into` has a 1e-7 sample tolerance for exactly this and puts tick 6k on
  that same sample, so the module's two answers for one clock position disagree. A master that sends
  this SPP, then Continue, then the listed ticks, leaves its slave a sixteenth note behind.
- **Smallest input.** 48 kHz, 100 BPM, sample 122400 (= 17 x 7200): expected 17, actual 16.
- **Extent** (k 1..1999, 40..240 BPM): 39 tempos at 44.1 kHz, 16 at 48 kHz and at 96 kHz. All the
  misses are on exact boundaries.
- **Probe** `more 2`:
```
 rate 48000
  bpm 50: 153 first k 17
  bpm 100: 153 first k 17
  bpm 125: 13 first k 67
  bpm 200: 153 first k 17
 rate 44100
  bpm 84: 188 first k 15
  bpm 100: 153 first k 17
  bpm 175: 169 first k 3
```
  `sync` (the generator lists the tick on the sample where SPP reads 270):
```
  first: rate 44100
   bpm 63
   k 271
   sample 2845500
   spp 270
   clock_ticks_into(1 frame) count (tick 6k on this sample) 1
```
- **Repair.** Answer the largest p with `dh_msync_tick_at(6p, len) <= position` (estimate, then step
  as clock_ticks_into does), so SPP and ticks share one grid.
- **Siblings.** clock_ticks_into: tolerant, ok. MTC conversions: integer, ok. spp_to_samples: see 9.

## D-2 (P-1) the clock follower drops zero-length intervals, so clocks stamped alike read a wrong tempo
`src/midi_sync.cyr:226-241` (`if (d > 0)`)

- **Wrong.** The doc and ADR 013 say the tempo is the mean of the last 24 tick intervals, "any sample
  values". Two F8 at the same sample give an interval of 0, which is not counted, while `last_tick`
  moves on, so the mean is taken over too few intervals. A host that stamps MIDI with its block's start
  hits this whenever a tick is shorter than a block. The guard predates 2.7.1; the running sum kept it.
- **Smallest input.** F8 at 0, 1000, 1000 (48 kHz): two intervals, mean 500, 240 BPM. Actual 120.
- **Probe** `sync` (120 BPM clocks, 1000 samples apart, stamped with their block's start):
```
 block 256: 119.680851064
 block 1024: 117.187500000
 block 2048: 58.593750000
 block 4096: 29.296875000
 clocks delivered in pairs: 60.000000000
 0, 1000, 1000 (mean 500 = 240): 120.000000000
```
- **Repair.** Count `d == 0` as an interval (skip only `d < 0`), and have `clockfollow_bpm` answer NaN
  when the sum is 0, as it does before two ticks (a mean of 0 would give Inf).
- **Siblings.** clockfollow_ump goes through the same path. No other follower averages intervals.

## D-3 (P-2) `clock_ticks_into` never returns when position + frames is exactly 2^63
`src/midi_sync.cyr:119-126`

- **Wrong.** `end = pos + frames` wraps to INT64_MIN. In the 2.9.5 over-cap count,
  `while (dh_msync_tick_at(k1, len) >= end) { k1 = k1 - 1; }` cannot end, because `tick_at` saturates at
  INT64_MIN and INT64_MIN >= INT64_MIN. Any other wrap returns 0. The loop came in with the 2.9.5 guard.
- **Smallest input.** Clock at sample 1, 120 BPM, 48 kHz, frames = INT64_MAX. Expected 0, or the ticks up
  to the end of the range.
- **Probe** `more 1`: the third call used over 37 s of CPU and was killed. `hang 1` stopped at the same
  position with 220 s of CPU, at a denormal tempo.
```
position 1, a block of INT64_MAX - 1 frames: 0
position 2, a block of INT64_MAX frames: 0
position 1, a block of INT64_MAX frames: calling
[exit 143]
```
- **Repair.** Before the sum, hold `frames` to `0x7FFFFFFFFFFFFFFF - pos` when pos > 0.
- **Siblings.** mtc_qf_into and mtc_qf_reverse_into check the sum first: ok (read). About 320 other
  position / tempo / rate combinations at a 512-frame block all returned in under 2 ms (`hang 0`).

## D-4 (P-2) a malformed SysEx7 / SysEx8 packet leaves its message open, which then completes with a hole
`src/sysex.cyr:443, 449, 459, 462-463`

- **Wrong.** `rx_packet` returns `DH_SYSEX_ERR_PACKET` and leaves the message in progress on that group
  (and stream) untouched. The next good End returns `DH_SYSEX_DONE` for a message missing the bad
  packet's bytes, with `dropped()` still 0. With a malformed Start, the old message is joined to the new
  one's End, the fault 2.9.5 fixed for the SysEx8 abort. ADR 014 quotes UMP 7.7.1: any UMP on the group
  but a SysEx Continue or real time ends the SysEx7. A type-3 packet with a reserved status does not
  end it here, while a type-5 one does.
- **Smallest input.** `30160102 03040506`, then `30268008 090A0B0C` (a data byte 0x80), then
  `30310D00 0`. Expected: no DONE, the message counted as dropped. Actual: DONE, 7 bytes, a gap after 6.
- **Probe** `edges`:
```
S1: SysEx7 start(1..6), continue with a data byte 0x80, end(13)
 bad continue -204
 end 1
   msg: 1 2 3 4 5 6 13
   dropped 0
S3: a type-3 packet with reserved status 5 between start and end (UMP 7.7.1)
 end 1
S3b: the same with a type-5 packet of reserved status 5
 end -203
S4: SysEx8 start(stream 9, 1..13), continue with byte count 0, end(27)
   msg: 1 2 3 4 5 6 7 8 9 10 11 12 13 27
S5: a malformed new start (data byte 0x80) on a group in progress
 end of the second message 1
   msg: 1 2 3 4 5 6 13
```
  `mds 1`:
```
20000 messages, each with one malformed packet: ERR_PACKET 17724
 messages still reported DONE 12984
 of them short 12984
```
- **Repair.** On every ERR_PACKET path for message type 3, lose the group's SysEx7 (`dh_ump_sysex7_cut`);
  for a SysEx8 packet, lose the message on its (group, stream) (`dh_ump_find` + `dh_ump_lose`). Keep the
  return code.
- **Siblings.** Mixed Data Set: ok, a malformed chunk header makes the next chunk ERR_SEQUENCE and drops
  the set (`mds 1`). MIDI 1.0 receiver: ok, a status byte aborts (`edges` S7).

## D-5 (P-2) a song position received while running puts the clock one MIDI clock early, below 0 at position 0
`src/midi_sync.cyr:290-292`, `331`

- **Wrong.** `clockfollow_apply` uses `clocks - 1` when `running` and `played` are set, meaning "the last
  clock played". An SPP rewrites `clocks` but leaves `played` set, so the new cue is read as a clock
  already played. The apply doc says a cue is "the position the next clock plays".
- **Smallest input.** FA, 25 x F8 (1000 samples apart), F2 00 00, apply. Expected 0, actual -1000. A
  sender should stop before an SPP, but nothing makes it.
- **Probe** `sync`:
```
 clocks: 0
 clock position after F2 00 00 (want 0): -1000
 clock beats: -0.041666667
 mtc_from_samples from there: -1
 after F2 01 00 (cue 6 clocks = 6000): 5000
 its spp: 0
```
- **Repair.** Clear `played` when an SPP completes.
- **Siblings.** Start / continue / stop clear it. clockfollow_ump shares the path.

## D-6 (P-2) the UMP SysEx encoders abort the process past VEC_CAP_MAX words
`src/sysex.cyr:205-227, 233-256, 666-706`

- **Wrong.** 2.9.5 made the midi_sync generators refuse a block of more than VEC_CAP_MAX (2^28) entries,
  "where vec_push aborts". The three encoders push words with no such check. `ump_mds_packets` promises
  sizes up to 65535 x 57316 = 3.76 GB, but the encoder dies at about 0.94 GB.
- **Smallest input.** SysEx7 about 805.3 MB; Mixed Data Set about 939 MB; SysEx8 about 872 MB (by
  arithmetic, not run).
- **Probe** `modes 2` and `modes 3`:
```
mds_packets(940000000) 67159259
vec: capacity overflow
[exit 1]
sysex7_packets(806000000) 134333334
vec: capacity overflow
[exit 1]
```
- **Repair.** Refuse with `DH_SYSEX_ERR_ARG` when packets x words per packet > VEC_CAP_MAX, and have
  `ump_mds_packets` answer -1 there.

## D-7 (P-2) `clip_quantize`: SIGFPE on grid -1, and a negative grid is not the nearest boundary
`src/midi.cyr:739-766`

- **Wrong.** Only grid 0 is refused. The oracle's grid and positions are u64. `(pos + half) / -1` with a
  position of INT64_MIN (add_note stores any) is an i64 division overflow. Any other negative grid rounds
  to the wrong boundary. A position near INT64_MAX wraps negative, which breaks the sort order the clip
  queries search on.
- **Smallest input.** `add_note(INT64_MIN, ...)`, `quantize(-1)`: expected a no-op or refusal.
- **Probe** `modes 1`, `edges`, `more 3`:
```
quantize(-1) of a note at INT64_MIN
... Floating point exception
[exit 136]
 quantize(-480) of 10000 (nearest 10080) 9600
quantize(480) of notes at 100 and INT64_MAX - 15: first 0
  second -9223372036854775200
```
- **Repair.** Treat grid <= 0 as the no-op, and keep a position whose `+ half` would pass INT64_MAX.
- **Siblings.** transpose wraps on a huge semitone count (INT64_MAX sends key 60 to 0, not 127;
  `more 3`); clamping semitones to -127..127 first fixes it.

## D-8 (P-3) `clockfollow_apply` does not move the position while no tempo is known
`src/midi_sync.cyr:320-337`

- **Wrong.** The doc says it applies "the tempo (when one is known), the position and the running state".
  The position update is inside the tempo branch, so after FA and the first F8 the clock starts running
  from wherever it was. A song position cued on a stopped follower is ignored too.
- **Smallest input.** Clock at 1000000 with its own 120 BPM; FA, F8, apply: expected 0.
- **Probe** `sync`:
```
 FA F8 (first clock, song position 0): running 1
 clock position: 1000000
 FC F2 04 00 (cue one beat = 24000 at the clock's 120): position 1000000
```
- **Repair.** Place the position with the clock's own tempo when the follower has none (song position 0
  needs no tempo), or change the doc.

## D-9 (P-3) `spp_to_samples` rounds to nearest while ticks and SPP use the ceiling, and takes a negative position
`src/midi_sync.cyr:173-178`

- **Wrong.** Tick 6p falls on ceil(6p x len). `spp_to_samples(p)` rounds half away from zero, so where it
  rounds down it lands one sample before p begins, and `spp_from_clock` there reads p - 1. The rounding is
  documented; the disagreement is not. Separately, a position below 0 gives a negative sample, the
  result 2.9.5 removed for a negative rate; spp_write and spp_ump hold the position to 0..16383.
- **Smallest input.** (2, 44100, 133.0): 9947, whose SPP is 1. (-5, 48000, 120.0): -30000.
- **Probe** `sync`, `more 2`: at 48 kHz, 60..200 BPM, 23718 of 56259 positions do not come back.
```
spp_to_samples(2, 44100, 133) 9947
 spp_from_clock there 1
spp_to_samples(-5, 48000, 120) -30000
```
- **Repair.** Use `dh_msync_tick_at(6 * pos, len)` with pos held to 0..16383. The pinned
  4973.68 -> 4974 still holds. clockfollow_apply rounds its cue the same way and should follow.

## D-10 (P-3) `ump_sysex7_packets` / `ump_sysex8_packets` answer for sizes the encoders refuse
`src/sysex.cyr:167-177`

- **Wrong.** 2.9.5 made `ump_mds_packets(n)` -1 for a refused n and stopped its overflow near INT64_MAX.
  Its two siblings were left.
- **Probe** `edges`:
```
 sysex7_packets(-1) 1
 sysex8_packets(-1) 1
 mds_packets(-1) -1
 sysex7_encode_into(n = -1) -206
 sysex7_packets(INT64_MAX) -1537228672809129300
 sysex8_packets(INT64_MAX) -709490156681136599
```
- **Repair.** -1 for n < 0, and for n past the encoder's cap (see 6).

## D-11 (P-3) clip queries wrap when a note's end passes the i64 range
`src/midi.cyr:502, 582` (also `550, 692`)

- **Wrong.** `position + duration` wraps, so a note given a very long duration (INT64_MAX as "until
  stopped") is never active unless it starts at 0. In 2.9.5 `from_clip` began refusing such a note; the
  queries and `merge` still wrap. The oracle's u64 sum is right for this value.
- **Probe** `edges`:
```
 note at 1, duration INT64_MAX: notes_at(100) 0
  events_in_range(100, 200) 0
  merge into a 48000 clip: duration 48000
 note at 0, duration INT64_MAX: notes_at(100) 1
```
- **Repair.** Compare as `frame - p < duration` (and `start - p < duration`), and saturate the end in
  merge.

## D-12 (P-3) the MIDI route stores a Fixed velocity outside the oracle's u8
`src/midi_routing.cyr:54, 83, 145`

- **Wrong.** 2.7.2 held the route's note bounds because "the oracle's u8 cannot hold one". The
  `Fixed(u8)` payload in the same struct is still stored as given and written into every routed event.
- **Probe** `edges`:
```
 Fixed(-5): stored -5
  routed velocity -5
 Fixed(300): routed velocity 300
  from_clip of a clip holding it 0
```
- **Downstream.** `from_clip` then refuses the whole clip. By reading, mpe_rx_event answers ERR_MESSAGE.
- **Repair.** Hold the payload to 0..127 (or 0..255 for strict parity) in new, set_velocity_curve and
  curve_apply.

## D-13 (P-3) `voice_manager_new` with a negative count reports a negative capacity
`src/voice.cyr:155-167, 356`

- **Probe** `edges`: `new(-5): capacity -5`, `slots 0`. The doc says capacity is the number of slots, and
  the oracle's usize cannot be negative.
- **Repair.** Store `vec_len(voices)`, or hold the count at 0.

## D-14 (P-3) three SMF builder docs omit `DH_SMF_ERR_LIMIT`
`src/smf.cyr:788-789, 805-808, 834-835`

- **Wrong.** add_channel says "DH_SMF_OK or DH_SMF_ERR_ARG", add_sysex the same, add_meta "OK, ERR_ARG or
  ERR_META". All three pass through `dh_smf_slot_ok`, which returns ERR_LIMIT at the event cap.
- **Probe** `more 3` (the event count set to the cap): each returned `-109`.
- **Repair.** Name the code in the three comments (add_tempo states no return codes at all).

---

## Checked and sound

- **2.7.1 follower sum:** 300,000 random events (zero, negative and huge steps, transport, resets): the
  running sum and count equal a naive 24-entry window every time (`model 1`).
- **2.7.1 MPE Reset All Controllers:** 14,042 of them in 200,000 random messages with zone and profile
  changes, 24 voices: every bend, pressure and brightness equals an independent model (`model 1`).
- **2.7.2 route bounds and CC 74 NaN:** read; both bounds are held to 0..127 with min <= max, and a NaN
  leaves the brightness as it was.
- **Per-message allocation:** 0 bytes over 100,000 random `mpe_rx_short` calls (`model 1`). Voice,
  sysex, sync and MIDI-CI message paths by reading.
- **SMF parsers:** 20,000 mutants (1 to 6 random bytes, a quarter also cut short) through check, parse,
  lenient, write, to_clip, merge into itself, quantize, transpose, from_clip, write: 0 violations
  (`model 3`).
- **SMF time is linear.** CPU time for to_clip with 160 k / 320 k / 640 k / 1.28 M notes over 8 k to 64 k
  tracks: 186 / 370 / 804 / 1666 ms. from_clip: 230 / 469 / 944 / 2004 ms. Tempo map with one change per
  track: 7 / 14 / 28 / 61 ms (`scale`). 800,000 alien chunks parse in 161 ms (`model 2`).
- **MIDI-CI reader:** every length is checked against n before a read, and list accessors are bounded by
  counts from a message that read whole (read).
- **translate:** the up-scaler follows the min-center-max algorithm ADR 005 names (read).
- **voice:** stealing ties, note_off, tick_age and reset match `rust-old/src/midi/voice.rs` (read).
- **MIDI-CI NAKs:** a broadcast with a reserved version bit, and a NAK that is itself malformed, are both
  NAKed. M2-101-UM v1.2 5.3, 5.4 and 5.11 (read from the AMEI PDF) ask for the first, and the parts I
  read forbid neither.

## Suspicions not proven

Behaviour shown by a probe where one is named, but not clearly a defect:
- **The Hard velocity curve routes velocities 1..11 to 0** (`edges`). Through mpe_rx_event such a note-on
  is a note-off, so soft notes vanish; back from MIDI 2.0 the same event is 1. The oracle does the same,
  and the module states the parity, but ADR 005 fixed this class for translate. A decision, not a bug.
- **MPE Profile ended by an upper zone:** what is left of the lower zone keeps a manager range of 48
  (`edges`), where set_zone on the lower zone gives 2. The doc's "an MPE 1.x zone, with its ranges" reads
  either way.
- **CcMapping** stores a NaN bound, so map_value answers NaN for good (`edges`); documented as "stored as
  given".
- **Quietest stealing with a NaN envelope level** in slot 0 always steals slot 0 (`more 3`); the comment
  records it as the oracle's rule.
- **voice_manager_new with a huge count** should run alloc out and store through null. Not run, since it
  would touch 8 GB.
- **The tick generator's 1e-7 sample tolerance** falls below f64 resolution past about 2^30 samples (6 h
  at 48 kHz), so an exact boundary could come one sample late there. Not measured.

## Not covered

- midi_v2 (51 accessors and initialisers) was read only; it has no arithmetic.
- No fuzz of the MIDI-CI reader, MTC cue reader or MTC generators here; I relied on reading and did not
  repeat the 2.9.5 sweep's runs.
- MPE rules were checked against ADR 015, not against RP-053 or M2-120 themselves.
