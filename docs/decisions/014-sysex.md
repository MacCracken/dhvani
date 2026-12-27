# ADR 014: SysEx is framed by bounded receivers and fixed-slot UMP assemblers

## Status
**Accepted** (2026-12-01, 2.5.2). This is the third item of the 2.5.x "MIDI advanced" line
(`roadmap.md`). rust-old has no SysEx code, so there is no oracle. The references are the
MIDI 1.0 specification (SysEx framing, realtime bytes inside a message, manufacturer IDs)
and the Universal MIDI Packet specification (SysEx7 in 64-bit Data messages, message
type 3; SysEx8 in 128-bit ones, message type 5). Amended in 2.6.3 (the close-out sweep),
2.9.3 (the Mixed Data Set, the universal SysEx catalogue, device inquiry), 2.9.5 (the
2.9.x close-out sweep: the SysEx8 abort, a SysEx7 ended by another UMP on its group) and
2.11.7 (the review of 2.11.4: malformed packets, payloads past a vec).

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
     or outside 1–14 (SysEx8; an end's 15 is an abort since 2.9.5), or SysEx7 data
     ≥ 0x80.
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
    *done in 2.9.3, see below;*
  - MIDI-CI and the universal SysEx message catalogue (device inquiry and the rest), which
    are content inside a payload, not framing; *the catalogue and device inquiry are done
    in 2.9.3; MIDI-CI is 2.9.4;*
  - MPE, which is 2.5.3.

## Amended in 2.6.3 (the 2.6.x close-out sweep)

- **`dropped()` counts a lost message once.** A message that overflowed was counted then.
  It was counted again when a new start or complete on its key abandoned it. An abandoned
  message still in progress is counted, as before.
- **Docs:** `sysex_rx_len` reads the fragment an abort left, until the next F0.

## Amended in 2.9.3 (SysEx content)

### The Mixed Data Set

- **Reference:** the UMP spec M2-104-UM v1.1.1, §7.9, §7.10 and Appendix F, read from the
  AMEI PDF.
  - A data set is "Multiple Mixed Data Set Chunks". Each chunk is "one Mixed Data Set
    Header UMP, followed by multiple Mixed Data Set Payload UMPs".
  - The 4-bit MDS ID "differentiates between up to 16 simultaneous Mixed Data Set messages
    within one Group".
  - Chunks number from 1. "The end of the messages is reached when (Number of this Chunk
    = Number of Chunks in Mixed Data Set)".
  - A count of 0 is unknown, "e.g. for streaming data", until the final chunk declares
    it. A chunk numbered 0 ends a set the sender does not know is valid.
- **The layout:**
  - header: `w0 = 5 | group | 8 | MDS ID | valid bytes (16)`, `w1 = chunks | this
    chunk`, `w2 = manufacturer | device`, `w3 = sub-ID #1 | sub-ID #2`, 16 bits each;
  - payload: `w0 = 5 | group | 9 | MDS ID | 2 data bytes`, then 12 more in `w1`..`w3`.

  The PDF's figure does not extract legibly. The field order is cmidi2's and
  AM_MIDI2.0Lib's: both libraries' sources were read, not run, and they agree.
- **A chunk's valid bytes count its packets' bytes, header included,** as the spec words
  it:
  - "the size of this Mixed Data Set Message Chunk in bytes including the header";
  - padding when the count "is not an integer multiple of 16";
  - "set to 16 (header bytes only)".

  So a chunk of d data bytes in p payload packets counts 16 + 2p + d. A count that leaves
  a last packet of 1 byte, under its own 2, is malformed.
  - **The libraries do not settle it.** cmidi2 counts data bytes only, but its own chunks
    of 14 × 65,535 bytes overflow the 16-bit field. AM_MIDI2.0Lib passes the field
    through unread.
  - **The spec text wins.** A sender that writes a data-byte count would be misread.
- **The encoder** (`dhvani_ump_mds_encode_into`) writes chunks of up to 57,316 bytes
  (4,094 payload packets of 14), so a full chunk counts 65,520. An empty data set is one
  header. The manufacturer field is the UMP's 16-bit MfrID (§7.10).
