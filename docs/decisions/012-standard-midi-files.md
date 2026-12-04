# ADR 012: Standard MIDI Files are read strictly, written canonically, and timed through a merged tempo map

## Status
**Accepted** (2026-12-01, 2.5.0). This is the first item of the 2.5.x "MIDI advanced" line
(`roadmap.md`). rust-old has no SMF code, so there is no oracle. The reference is the
MMA's "Standard MIDI Files 1.0" specification, which `src/smf.cyr` and `tests/smf.tcyr`
hold to. Amended in 2.6.3 (the close-out sweep), 2.9.0 (lenient reading, per-track
tempo maps, a clip with bend, pressure and program changes) and 2.9.5 (the 2.9.x
close-out sweep).

## Context

dhvani's MIDI model (`src/midi.cyr`) works in sample frames: a `DhMidiClip` holds notes
with frame positions and durations, plus control changes. A Standard MIDI File (SMF)
works in ticks, timed by a tempo map. shruti, the DAW, needs to import and export them,
and dhvani's MIDI routing needs clips from them.

A MIDI file is untrusted input. dhvani reads memory without bounds checks, so the reader
itself has to make every out-of-range access impossible.

## Decision

1. **Bytes in, bytes out; the file system is the caller's.**
   - `dhvani_smf_parse(str)` / `_parse_bytes(p, n)` read a buffer, and
     `dhvani_smf_check(str)` / `_check_bytes` return the reason for a refusal.
   - `dhvani_smf_write(smf)` returns a `Str`. That matches the audio path, where file I/O
     is out of scope (shravan / tarang).
2. **A strict reader, bounded at every step.**
   - **Bounds.** Every byte, VLQ (at most 4 bytes) and chunk length is checked against
     the bytes left before it is read, and a track is read only inside its chunk.
   - **One code per fault.** A fault refuses the whole file with one `DH_SMF_ERR_*`
     code: header, format, division, truncated, VLQ, status, data, meta, limit.
   - **Strict:**
     - a data byte with no running status;
     - running status after a meta or sysex (the spec says those cancel it);
     - a system-common or real-time status byte (F1–F6, F8–FE, not allowed in a file);
     - a data byte ≥ 0x80;
     - a known meta at a length other than the spec's (tempo 3, end of track 0, time
       signature 4, …);
     - a tempo of 0;
     - more than 2^22 events or 2^40 ticks. Since 2.9.5 the events are counted as
       `write()` emits them, one end of track per track whether the file has it or not.
   - **Tolerant where the spec says to ignore, or real files commonly differ:**
     - a header longer than 6 (the extra bytes are skipped);
     - unknown chunks (skipped);
     - bytes after the declared tracks;
     - bytes after an end-of-track meta;
     - a track with no end of track (it ends at its chunk end).
   - **Copied payloads.** A parsed file owns copies of its meta and sysex payloads, so it
     never points into the caller's bytes.
   - **Proof:**
     - every strict prefix of a valid file is refused as truncated, which would fail if
       the reader looked past its length;
     - a message cut by its own chunk end is refused even with valid bytes after the
       chunk;
     - 3,000 random mutants never crash, and `check` and `parse` agree on every one.
3. **A canonical writer.**
   - **Running status.** The writer uses running status and repeats the status after a
     meta or sysex, as the reader requires.
   - **One end of track per track,** at the track's last tick, or at a later end-of-track
     tick the caller added.
   - **One allocation.** It computes the exact size first and allocates the output once.
   - **Checked.** `write(parse(x))` is `x` for a canonical file, byte for byte, and a
     fixed point for any file that parses. The fixed point was checked on every parsing
     mutant.
   - **The builder** (`dhvani_smf_new`, `_new_smpte`, `add_track`, `add_channel`,
     `add_meta`, `add_tempo`, `add_sysex`) validates as the reader does. It keeps each
     track in tick order, with events at equal ticks in the order added.
