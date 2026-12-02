# ADR 014: SysEx is framed by bounded receivers and fixed-slot UMP assemblers

## Status
**Accepted** (2026-12-01, 2.5.2). This is the third item of the 2.5.x "MIDI advanced" line
(`roadmap.md`). rust-old has no SysEx code, so there is no oracle. The references are the
MIDI 1.0 specification (SysEx framing, realtime bytes inside a message, manufacturer IDs)
and the Universal MIDI Packet specification (SysEx7 in 64-bit Data messages, message
type 3; SysEx8 in 128-bit ones, message type 5).

## Context

System Exclusive messages carry patch dumps, device identity, sample transfers and
manufacturer control. They are the one part of MIDI whose length the protocol does not
bound, and they are split differently by the two transports:
- **MIDI 1.0:** a byte stream between F0 and F7. Realtime bytes may interleave, and any
  other status ends a message early.
- **MIDI 2.0 UMP:** packets of 6 (SysEx7) or 13 (SysEx8) bytes, with start / continue /
  end statuses. Messages on different groups, and on different SysEx8 streams, may
  interleave.

A receiver must not grow without bound, and must not allocate on the MIDI input path.

## Decision

1. **A 1.0 receiver with a payload limit set at `new()`.**
   - F0 starts a message, and F7 completes it (`DH_SYSEX_DONE`; the payload is readable
     until the next F0).
   - A realtime byte (F8–FF) is not part of the message and does not end it.
   - Any other status byte ends the message unfinished (`DH_SYSEX_ERR_ABORTED`), as does
     an F0 inside one.
   - A payload past the limit is reported once (`DH_SYSEX_ERR_OVERFLOW`) and the rest of
     it swallowed.
   - A stray F7 or data byte while idle is ignored.
   - `sysex_write` frames a payload and refuses a byte ≥ 0x80. `sysex_id` / `_id_len`
     read the 1-byte or extended 3-byte manufacturer ID.
2. **The UMP encoders** split a payload into packets of 6 (SysEx7) or 13 (SysEx8) bytes,
   with the statuses complete / start / continue / end.
   - Each packet's byte count is in its header; a SysEx8 count includes the stream ID.
   - An empty payload is one complete packet.
   - The words are written into a caller-owned vec, 2 or 4 per packet.
   - SysEx7 refuses data ≥ 0x80; SysEx8 data is 8-bit.
3. **One assembler for both, keyed by (kind, group, stream).** Each in-progress message
   occupies one of `slots` fixed buffers, all made in `new()`:
   - one per group for SysEx7;
   - one per (group, stream ID) for SysEx8.

   So any interleaving of groups, streams and kinds assembles correctly up to the slot
   count. Then:
   - A completed message is copied to an output buffer and its slot freed. The message is
     readable, with its kind, group and stream, until the next packet.
   - A start or complete on a key already in progress abandons the old message, counted
     by `dropped()`.
   - A continue or end with nothing in progress is `DH_SYSEX_ERR_SEQUENCE`.
   - A start with every slot busy is `DH_SYSEX_ERR_NO_SLOT`.
   - A message past `max_len` is `DH_SYSEX_ERR_OVERFLOW` once; its later packets are
     swallowed until its end, and it is counted as dropped.
   - A malformed packet is `DH_SYSEX_ERR_PACKET`: another message type, a status past 3
     (the SysEx8 mixed-data-set statuses 8 and 9 included), a byte count past 6 (SysEx7)
     or outside 1–14 (SysEx8), or SysEx7 data ≥ 0x80.
4. **No allocation per byte or packet.** Every buffer is sized at `new()`. The suite
   asserts 0 bytes for a 1000-byte 1.0 message and a 4000-byte SysEx8 message.

## Consequences

- **Cost** (`BENCHMARKS.md`, 2.5.2): about 9 ns per byte through the 1.0 receiver, and
  about 22 µs to encode and reassemble 1 KB as SysEx8.
- **Translation between transports.** A 1.0 message can be turned into UMP SysEx7 by
  feeding the receiver's payload to the SysEx7 encoder. The reverse (assembled SysEx7 →
  `sysex_write`) is the same two calls.
- **Not done, demand-gated:**
  - the SysEx8 Mixed Data Set (statuses 8 and 9), which is refused as a malformed packet;
  - MIDI-CI and the universal SysEx message catalogue (device inquiry and the rest), which
    are content inside a payload, not framing;
  - MPE, which is 2.5.3.

## Amended in 2.6.3 (the 2.6.x close-out sweep)

- **`dropped()` counts a lost message once.** A message that overflowed was counted then.
  It was counted again when a new start or complete on its key abandoned it. An abandoned
  message still in progress is counted, as before.
- **Docs:** `sysex_rx_len` reads the fragment an abort left, until the next F0.
