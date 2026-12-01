# ADR 012: Standard MIDI Files are read strictly, written canonically, and timed through a merged tempo map

## Status
**Accepted** (2026-12-01, 2.5.0). This is the first item of the 2.5.x "MIDI advanced" line
(`roadmap.md`). rust-old has no SMF code, so there is no oracle. The reference is the
MMA's "Standard MIDI Files 1.0" specification, which `src/smf.cyr` and `tests/smf.tcyr`
hold to.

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
     - more than 2^22 events or 2^40 ticks.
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
   - **`from_clip(clip, sample_rate, ppq, us_per_quarter)`** writes format 0 at one tempo.
     - Each note becomes a note-on and a note-off (0x80, velocity 64), with the offs before
       the ons at a shared tick, so back-to-back notes on one key survive.
     - Frames land on the tick grid. A clip on that grid survives clip → SMF → bytes →
       SMF → clip exactly.

## Consequences

- **Cost:** parsing or writing a 10,000-event file takes about 0.8 ms (`BENCHMARKS.md`,
  2.5.0). It is not a real-time path: the reader and writer allocate their results.
- **Not done, demand-gated** (2.5.1 is sync, SysEx framing 2.5.2, MPE 2.5.3):
  - a lenient reading mode that salvages broken files;
  - per-track tempo maps for format 2;
  - keeping pitch bend, pressure and program changes in a clip (needs a richer clip
    model).
