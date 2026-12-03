# ADR 019: Graph nodes report live state, and the streaming processors get node forms

## Status
**Accepted** (2026-12-02, 2.8.2). This is the third item of the 2.8.x "live path" line
(`roadmap.md`). It amends ADR 003 (the graph) and ADR 005 (the graph's divergences), and
each wrapped processor's ADR: 009 (the real-time pitch shift), 010 (the denoiser), 011
(the multiband compressor's node, tested in its low-delay mode) and 018 (the oversampler
and the saturator).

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
  channel count), since every processor leaves a refused buffer untouched;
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
