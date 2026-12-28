# ADR 019: Graph nodes report live state, and the streaming processors get node forms

## Status
**Accepted** (2026-12-02, 2.8.2). This is the third item of the 2.8.x "live path" line
(`roadmap.md`). It amends ADR 003 (the graph) and ADR 005 (the graph's divergences), and
each wrapped processor's ADR: 009 (the real-time pitch shift), 010 (the denoiser), 011
(the multiband compressor's node, tested in its low-delay mode) and 018 (the oversampler
and the saturator).

Extended by ADR 024 (2.12.1): the nodes of a mixer. ADR 026 (2.12.3) has the processor apply the
compensation, when it is asked to.

There is no oracle. rust-old's `AudioNode` methods are the model for live state, and it
has no node forms of these processors. The reference for each node is its processor run
directly on the same blocks: the node's output must be the same bits.

## Context

Through 2.8.1 only the multiband compressor had a graph node (2.4.3). A graph that wanted
a convolution, a denoiser, an oversampled saturator or a pitch shift had to write its own
node and work out its latency.

The 2.7.1 docs pass found a gap underneath. A `DhGraphNode`'s `finished` flag and latency
were fields fixed when the node was built. rust-old asks `AudioNode::is_finished()` and
`latency_frames()` each time instead. A fixed field cannot follow a processor whose delay
moves:
- a convolution reverb's IR loaded or emptied (one block, or 0);
- the denoiser's own bypass, which leaves buffers untouched (window − 1, or 0);
- a pitch shift re-primed after a reset;
- any node bypassed in the graph, which then copies input 0 through undelayed.

The plan's total latency and compensation delays are computed once by `compile` (ADR
005), so they cannot follow a node either. A host needs to know when they no longer hold.

## Decision

### 1. Live node state (`src/graph.cyr`)

- **Query functions.** `dhvani_graph_node_set_latency_query(node, fp)` and
  `dhvani_graph_node_set_finished_query(node, fp)` give a node fp(state) functions,
  asked each time the latency or the finished flag is read. Without them the fixed fields
  answer, as before. A negative latency reads as 0; any non-zero finished answer is 1.
- **A bypassed node reports latency 0.** The graph processor copies input 0 through a
  bypassed node without calling it, so its output is not delayed. rust-old reports the
  node's latency either way, and so compensates a path for a delay it no longer has.
- **The plan keeps what it compiled.** `compile` reads each node's latency once and keeps
  it per slot. `total_latency()` and `compensation_delay()` come from those, as before.
  `dhvani_plan_latency_frames(plan, id)` asks the node now, as rust-old does.
- **`dhvani_plan_is_stale(plan)`** is 1 when some node's latency now differs from the one
  compile read. The host then recompiles and swaps the new plan in, the usual
  double-buffered route (ADR 003). It asks every node, so it is a control-rate call. It
  allocates nothing.

### 2. The node forms (`src/graph_nodes.cyr`, new)

Each constructor takes a processor the caller built and keeps. The node holds a pointer
and owns nothing else, so settings changed on the processor apply at the next cycle.

| node | constructor | latency (asked live where it can move) |
|------|-------------|----------------------------------------|
| compressor | `dhvani_comp_graph_node(comp)` | 0 |
| keyed compressor | `dhvani_comp_graph_node_keyed(comp)`: input 1 is the key | 0 |
| limiter | `dhvani_lim_graph_node(lim)` | 0 |
| saturator | `dhvani_saturator_graph_node(sat)` | 0 |
| convolution | `dhvani_conv_graph_node(conv, channels)` | one block, or 0 with an empty IR |
| denoiser | `dhvani_denoiser_graph_node(dn)` | window − 1, or 0 under its own bypass |
| oversampler | `dhvani_oversampler_graph_node(os, fp, state)` | the chain's (linear, or minimum phase) |
| pitch shift | `dhvani_stretcher_graph_node(st)` | the delay primed into it |

Every node:
- copies input 0 into its output and processes the output in place. With no input the
  output is the silence the graph processor zeroed, so a latency tail still drains;
- passes input 0 through unprocessed when its processor refuses the block (a wrong
  channel count), since every processor leaves a refused buffer untouched. *(2.12.4: the
  denoiser, the oversampler and the pitch shift refuse one. The nodes of ADR 024 process the
  channels they were made for; `src/graph_nodes.cyr` says which does what;)*
- supports bypass;
- allocates nothing per cycle. The convolution node's constructor makes the channel state
  the reverb would otherwise make on its first block, which is why it takes `channels`.

The multiband compressor's node (2.4.3) is unchanged. Its latency is fixed per instance,
so its fixed field is right.

