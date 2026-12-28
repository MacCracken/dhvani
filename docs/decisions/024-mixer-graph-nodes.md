# ADR 024: A mixer's graph nodes

## Status
**Accepted** (2026-12-26, 2.12.1). The second of the mixer building blocks (`roadmap.md`, the 2.12.x
line). It extends ADR 019's node forms (`src/graph_nodes.cyr`) and builds on the ramps of ADR 023.
ADR 025 (2.12.2) adds the noise gate's node.

rust-old has no node forms. The reference for each node is what it stands in for, run directly on the
same blocks: the output must be the same bits.

## Context

ADR 019 gave node forms to the processors that stream: dynamics, convolution, denoiser, oversampler,
pitch shift. A mixer's graph needs others, and both consumers with one wrote their own
(`review-2.11.4/G-parity.md`). aethersafta's runs each source through a gain, an EQ, a compressor, a
de-esser, a delay, a reverb and a pan, with a meter, into a mixer, a limiter and a level meter. Ported as it
is, three things go wrong:
- **Its nodes clone their input,** 16.4 KB a node a cycle, and the allocator never frees.
- **Its input node replaces its output with the captured buffer,** of whatever length. Here a node
  writes into a block of the graph's own length, so a source whose blocks differ needs a queue.
- **A gain or a pan changes by building the graph again,** which starts every echo and every filter afresh, and
  the new gain jumps in at the block's edge.

## Decision

| node | constructor | settings |
|------|-------------|----------|
| input | `dhvani_input_graph_node(channels, sample_rate, capacity)` | `_push`, `_push_from`, `_frames`, `_clear` |
| gain | `dhvani_gain_graph_node(gain)` | `_set_gain`, `_gain` |
| pan | `dhvani_pan_graph_node(panner)` | the panner's |
| mixer | `dhvani_mixer_graph_node(inputs)` | `_set_gain(node, input, gain)`, `_gain` |
| parametric, graphic EQ | `dhvani_eq_graph_node(eq)`, `dhvani_geq_graph_node(geq)` | the EQ's |
| de-esser | `dhvani_deesser_graph_node(ds)` | the de-esser's |
| delay | `dhvani_delay_graph_node(dl)` | the delay's |
| reverb | `dhvani_reverb_graph_node(rv)` | the reverb's |
| level meter | `dhvani_meter_level_graph_node(meter)` | the meter's |
| peak meter | `dhvani_meter_peak_graph_node(meter)` | the meter's |

1. **ADR 019's pattern holds.** A node around a processor points to one the caller keeps, so a setting
   changed there is heard in the next cycle and nothing is rebuilt. Leaving the graph's bypass restarts
   it. No node allocates in a cycle.
2. **Input, gain and mixer have no processor,** so their settings are calls on the node, as
   `dhvani_oversampler_graph_node_set_stage_reset()` already is. Each checks that the node is of its kind.
3. **The input node is a queue of frames,** copied in. Blocks of any length go in; the graph's come out.
   - A push takes what fits and answers how much, as `dhvani_player_push_from()` does, and the rest can
     follow after the next cycle.
   - A cycle that finds too few plays them and then silence.
   - It reports latency 0. What waits in it is late by that much, but that moves with each push, and
     every plan would read stale for ever.
4. **A gain that is set moves across the next block,** by ADR 023's ramp, in the gain node and for each
   input of the mixer. The first block starts at the gain set, and so does the first after a bypass.
5. **The pan node ramps too,** each side's gain in a line to its new value. The panner alone jumps. In a block
   where it has not moved, the node's bits are the panner's.
6. **The mixer's gains belong to its places,** in the order of connection, since that is what a node sees
   of its inputs. An input past the ones it was made for is mixed at 1.0, as `dhvani_buffer_mix()` has it. One of
   another format is left out: refusing the block would lose every other source for it.
7. **The delay node reports latency 0.** `dhvani_delay_latency_frames()` is the echo's time. A plan that
   compensated for it would hold every other path back until the echo.
8. **A meter's bypass keeps its readings.** Nothing stale can be heard from a meter, and a restart would lose
   a programme's integrated level.
9. **Input and mixer have no bypass.** One has nothing to pass on; the other would play its first source
   alone, at full gain.

## Verification

- **`tests/graph_nodes.tcyr`:**
  - `effect_nodes`: each effect against a twin run directly, then against a fresh one after a bypass;
  - `input_node`: 76,800 frames pushed in blocks of 1 to 397 through a 700-frame queue come out whole, in
    order, in blocks of 256; a full queue, an empty one, every refusal;
  - `gain_node`, `pan_node`, `mixer_node`: at rest the bits of `apply_gain`, the panner and `mix_into`; moving,
    the ramp's; mutes, bad samples, blocks of no frames, inputs shorter and longer than the block;
  - `mixing_desk`: aethersafta's graph with three sources, 30 nodes, while gains and pans move: 60 cycles
    equal to the same calls made directly, bit for bit, at 0 bytes.
- **`tests/dhvani.fcyr`, `desk`:** random graphs of one to four sources, with pushes, settings and bypasses
  at any moment and headers that lie, against a model that works out each queue, gain and pan a sample
  at a time.
- **Mutation check:** 140 mutants of the lines added: 139 caught, 1 equivalent (a limit the allocator has
  too).

## Consequences

- **Positive:** aethersafta's graph can be built from dhvani's nodes, and its faders move without a
  rebuild. 39 nodes of it, four sources with every effect, cost 12 % more than the calls they stand for
  (`BENCHMARKS.md`), the input nodes and a peak meter for each source included.
- **Negative:**
  - a mixer's gains have to be set again when a source leaves and the later ones move down a place. A
    gain node for each source avoids it;
  - push and process run on one thread, as all of the graph does.
- **Neutral:**
  - the de-esser, the reverb and an EQ mixed with its dry signal make a scratch row on their first block, as
    they do without a node;
  - a ramp between two pan positions is a line between two constant-power gains, so the power dips a little on
    the way, by up to 3 dB halfway through one block from hard left to hard right.

## Alternatives considered

- **An input node that plays one buffer,** as aethersafta's does. A longer one is cut there, and a shorter one
  leaves a hole in every block.
- **Compensating for what waits in an input node.** It changes with every push.
- **Gains by node id in the mixer.** A node is not told which nodes feed it.
- **A node for each remaining processor** (the modulated delay, the SVF, a single biquad). No consumer runs
  one in a graph. ADR 019's pattern takes a few lines in the host.