- **The assembler takes data sets as a third kind** in the same fixed slots, keyed by
  (group, MDS ID):
  - **Starting:** chunk 1 starts a set. One in progress on the same key is abandoned and
    counted by `dropped()`.
  - **Order:** every other chunk must follow its set's last one, once that chunk's payload
    is all in. Otherwise the set is lost (counted) and the header is
    `DH_SYSEX_ERR_SEQUENCE`. A payload packet no chunk expects is
    `DH_SYSEX_ERR_SEQUENCE` too.
  - **Abort:** a chunk numbered 0 is counted as dropped, its payload swallowed, then it
    returns `DH_SYSEX_ERR_ABORTED`.
  - **Malformed headers** are `DH_SYSEX_ERR_PACKET`: valid bytes under 16 or leaving a
    1-byte packet, or a chunk number past a nonzero count.
  - **Overflow** and **no free slot** work as they do for SysEx.
  - **A completed set** gives its bytes as any message does, with kind `DH_SYSEX_MDS` and
    its MDS ID as the stream. Its header's fields come from `ump_mds_msg_mfr`, `_device`,
    `_sub1` and `_sub2`, which read 0 for a SysEx message.
- **No MIDI 1.0 path:** the spec says a Mixed Data Set "cannot be translated to non-UMP
  MIDI 1.0 Systems".

### The universal SysEx catalogue and device inquiry

- **References:**
  - MIDI.org's "Defined Universal System Exclusive Messages" table (Table 4);
  - the MIDI 1.0 text on device inquiry, as the "Guide to the MIDI Software
    Specification" copies it.
- **`sysex_universal_read(data, n)`** reads a payload's header: non-real-time 7E or
  real-time 7F, device ID (7F for all devices), sub-ID #1, and sub-ID #2. Some messages
  have no sub-ID #2 and carry data or a packet number in its place: the non-real-time
  sample dump header, data packet and request (01..03), and the handshakes (7B..7F).
  Sub-ID #1 00 is unused.
- **`sysex_universal_name(rt, sub1, sub2)` and `_group(rt, sub1)`** name messages as the
  table words them. For the ranges the table hands to other documents they give the
  family: MSC Command, MMC Command, MMC Response, MVC Command and MIDI-CI Message. A
  reserved or undefined message gives 0.