### 3. The pitch shift's latency

The node wraps a stretcher at stretch 1 (`dhvani_stretcher_process` refuses any other).
- **Priming.** On its first block, or the first after `dhvani_stretcher_reset()`, the
  node primes the stretcher. The output then starts aligned, delayed by
  `latency_frames()` of that moment, with no gaps.
- **The latency it reports is the delay it has: frames in minus frames out** (priming's
  silence included). At stretch 1 that is exactly how late the output is.
- **Pitch changes keep it.** `latency_frames()` is an upper bound, and moves with the
  pitch. But the delay primed in was enough after every change measured:
  - primed at pitch 1 (1,025 frames, window 1,024), then −7, −12 or −24 semitones;
  - primed at +24 semitones (657 frames), then −24, where the bound reads 2,625.

  Were a change ever to need more, the next block would come up short. The gap would be
  silence, and the reported latency would grow with it.
- **A reset re-primes** at the latency of that moment, which makes a plan stale.
- **Finishing.** After `dhvani_stretcher_finish()` the node ignores its input and pulls
  the tail, then silence. Its finished query, `dhvani_stretcher_is_drained()` (new), is 1
  once every output frame is out, so `dhvani_graph_proc_is_finished()` follows.

## Verification

- **`tests/graph.tcyr`, `live_node_state`:** the queries, a negative latency, the
  finished flag, the stale plan (a moved latency, bypass, un-bypass), a recompile's
  compensation, the processor's finished flag following the query, and 0 bytes per
  `is_stale`.
- **`tests/graph_nodes.tcyr` (new), each node against its processor run directly, bit
  for bit:**
  - compressor at 256- and 37-frame blocks; keyed by a second source, and with no key;
  - limiter and saturator;
  - convolution, at 200-frame blocks against a 128-frame partition;
  - denoiser;
  - the oversampler with a saturator inside, at 2× and 4×, linear and minimum phase;
  - the pitch shift, running and draining;
  - the multiband compressor in its low-delay mode.

  Then:
  - each latency;
  - an impulse 79 frames late through the 2× linear oversampler, and exactly the
    reported latency late through the pitch shift at pitch 1;
  - the stale plan after an IR emptied, the denoiser's bypass, a graph bypass and a
    re-primed pitch shift;
  - a chain of every node, whose plan latency is the sum of theirs, and a cycle of it
    allocating 0 bytes;
  - a parallel dry path compensated by 639 frames.
- **`tests/stretch_rt.tcyr`:** `is_drained` before and after `finish()`, after the drain,
  after `reset()`, and for an empty stream.
- **Mutation check:** 25 mutants, 24 caught. They covered:
  - the graph's queries, the bypass rule, the negative clamp, the compile snapshot and
    the stale scan;
  - each node's input copy, key, channel state, live latency and stage;
  - the pitch node's priming, latency, drain and refusals.

  The survivor removed `is_drained`'s check of the finished flag. The output limit
  already implies it, since it is −1 until `finish()` sets it, so the check is gone.

## Consequences

- **A host that toggles bypass on a latency node** sees the plan go stale, and realigns
  its parallel paths by recompiling. Without that the compensation is off by the node's
  latency, as it always was with rust-old's graph.
- **Cost** (`BENCHMARKS.md`, 2.8.2): a node adds the copy of input 0 to its processor,
  and the graph adds its dispatch and output zeroing.
- **The dependencies.** `src/graph_nodes.cyr` draws on the graph and every processor it
  wraps. A suite that includes it needs them all. The processor modules themselves do not
  depend on the graph.
- **Not done, demand-gated:**
  - a latency-compensated bypass, where a bypassed node delays input 0 by its latency
    so the plan need not change;
  - a node form of the resampler: the graph runs at one rate;
  - the pitch shift at a stretch other than 1: its output length differs from its
    input's, which a fixed-block graph cannot carry.

## Amended in 2.8.3 (the 2.8.x close-out sweep)

The sweep found five places where this ADR or the nodes were wrong. Each fix has a
regression test that fails on the 2.8.2 sources.
- **The pitch shift's latency** (Decision §3 above was wrong).
  - Frames in minus frames out does not move when the pitch does, but the delay does: a
    change moves the output timeline. After 1 → 0.5 the output was 640 frames later than
    the node reported, and the plan did not go stale.
  - The node now reports the stretcher's `output_delay()` (ADR 009, 2.8.3): frames in minus
    frames out, plus how far the changes moved the timeline.
  - A pitch change now makes a plan stale. A lowering adds delay; a raise gives back what
    the input in hand allows, and glides in rather than leaving silence (ADR 009).
  - A host automating the pitch sees the plan go stale at the changes. Recompiling
    allocates, so following each change of an automation lane costs memory. Realign at
    control rate, or compensate the pitch path at the largest delay the automation reaches.