4. **One tempo map from every track.**
   - It is made of every tempo meta (FF 51) in every track, in tick order, starting from
     500,000 µs per quarter note (120 BPM). A later track's tempo at the same tick
     replaces an earlier one.
   - The spec puts a format-1 tempo map in the first track, but real files scatter tempo
     events, and merging them gives the same answer for a conforming file.
   - Format 2 (independent sequences) shares that one map, a documented limitation.
     (2.9.0: each format-2 track has its own map; see the amendment.)
   - Ticks convert to seconds (`tick_to_seconds`) and to frames at a sample rate
     (`tick_to_frame`, rounded half away from zero). `frame_to_tick` is the inverse.
   - An SMPTE division means fps × ticks-per-frame ticks per second, with 29 meaning
     30000/1001.
5. **Clips.**
   - **`to_clip(sample_rate, name)`** keeps notes and control changes, the two kinds a
     `DhMidiClip` holds.
     - A note-on at velocity 0 is a note-off.
     - Overlapping notes on one channel and key pair first in, first out.
     - A note left open ends with its track.
     - Positions come from the tempo map across all tracks.
     - Pitch bend, pressure, program change, meta and sysex events are not carried into
       the clip, which has no slot for them; they remain readable in the parsed file.
       (2.9.0: the clip keeps pitch bend, pressure and program change; see the
       amendment.)
   - **`from_clip(clip, sample_rate, ppq, us_per_quarter)`** writes format 0 at one tempo.
     - Each note becomes a note-on and a note-off (0x80, velocity 64), with the offs before
       the ons at a shared tick, so back-to-back notes on one key survive.
     - Frames land on the tick grid. A clip on that grid survives clip → SMF → bytes →
       SMF → clip exactly, except overlapping notes on one channel and key, which pair
       first in, first out (see the 2.9.5 amendment).

## Consequences

- **Cost:** parsing or writing a 10,000-event file takes about 0.8 ms (`BENCHMARKS.md`,
  2.5.0). It is not a real-time path: the reader and writer allocate their results.
- **Not done, demand-gated** (2.5.1 is sync, SysEx framing 2.5.2, MPE 2.5.3). All three
  were done in 2.9.0 (the amendment below):
  - a lenient reading mode that salvages broken files;
  - per-track tempo maps for format 2;
  - keeping pitch bend, pressure and program changes in a clip (needs a richer clip
    model).

## Amended in 2.6.3 (the 2.6.x close-out sweep)

- **The reader refuses a meta type of 0x80 or more** (`DH_SMF_ERR_META`). SMF 1.0 has
  the type byte always below 128, and the builder already refused it, so the two now
  agree.
- **The writer refuses a gap of 2^28 ticks or more between two events of a track.** A
  delta that large needs a 5-byte VLQ, which this reader and the spec refuse. Ticks
  themselves may still reach `DH_SMF_MAX_TICK`; `write()` returns 0 instead of an
  unreadable file.
- **Builder caps match the file.**
  - Each track keeps one event slot for the end of track the writer adds, so a file
    built to `DH_SMF_MAX_EVENTS` re-reads.
  - `add_track` stops at 65535, the header's 16-bit count.
- **`from_clip`:**
  - **Order at a shared tick:** note-offs of earlier notes, then the note-ons, then the
    note-offs of notes that rounded to 0 ticks, then the control changes. A zero-length
    note's off came before its own on, so it stuck until the next off on that key.
  - **Duration:** the clip's duration is written as the track's end of track, so a grid
    clip's duration round-trips.
  - **Failure:** a tick past `DH_SMF_MAX_TICK`, or more than `DH_SMF_MAX_EVENTS` events,
    makes it return 0. It used to drop the event silently. (2.9.5 adds a field out of
    range and a negative position or duration.)
  - **Speed:** the events are placed by one sort on (tick, pass order), which gives the
    same order the per-event insert did. 20,000 notes take milliseconds; they took about
    11 s.
- **`to_clip` keeps open notes in per-key lists.** Notes left open close at the track's
  end in opening order, as before. 20,000 note-ons that never close took about 8 s, and
  now take milliseconds.
- **Tempo lookups are binary searches over prefix sums.** `tempo_at`,
  `tick_to_seconds` and `frame_to_tick` were walks over every tempo change. The sums
  are accumulated in the walk's own order, so every result is the walk's, bit for bit
  (checked against a copy of the old walk on random tempo maps).
- **The sample rate is checked.** `tick_to_frame` and `frame_to_tick` return
  `DH_SMF_ERR_ARG` for a rate below 1, and `to_clip` returns 0.

