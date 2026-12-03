# ADR 020: MIDI-CI is a payload codec, with the MPE Profile answered for an MPE receiver

## Status
**Accepted** (2026-12-03, 2.9.4). This is the 2.9.4 item of the 2.9.x "MIDI completeness"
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
     - Any other count leaves it as it is, answered with its state, as M2-102 §2.6 has a
       device that cannot comply do.
   - **Set Profile Off** disables it, answered with a Disabled Report.
   - **What is not answered:** discovery, endpoint, property exchange and process inquiry
     are the caller's. So is a message for another MUID or from the responder's own, and
     a profile inquiry to broadcast.
   - **Refusals:** a malformed message to the responder gets NAK 0x41, but a malformed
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