- **The pitch node's refusals.**
  - At a stretch other than 1 the node passes input 0 through undelayed. It now reports
    latency 0 then, and no longer primes the stretcher first.
  - With a graph of another channel count it passes input 0 through without priming.
  - In both cases it resets a stretcher that has audio in it (2.11.6). The stretch going from 1
    to 1.25 and back played what had been buffered before, 2,239 frames of it, out of silence.
  - After `finish()`, its latency keeps the value `finish()` saw while the tail drains. 2.8.2
    derived it from counters only the output side still moved, so it fell to 0. A plan read
    stale on every drain cycle, though the tail stays that late.
- **The multiband compressor's node.** The 2.8.2 text says its fixed latency "is right".
  It was not under the compressor's own bypass, which leaves buffers undelayed. The node
  now asks `latency_frames()` live, 0 while that bypass is on, as the denoiser's does. The
  table row reads: `dhvani_mbcomp_graph_node(mb)`, `latency_frames()` or 0 under its own
  bypass.
- **A node's latency reads as 0 .. `VEC_CAP_MAX`.** Two queries answering 2^62 in series
  wrapped the plan's total.
- **Compensation is reported, not applied.** As in rust-old, the processor delays no path.
  `compensation_delay()` gives the delay each path needs, for the host to apply. The
  Consequences above say a host "realigns its parallel paths by recompiling". Recompiling
  only brings the reported delays up to date, and the host still applies them. (Since 2.12.3 the
  processor can: ADR 026.)
- **Preconditions now stated.**
  - A node's latency is its processor's even when a wrong channel count makes the node
    pass input 0 through.
  - The convolution node's `channels` must be the graph's: given more, its first block
    allocates the extra channels' state, once.
  - The oversampler node counts the chain's latency, not the stage's. The saturator and
    the limiter add none.
- **Tests:**
  - `tests/graph_nodes.tcyr`, `sweep_2_8_3`:
    - the plan goes stale after a lowering;
    - an impulse after 1 → 0.5 → 1 comes out the reported latency late, to a frame;
    - stretch 1.25 gives latency 0, a pass-through impulse and no priming, and so does a
      channel mismatch;
    - a drain holds the latency and the plan stays current.
  - The 2.8.2 test that pinned "the lag holds, the plan stays current" across +24 → −24
    now asserts the delay grew and the plan reads stale.
  - `tests/graph.tcyr`: the clamp, with two 2^62 nodes in series and a compensated dry
    path.
  - `tests/multiband.tcyr`: the node under the compressor's own bypass.

### Leaving the graph's bypass restarts the node (a user decision, 2026-12-02)

- **The defect.** The graph does not run a bypassed node's processor, so its state froze.
  When the node left the bypass it replayed that state:
  - the convolution's tail;
  - the oversampler's and the denoiser's filter history;
  - the pitch shift's buffered frames;
  - the compressor's and the limiter's gain reduction from before the bypass.

  This is rust-old's graph behaviour too.
- **Now** `dhvani_graph_node_set_reset(node, fp)` (`src/graph.cyr`) gives a node a reset
  fn(state), and leaving the bypass (1 → 0, through the node or the plan) calls it. Setting
  the state a node already has calls nothing.
- **The node forms register:**
  - the compressor (plain and keyed) and limiter: their `reset()`;
  - the convolution: `reset()`;
  - the denoiser: its stream clear, keeping the noise estimate, as its own bypass does;
  - the multiband compressor: `reset()`;
  - the pitch shift: `dhvani_stretcher_reset()`, so the next block primes it again;
  - the oversampler: its chain. The stage runs the caller's processor, so
    `dhvani_oversampler_graph_node_set_stage_reset(node, rfp)` (new) names the stage's
    reset, for example `dhvani_lim_reset`. The saturator has no state and needs none.
- **Tests:**
  - `tests/graph.tcyr`: the reset is called on 1 → 0 only, through the node and the plan;
    never for a node without bypass support; and not after it is removed.
  - `tests/graph_nodes.tcyr`: silence after un-bypass is exact zeros for the convolution,
    denoiser, oversampler and pitch nodes. The compressor, limiter and oversampled limiter
    then give a fresh processor's output, bit for bit, where 2.8.2 applied the stale gain.
    `set_bypass(0)` while running restarts nothing.
  - Each fails on the 2.8.2 sources. A mutation check of 13 mutants (the hook, its
    guards, each registration and the stage setter's type check) caught all 13.