## Amended in 2.9.0 (SMF extras)

The three items that "Not done" above listed are done: a lenient reading mode, per-track
tempo maps for format 2, and a clip that keeps pitch bend, pressure and program changes.
Building them turned up two more changes, to the reader's meta rule and the clip's order.

### A lenient reader that salvages broken files

`dhvani_smf_parse_lenient(str)` / `_parse_lenient_bytes(p, n)` and
`dhvani_smf_check_lenient(str)` / `_check_lenient_bytes(p, n)`.

- **References.** The SMF 1.0 text (the IMA text as Back republished it in 1999), and two
  readers' sources (read, not run):
  - midly 0.5.3 (Rust, master 0f652b5). Without its `strict` feature it is the model
    here: a fault inside a track ends that track and keeps the events before it.
  - mido (Python, main d261ee4). Its `clip=True` option is the model for data bytes
    over 127.
- **A file the strict reader accepts reads exactly as strict reads it, with no repairs.**
  Lenient reading tries the strict parse first, which is all a valid file costs. So a
  valid file never changes under it: bytes after the declared tracks stay ignored, even
  another MTrk chunk. For a broken file, what the strict attempt built before the fault
  is left to the allocator.
- **A file it refuses is salvaged:**
  - **Format.** A format past 2 reads as format 1, as the spec allows ("may still read
    other MTrk chunks it finds … as format 1 or 2"). So does format 0 with several
    tracks.
  - **Tracks.** Every MTrk chunk to the end of the bytes is read, however many the header
    declares, up to the 65,535 a header can count, so the result can be written.
  - **Chunk length.** An MTrk chunk whose length runs past the end is the rest of the
    bytes. An alien chunk past the end just ends the walk.
  - **A track ends at an event it cannot read,** and keeps the events before it. That
    covers:
    - an event cut short;
    - a VLQ over 4 bytes;
    - a data byte with no status ever set;
    - the undefined F4 / F5;
    - a tick past `DH_SMF_MAX_TICK`.
  - **Running status carries over a meta, sysex or system-common event.** The spec says
    those cancel it. mido keeps it across metas, and real files rely on it.
  - **A data byte ≥ 0x80 in a channel message reads as 127**, as mido's `clip` does.
    - It is consumed as data, so the stream stays aligned.
    - The commonest cause is a writer that computed a value past 127, which "as loud or
      as high as it goes" reads truest. Masking would turn velocity 200 into 72; dropping
      the event would lose a note, or hang one if it was a note-off.
  - **A system message in a track is dropped with its MIDI 1.0 data bytes**: F1 and F3
    one, F2 two, F6 and F8 – FE none. System common cancels running status; real time
    does not.
  - **A meta the reader refuses is dropped, and the track goes on:**
    - a known type shorter than its defined length;
    - a tempo of 0;
    - a type of 0x80 or more.
- **What still refuses** is where nothing can be salvaged:
  - no `MThd`;
  - a header under 6 bytes or cut short;
  - a bad division, since there is no timing without one;
  - no MTrk chunk at all;
  - the event cap, which is a resource limit, not damage.
- **Each kind of repair is a bit, and each repair counts.**
  - `dhvani_smf_repairs(s)` gives the `DH_SMF_FIX_*` bits (FORMAT, TRACKS, CHUNK, CUT,
    RUNNING, DATA, SYSTEM, META) and `dhvani_smf_repair_count(s)` the count.
  - `dhvani_smf_repair_name(bit)` gives a short description.
  - A file read strictly, or built, reports 0.
- **The result is an ordinary, valid file object.**
  - It converts to a clip.
  - `write()` of it reads back strictly, with the same events.
  - The one exception: a dropped event can leave a gap of 2^28 ticks or more, which no
    delta can hold, and then `write()` returns 0.
- **Not done:**
  - RIFF RMID unwrapping (midly does it). It is a container, not damage;
  - scanning for an MTrk past a broken chunk header.
- **Proof:**
  - every case above has its vector;
  - every prefix of V1 and V2 salvages exactly the whole events before its cut, and
    writes a strictly valid file;
  - on the 3,000 random mutants:
    - check and parse agree;
    - each mutant the strict reader takes reads the same;
    - 1,217 that it refuses are salvaged;
    - every salvage writes a strictly valid file.

### Known metas longer than defined are read, in both modes

- **The reader:**
  - The spec: a reader "shouldn't be surprised if it's bigger than expected. If so, they
    must ignore everything past what they know about."
  - 2.5.0 refused any known meta at another length. That broke this ADR's own rule,
    "tolerant where the spec says to ignore".
  - A longer one now reads: a tempo of 4 bytes is its first 3. A shorter one still
    refuses, because the value is not there.
- **The writer:**
  - The builder still requires the defined length, since writers "must not add anything
    of their own".
  - A file read with a longer meta is written back as read.

### Per-track tempo maps for format 2

- **Each track has its own map.** A format-2 file's tracks are independent sequences, so
  each is timed by its own tempo metas. 2.5.0 merged them, so one pattern's tempo moved
  another's notes. Formats 0 and 1 keep one map merged from every track.
- **`track_*` forms work for any format:** `track_tempo_at`, `track_tick_to_seconds`,
  `track_tick_to_frame` and `track_frame_to_tick`. They read the track's own map in
  format 2 and the file's otherwise.
- **The file-wide forms refuse a format-2 file with a metrical division,** which has no
  file-wide map. They return `DH_SMF_ERR_FORMAT`, and `tick_to_seconds` returns NaN.
  - Answering from track 0, or from a merge, would be a guess.
  - An SMPTE division is still answered: its ticks are absolute time for every track.
- **`to_clip` times each track through its own map.**
- **A stale map is rebuilt from scratch.** Since nothing removes an event, re-adding every
  tempo into the old map would give the same map, so mutation testing cannot tell the
  truncation is there. It stays so that a rebuild never depends on that.
- **`track_to_clip(t, sample_rate, name)` is new:**
  - one track alone, with the duration at its last tick;
  - one lane per track for a format-1 import, or one pattern of a format-2 file.

### A clip with pitch bend, pressure and program changes

- **The clip gains `messages`:** `DhMidiEvent`s sorted by position, after equal ones, as
  notes and CCs are. rust-old's clip held only notes and CCs, so a file lost the rest on
  import.
  - Adders: `dhvani_midi_clip_add_pitch_bend` (0 – 16383), `_add_aftertouch` (channel
    pressure), `_add_poly_aftertouch` and `_add_program_change`. Each refuses a value or
    channel out of range with `DHVANI_ERR_INVALID_PARAMETER` and adds nothing.
  - Queries: `messages(c)`, and `messages_in_range[_into](start, end)`, which allocates
    nothing once `out` has room.
  - Getters on `DhMidiEvent`: `note`, `velocity`, `controller`, `value`, `pressure`,
    `program`.
  - `merge` copies the messages, `quantize` moves them, and `event_count` counts them.
    (2.9.5: `merge` is linear, and only merged notes extend the duration.)
  - `transpose` moves a poly pressure's key with the notes, so it still addresses the key
    it was played on.
- **`to_clip` keeps them,** and `from_clip` writes them.
- **The order at a shared tick in `from_clip`:**
  1. the note-offs of earlier notes;
  2. the control changes;
  3. program change, channel pressure and pitch bend, in clip order;
  4. the note-ons;
  5. poly pressure;
  6. the note-offs of zero-length notes.

  The CCs came after the note-ons before. With program changes in the clip, a bank
  select (CC 0 / 32) has to precede its program change, which has to precede the note
  it is for, and the note-on has to come after the settings it starts with. Poly
  pressure goes after the note-on of the key it addresses.
- **`to_clip` orders events at one position by file order, notes by their note-ons.**
  - 2.5.0 inserted each note as it closed, so simultaneous notes came back from a round
    trip in close order. A grid clip now survives clip → SMF → clip exactly, note order
    included, except overlapping notes on one channel and key: an off ends the earliest
    open note on its key, so A at 0..750 and B at 250..500 come back as A 0..500 and B
    250..750 (found in the 2.9.5 sweep; the first-in, first-out rule is the reader's
    documented one).
  - Messages at one position come back grouped as the writer orders them, poly pressure
    last; each kind keeps its own order.
- **`to_clip` builds the clip by one stable merge sort per kind.**
  - 2.5.0 inserted each event into the clip's sorted vecs, which is quadratic when tracks
    interleave: 16 tracks × 3,000 notes and CCs took 38 s, and now take 0.14 s.
  - `vec_sort_by` is an introsort, not stable, so the sort is dhvani's own, and an
    already-ordered list costs one pass.
  - On one track it costs about 8% more than 2.5.0's direct insert (`BENCHMARKS.md`,
    2.9.0): a second pass over the gathered events, the price of staying linear.

