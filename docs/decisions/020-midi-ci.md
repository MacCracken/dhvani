# ADR 020: MIDI-CI is a payload codec, with the MPE Profile answered for an MPE receiver

## Status
**Accepted** (2026-12-03, 2.9.4). Amended in 2.9.5 (the 2.9.x close-out sweep). This is the 2.9.4 item of the 2.9.x "MIDI completeness"
line (`roadmap.md`). rust-old has no MIDI-CI, so there is no oracle. The references are the
MIDI Association / AMEI specifications, read from their published PDFs:
- M2-101-UM v1.2, MIDI Capability Inquiry (MIDI-CI);
- M2-102-U v1.1, Common Rules for MIDI-CI Profiles;
- M2-120-UM v2.0.3, the MIDI-CI Profile for MIDI Polyphonic Expression.

## Context

MIDI-CI lets two devices discover each other and agree on how to talk. It is a set of
universal non-real-time SysEx messages (sub-ID #1 0D) in four categories: management
(discovery and the rest), profile configuration, property exchange and process inquiry.
The roadmap asks for discovery and profile configuration, with the MPE Profile, so that a
DAW (shruti) or an instrument (kiran) can set MPE up by negotiation instead of the MPE 1.x
MCM.

A MIDI-CI message is the payload of a SysEx: `7E dev 0D type version src(4) dst(4) data`.
Over MIDI 1.0 it is framed by F0 / F7. Over UMP it travels as SysEx7 without them, and
both of `sysex.cyr`'s assemblers give the payload (ADR 014). So the codec works on
payloads, as 2.9.3's device inquiry does.

## Decision

1. **A codec in `src/midi_ci.cyr`, on payloads.**
   - **Writers:** one per message: discovery and its reply, endpoint inquiry and reply,
     invalidate MUID, ACK, NAK, profile inquiry and its reply, set profile on / off, the
     four reports, details inquiry and reply, and profile specific data. Each validates
     every field and writes nothing when it refuses.
   - **One reader** (`ci_read`) fills a `DhCiMsg`.
     - The header always: device, type, version, MUIDs.
     - The rest by type, -1 where the type or its version has no such field.
     - Variable fields (text, details data, profile data) as a pointer into the payload.
     - A reply's profile lists by index.
2. **Addressing and MUIDs (M2-101 §3):**
   - The device ID is a channel (00–0F), a group (7E) or a function block (7F); 10–7D are
     reserved and refused.
   - MUIDs are 28 bits, LSB first in four 7-bit bytes. 0x0FFFFF00–0x0FFFFFFE are
     reserved, and 0x0FFFFFFF is broadcast.
   - A source must be a device's MUID. A destination may also be broadcast, and the
     writers allow it only where the spec does: discovery, invalidate, the four reports,
     and profile specific data where the profile says so.
   - `ci_muid(x)` maps any number into the valid range. Randomness is the caller's,
     since the spec asks for a good generator.
3. **Versions (M2-101 §5.3, §5.4):**
   - The writers write version 2, MIDI-CI 1.2.
   - The reader takes version 1 and later. A version 1 message lacks the fields version 2
     appended, which read as -1: discovery's output path, the reply's output path and
     function block, Set On's channels, the reports' channels, and the NAK's body.
   - A message of a later version may carry fields past the known ones, and they are not
     read: "minor version updates shall only add fields to the end".
   - Otherwise the length must fit the fields exactly.
   - A reserved version bit (bits 4–6), or version 0 ("shall not be used"), is
     `DH_CI_ERR_VERSION`. The header is still read, so the receiver can answer with NAK
     0x02, as the spec requires.
4. **Discovery identifies a device as device inquiry does:** manufacturer, family, model
   and revision. The writers take 2.9.3's `DhSysexIdentity`, whose member code is the
   model. The manufacturer is 3 bytes here: a 1-byte ID is `ID 00 00`, and a reader
   refuses non-zero padding.
5. **The MPE Profile is answered for a `DhMpeRx`** (`ci_mpe_respond`).
   - **Where:** on manager channel 1 (device 00), 2–16 channels. A device may support a
     profile on only some channels, and the receiver's lower zone (ADR 015) is exactly a
     profile zone there. The profile has no upper zone: its manager is always its lowest
     channel.
   - **Profile Inquiry:**
     - on channel 00, the MPE Profile as enabled or disabled;
     - on another channel or a group, an empty reply;
     - on the function block, channel 00's reply and then an empty function-block reply,
       the order M2-102 sets.
   - **Details Inquiry:**
     - target 0x00 (M2-102): the channels in use and the most (16);
     - target 0x01 (M2-120 §3.7): the features.
     - Another target is NAK 0x00, and another profile or channel NAK 0x04.
   - **Set Profile On:** 2–16 channels enable it, answered with an Enabled Report.
     - 0 channels, or a version 1 message without the field, means 16.
     - Over an enabled profile it disables that one first, with a Disabled Report, then
       enables (2.9.5, M2-120 §3.4): two replies.
     - Any other count leaves it as it is, answered with its state, as M2-102 §2.6 has a
       device that cannot comply do.
   - **The profile ID** is 7E 31 00 01 at level 01 or 7F (2.9.5, M2-102 §3.2). The
     replies name it at level 01.
   - **Set Profile Off** disables it, answered with a Disabled Report.
   - **What is not answered:** discovery, endpoint, property exchange and process inquiry
     are the caller's. So is a message for another MUID or from the responder's own, and
     a profile inquiry to broadcast.
   - **Refusals:** any message to the responder that is malformed gets NAK 0x41, and one
     with a version it cannot read NAK 0x02, discovery and endpoint messages included
     (M2-101 §5.3); a caller answering those must not NAK them again. A malformed
     broadcast gets no NAK to everyone.
6. **The negotiated controllers are reported truthfully.** The MPE Profile lets a
   receiver take 14-bit bipolar alternatives to channel pressure and CC74 (RPN 0x20 0x20
   and 0x20 0x21), and the features reply tells a sender which it may use.
   - The receiver reports:
     - pitch bend supported;
     - pressure and the third dimension as channel pressure and CC74 only;
     - channel response type notification supported, written by `ci_mpe_response_write`.
   - MIDI 2.0 per-note controllers are outside the profile: "Response to MIDI 2 Per Note
     Controllers is not defined by this Profile" (§4.11).
7. **No allocation per message.** The writers write into the caller's buffer. The
   responder reads into a message made at its first call, and refills the caller's
   vec of reply lengths.

## Consequences

- **Checked against the specifications' tables:**
  - every message's bytes, worked by hand;
  - the negotiation of M2-120 appendix A, run through the responder: inquiry, details,
    set on, enabled;
  - the version rules;
  - messages framed for MIDI 1.0 and assembled from UMP SysEx7.
- **Mutation:** 96 mutants, all caught. Three redundant checks were removed: the
  responder's two copies of `rx_profile_on`'s channel-count check, and a negative-channel
  guard in the profile zone check.
- **Cost** (`BENCHMARKS.md`, 2.9.4):
  - a Reply to Discovery reads in 190 ns;
  - the responder answers a details inquiry in 316 ns;
  - the MPE receiver's paths are within noise of 2.9.3.
- **Not done, demand-gated:**
  - Property exchange (JSON resources, chunking, subscriptions) and process inquiry. The
    reader gives their headers, so a caller can NAK them.
  - Profile zones on other manager channels, which would need the MPE receiver's zone
    model generalized beyond the MPE 1.x lower and upper zones.
  - The bipolar controllers.
  - A discovery state machine: timeouts and MUID collisions (M2-101 §5.9). The messages
    are here; the policy is the caller's.

## Amended in 2.9.5 (the 2.9.x close-out sweep)

- **The MPE Profile at level 7F is the MPE Profile.** A profile ID's fifth byte is its
  level (M2-102 Table 13), and "A Sender uses the value 0x7F for the Profile Level Support
  field when sending a Set Profile On message. When a Receiver receives a Set Profile On
  message with Highest Possible Level value set, the Receiver should enable all features
  of the Profile that it supports" (§3.2).
  - 2.9.4 matched all five bytes. A Set Profile On at level 7F, the one the Common Rules
    tell a sender to use, was NAKed 0x04, and MPE was never enabled. Set Profile Off at
    7F was NAKed too. M2-120's appendix A example uses level 01, which is why the suite
    missed it.
  - The responder now takes 7E 31 00 01 at level 01 or 7F for every message, and names
    the profile at level 01 in its replies. Level 00 and 02–7E, which the MPE Profile
    does not define, are still NAKed 0x04.
- **Set Profile On over the enabled profile disables it first.** M2-120 §3.4: the device
  "shall either refuse the new Profile request (reply with a Profile Disabled Message for
  the new Profile) or disable the prior existing MPE Profile (and reply with a Profile
  Disabled Message for the prior Profile) before enabling the new MPE Profile."
  - The responder takes the second way: a Disabled Report for the channels it had, then
    an Enabled Report, 40 bytes. The receiver starts the zone fresh (ADR 015, 2.9.5).
  - 2.9.4 reconfigured the zone in place with one report. Held notes kept sounding, and a
    range set by RPN 0 snapped back to 48 under them.
  - A count it cannot take (1, or past 16) still leaves the profile as it is, answered
    with its state.
- **`ci_read` reads the header before checking the body's bytes.** A byte ≥ 0x80 in the
  body still gives the message's source and type, so the responder NAKs it 0x41. 2.9.4
  checked every byte first, which left the header at −1 although its doc said otherwise.
  A bad byte in the header still means it is not a MIDI-CI message.
- **The channel field is 0 for a group or function block address.** Set Profile On and
  the Enabled and Disabled Reports refuse another count for device 7E / 7F: "set the
  Number of Channels Requested field to a value of 0x0000" (M2-101 §7.8; §7.10 and §7.11
  likewise). It was decision 1's one gap: the sweep checked every other writer's fields
  against M2-101 Tables 6–28, and 20 refusals for writing nothing.
- **Docs:** the responder's NAKs of discovery and endpoint messages (decision 5).
- **Checked by the sweep and found sound:** every strict prefix of every message type at
  versions 2 and 3, read with the rest of the message past n; 200k fuzzed reads kept
  every field and list inside n; the responder's largest reply set (39 bytes, under the
  64 documented); two receivers with two responders interleaved; 0 bytes allocated per
  message.
