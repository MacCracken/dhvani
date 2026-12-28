# ADR 025: A noise gate with attack, hold and release

## Status
**Accepted** (2026-12-27, 2.12.2). The third of the mixer building blocks (`roadmap.md`, the 2.12.x
line). The gate is `src/gate.cyr`, and its graph node is in `src/graph_nodes.cyr` in ADR 019's pattern.

rust-old has no such gate. The references are:
- **its own `noise_gate`,** for a gate with nothing to smooth it: with every time and the hysteresis at 0
  and the range at +Inf, a mono buffer of finite samples comes out with the same bits;
- **the parameters themselves** for the rest. Each says how many frames something takes, so a test can
  work out every gain by hand.

## Context

`dhvani_dsp_noise_gate()` zeroes each sample under the threshold, as rust-old does. A tone well over the
threshold still passes through zero twice a cycle, and the samples around each crossing are under it.
A 100 Hz tone 14 dB over the threshold gets 200 holes a second, 13 % of its samples. That is heard as
distortion on the signal the gate is meant to let through.

Both consumers with a gate use that function. aethersafta's runs on every source, after the EQ and before
the compressor. Neither can fix it from outside, since it keeps nothing between samples.

## Decision

`dhvani_gate_new(params, sample_rate)` makes a gate, `dhvani_gate_process(gate, buf)` runs it in place, and
`dhvani_gate_graph_node(gate)` puts it in a graph.

| parameter | default | |
|-----------|--------:|---|
| `threshold_db` | −40 | the peak that opens it. −Inf keeps it open |
| `hysteresis_db` | 6 | how far under the threshold the peak must fall to close it |
| `range_db` | +Inf | how far a closed gate turns the signal down. +Inf is silence |
| `attack_ms` | 1 | from silence to fully open |
| `hold_ms` | 50 | how long the signal must stay quiet before it closes |
| `release_ms` | 100 | from fully open to silence |

1. **The detector is the frame's peak, and the hold bridges the zero crossings.** The gate closes once the
   peak has been under the closing level for more than `hold_ms` without a break. Half a period of the
   lowest tone is enough: 10 ms for 50 Hz. There is no envelope follower, whose own times would add to
   the three that are set.
2. **All channels share one gain,** from the loudest of them. A gate for each would move the stereo image
   whenever one side opened first.
3. **The gain moves in a line,** as every other gain that moves here does (ADR 023). It arrives: an open gate
   is at exactly 1 and keeps the samples' bits, and one closed to silence gives +0. An exponential only
   comes near.
4. **The attack and the release are slopes,** the times between silence and 1. With a smaller range the way is
   shorter and takes less. The slope then never depends on the range, which can change while the gate
   plays, down to 0 where there is no way left to go.
5. **The gain goes on from where it is.** A gate that opens again in its release, or that is given other
   settings, starts the new line there, so nothing jumps. A new range is reached at the attack's slope
   going up and at the release's going down.
6. **Times are to the nearest frame,** and one under a frame is within that frame. A time that ends exactly
   between two frames may take either. Past some 1e7 frames, 3 minutes at 48 kHz, the rounding of so many
   steps can move it by a frame either way, and past 1e8 by a few.
7. **Bad samples** are left out of the detector and come out as 0, as in the compressor. NaN is refused in every
   parameter (ADR 005).
8. **A new gate is closed,** and so is one after a reset or a bypass. What plays then opens it over the attack.
9. **Latency 0.** There is no lookahead, so an onset comes in over the attack.
10. **`dhvani_dsp_noise_gate()` stays as it is,** for parity.

## Verification

- **`tests/gate.tcyr`,** 181 assertions (244 since 2.12.4):
  - `no_holes`: the tone of the Context's figure comes out bit for bit once the gate is open, where `noise_gate`
    zeroes over a tenth of it;
  - `is_noise_gate_at_zero_times`: the parity above;
  - the attack, the hold and the release to the frame, at whole and broken numbers of frames; both levels;
    the range; three channels at one gain;
  - `no_jumps`: over 6,000 frames of a signal that comes and goes, the gain never moves by more than its step, and
    half a step more where a line ends, and blocks of one frame give one block's bits;
  - settings that change while it plays, bad samples, headers that lie, used and refused memory, 0 bytes a
    block.
- **`tests/graph_nodes.tcyr`:** the node against a twin gate, and aethersafta's graph with a gate in each source,
  33 nodes, against the same calls made directly.
- **`tests/dhvani.fcyr`, `gate`:** random gates with settings, resets and bypasses at any moment, against a model
  that keeps no running state: it finds whether the gate is open by walking on from the last loud
  frame, and the gain from the equation of the line. 40,000 gates agreed.
- **Mutation check:** 193 mutants of the gate and its node: 183 caught, 10 equivalent. Nine of those move a
  comparison to a value where both sides give the same gain, or either of two nearest frames, or start
  the peak at the smallest number there is; one drops a check for refused memory that the next repeats.
- The suites of the gate and of the nodes also pass as aarch64 code, under qemu.

## Consequences

- **Positive:** a gated voice or instrument has no holes in it, and the gate opens and closes without a click.
- **Negative:**
  - it is not the function that aethersafta calls: it needs a gate for each source, and a threshold in dB
    (`amplitude_to_db()` of the one it has). 0 gives −Inf, which opens over the first attack and then stays
    open: an attack of 0 there keeps every finite sample, as it was. A level that is the threshold to its last
    bits may fall on the other side of it, since the way through dB rounds;
  - a hold under half a period lets the gate begin to close between two crests. The release softens that.
- **Neutral:** it costs about a third of the compressor's instructions open, and half while the gain moves
  (`BENCHMARKS.md`).

## Alternatives considered

- **naad's `NoiseGate`.** It has the same three times, but takes one channel, its gain comes near 1 and never
  is, and the core would then need the synthesis stack, where it links with abaco alone today.
- **An envelope follower in front of the threshold.** Its decay is a second hold that nobody set.
- **A release that is a line in dB.** It has no end when the range is silence.
- **Lookahead,** which would save the onset. It costs latency. No consumer asks for it, and a delay with a keyed
  gate can do it.

## Not done

- **A key input** (a gate that opens on another signal), as the compressor has. No consumer asks.
- **Lookahead,** as above.