- **A SysEx8 payload's ID is the 16-bit MfrID,** so a universal one begins `00 7E` / `00
  7F`. Its header reads from the second byte.
- **Device inquiry:**
  - Identity Request: `7E dev 06 01`.
  - Identity Reply: `7E dev 06 02`, the manufacturer ID (1 byte, or `00 b1 b2`), the family
    and member codes (14 bits each, LSB first), and 4 software-revision bytes whose meaning
    is the device's.
  - **The writers write payloads,** which `sysex_write` frames for MIDI 1.0 and
    `ump_sysex7_encode_into` sends as UMP. The readers take payloads, as both assemblers
    give them.
  - **The reply reader** refuses:
    - a byte ≥ 0x80;
    - a length wrong for its ID;
    - a manufacturer an identity cannot carry: 00, 7E, 7F;
    - another message.

    It leaves the identity as it was when it refuses.
- **`sysex_id_to_ump` / `sysex_id_from_ump`** convert a manufacturer ID between
  `sysex_id`'s form and the UMP's 16-bit MfrID (§7.10). A 1-byte ID is itself, and `00 b1
  b2` is `0x8000 | b1 << 8 | b2`. Checked against the spec's Table 21 examples, and every
  1- and 3-byte ID round-trips.
- **Not done:** codecs for the other catalogue entries (sample dump, tuning, GM, MMC,
  MSC). The catalogue names them; their contents wait for a consumer. MIDI-CI is 2.9.4.

### Checked, and the cost

- **+148 assertions** (`tests/sysex.tcyr`): `mixed_data_set_2_9_3`, `mfr_ids_2_9_3`,
  `universal_2_9_3` and `identity_2_9_3`.
- **Mutation:** 66 mutants, all caught. The walk-through before the run found one
  redundant check, the "not chunk 0" condition on a set's last chunk (an aborted chunk is
  seen first), which is gone.
- **Cost** (`BENCHMARKS.md`, 2.9.3):
  - a 64 KB data set encodes and reassembles in 1.37 ms, about 21 ns a byte, as SysEx8;
  - an Identity Reply is written and read in 101 ns;
  - the SysEx paths are within noise of 2.9.2.

## Amended in 2.9.5 (the 2.9.x close-out sweep)

- **A SysEx8 abort ends its message.** "The special value 0xF is used in an End UMP to
  abort a System Exclusive 8 message" (UMP §7.8; §7.8.1 has a sender use it when "the
  previous data is an incomplete message").
  - An end packet with byte count 15 returns `DH_SYSEX_ERR_ABORTED`. The message on its
    group and stream is counted by `dropped()` (once: an overflowed one was counted then)
    and its slot is freed. With none in progress it is `DH_SYSEX_ERR_SEQUENCE`.
  - Decision 3 read a SysEx8 byte count outside 1–14 as malformed, which is right for
    every packet but an end. Since 2.5.2 the abort was `DH_SYSEX_ERR_PACKET`. The message
    kept its slot, so with every slot busy a new start was refused. A later continue or
    end on its stream was joined to the aborted bytes and completed as a message.
- **Another UMP on a SysEx7 message's group ends it** (UMP §7.7.1): "If any Message or UMP
  on the same Group, other than a System Exclusive Continue UMP or a System Real Time
  Message, is sent after a System Exclusive Start UMP and before the associated System
  Exclusive End UMP, then that UMP shall terminate the System Exclusive Message."
  - A SysEx8 or Mixed Data Set packet on the group does this inside `rx_packet`. 2.5.2's
    interleaving test, a SysEx7 and a SysEx8 message on one group with both whole, broke
    that rule; it now puts them on two groups.
  - The assembler sees no other UMP, so the new `ump_sysex_rx_other(r, w0)` takes the
    first word of every other one the caller receives. A message on a group (types 1, 2,
    4 and 0xD) that is not System Real Time (F8–FF) ends the SysEx7 there:
    `DH_SYSEX_ERR_ABORTED`. Groupless types (0, 0xF) and reserved ones do not.
  - The message is dropped and counted, as the 1.0 receiver drops one a status byte
    aborts: this is that rule on UMP.
- **`ump_mds_packets(n)` is −1 for any n the encoder refuses.** Past 65,535 chunks it gave
  a count, and near INT64_MAX the sum overflowed.
- **Docs:** the assembler's docs now cover the Mixed Data Set: the slots `rx_new` keys,
  `msg_kind` and `msg_stream`, what `dropped()` counts and what `DH_SYSEX_ERR_SEQUENCE`
  covers.
- **Checked by the sweep and found sound:** the Mixed Data Set encoder at every chunk
  boundary from 0 to 3 × 57,316 bytes; the assembler with interleaved IDs, chunks out of
  order, duplicate and missing chunks, slot exhaustion, streaming counts and aborts; 200k
  random MDS / SysEx8 / SysEx7 packets on 3 slots (no crash, lengths in range, 0 bytes
  allocated); every MfrID round trip; device inquiry at every field's limits.

## Amended in 2.11.7 (the review of 2.11.4)

- **A malformed packet drops the message it belongs to.** A packet with a byte count or a data byte
  that cannot be was refused with `DH_SYSEX_ERR_PACKET` and its message left open, so the next end
  reported that message done with bytes missing: 12,984 of 20,000. The SysEx7 in progress on its
  group, or the SysEx8 on its group and stream, is dropped and counted now, and its later packets
  are out of sequence.
- **The packet counts are −1 for any n the encoder refuses,** as `ump_mds_packets` is since 2.9.5: a
  negative one (`ump_sysex7_packets(-1)` was 1), and one whose packets do not fit in a vec (805 MB
  as SysEx7, 872 MB as SysEx8, 939 MB as a Mixed Data Set). The encoders answer `DH_SYSEX_ERR_ARG`
  there. They ended the process.