## Amended in 2.9.5 (the 2.9.x close-out sweep)

### What parses also writes

- **The event cap counts the events as `write()` emits them,** in both readers: each track
  reserves its one end of track as it starts, whether the file has it or not, and an
  end-of-track meta takes that slot. A strict file of 2^22 events with no end of track
  used to parse, and its `write()` added the end of track: 2^22 + 1 events, which
  neither reader took back. So decision 2's "a fixed point for any file that parses" held
  only below the cap; now it holds everywhere, as does the lenient reader's "`write()` of
  it reads back strictly" (with the 2^28-tick gap as the one exception).
  - Only kept events count. The lenient reader counted an event, then uncounted it when it
    dropped or cut it; under the reservation that is never observable, and the count now
    happens where an event is kept.
  - A builder add stays gated on its own count, and `from_clip` goes through the builder,
    so `write()` needs no check of its own.
  - A malformed event past the cap now reports its own fault, not `DH_SMF_ERR_LIMIT`.
- **`DH_SMF_FIX_RUNNING` is recorded for a kept event only.** A carried status whose event
  was then cut short reported RUNNING and CUT, two repairs, for one.

### `from_clip` refuses what does not fit, instead of masking it

- **A note key or velocity, a controller or a CC value outside 0..127, or a channel outside
  0..15** makes it return 0. They were masked to 7 and 4 bits: controller 128 became a
  bank select (CC 0), key 200 became key 72, velocity 128 became 1. A velocity of 0 is
  still written as 1, since a note-on at 0 is a note-off. A message's fields need no
  check: the clip's adders refuse any out of range.
- **A negative position or duration, or a note whose end passes the i64 range,** makes it
  return 0. A negative duration wrote the note-off before its note-on, so the note hung
  to the end of the track; a negative position was moved to tick 0.

### Nothing quadratic left in the tempo map or `merge`

- **The merged tempo map (formats 0 and 1) is gathered in track order, sorted once and
  deduplicated** (equal ticks keep the last change, later tracks after earlier ones). Each
  change was inserted in place, O(T²) when tracks interleave: 2 × 16,000 tempos took 6.5 s
  and take 16 ms; a tempo map copied into 8 tracks (1.09 MB file) made the first
  `to_clip` take 1.24 s, and it takes 93 ms. The maps are the old ones bit for bit
  (712 random maps, formats 0, 1 and 2, compared against a copy of the 2.9.4 build). The
  sort's scratch belongs to the map and is reused.
- **`clip_merge` is one linear merge from the back,** self's entries first at an equal
  position: the order the one-at-a-time insert gave (checked on 120 random merges, a clip
  into itself among them). 2 × 16,000 interleaved bends took 2.2 s and take 2 ms. Merged
  CCs and messages leave the duration alone, as their adders do; merged notes extend it,
  as before.
- **`to_clip`'s key tables belong to the file:** allocated once, then reused through a
  generation stamp. Each call allocated 48 KiB, so a lane-per-track import of 4,096
  tracks allocated 210 MB; it allocates 8.3 MB.

### Limits

- **`tempo_at` past every tick** answers with the last tempo: `tick + 1` wrapped at the i64
  maximum, and gave the default.
- **`frame_to_tick` saturates** at the i64 maximum; the sum wrapped negative, onto the
  `DH_SMF_ERR_*` codes.

### Checked by the sweep and found sound

- 6,000 generated broken files (bad chunk lengths, 5-byte VLQs, stray data bytes, F1–FE,
  bad metas, truncation): no crash; check and parse agree in both modes; every strictly
  valid one reads the same leniently with 0 repairs and writes as a fixed point; every
  salvage but the 2^28-gap ones writes a strictly valid file.
- Per-track and merged tempo maps against a naive walk, with duplicate ticks.
- midly's and mido's behaviour as ADR 012 cites it, from their sources.
