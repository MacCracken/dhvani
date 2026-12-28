# ADR 026: Latency compensation, applied per connection

## Status
**Accepted** (2026-12-27, 2.12.3). The fourth of the mixer building blocks (`roadmap.md`, the 2.12.x line), in
`src/graph.cyr`. It amends ADR 003 (the processor), ADR 005 and ADR 019, which say that the processor delays
no path. That is still so unless it is asked to.

rust-old reports compensation delays and applies none. The reference is the graph without its latencies: with
every path into every node held back to the latest, the output has to be what that graph gives, once, late by
the plan's total.

## Context

A late node beside a dry path smears the sum of the two. The denoiser at its default window is 1,023 frames
late, 21 ms, which is heard as an echo, and a convolution or an oversampler combs. The plan has said by how
much since rust-old, and left the delay to the host. Two things kept a host from it:

- **`dhvani_plan_compensation_delay(plan, id)` holds one delay a node.** A node that feeds two paths can need two.
  With 100 frames needed into one and 40 into the other it answers with whichever was worked out last.
- **The delay belongs between two nodes,** where a host has no place to put one but a node of its own, which
  changes the graph for each latency that moves.

## Decision

| call | |
|------|---|
| `dhvani_plan_connection_delay(plan, from, to)` | how long what goes from `from` into `to` has to wait |
| `dhvani_graph_proc_set_compensation(proc, on)` | 1: the processor makes it wait. Off in a new processor |
| `dhvani_graph_proc_is_compensated(proc)` | 1 or 0 |

1. **Each connection waits for the latest input of the node it goes into.** Compile works the delays out from
   the latencies it reads, beside the old call, which stays as rust-old has it.
2. **What is kept is a node's past output, not a connection's.** A node that something waits for has one ring,
   as long as its longest connection needs, and each connection reads it at its own delay.
3. **The setting is the processor's.** It has the format, the buffers and the thread, and a plan stays a plan. With it
   off, nothing is kept and the output has the bits it had.
4. **A node that is in the next plan too keeps its ring,** known by the node's pointer. A host that compiles
   its graph again while it plays, as aethersafta does, hears nothing of it where no latency moved. Where a
   delay grows, the ring's own past fills it, as far as it goes back.
5. **Where there is no past, there is silence:** a path begins to wait when compensation is turned on, when a
   latency first appears beside it, or when its node is new. A ring that was put aside is cleared before
   it is used again.
6. **The delays are the plan's,** so they hold until a compile. `dhvani_plan_is_stale()` says when to, as
   before.
7. **Memory:**
   - the first cycle after a swap, or after the setting is turned on, makes what is missing. No other
     cycle allocates;
   - rings and blocks that a plan does not need are kept for the next that does, and a ring is a
     power of two long, so a latency that creeps up a frame at a time takes few new ones;
   - with no memory for a delay the cycle answers 0 and runs no node, and the next one tries again. A cycle
     whose output buffer is refused already did so.
8. **The key of a keyed compressor waits like any other input,** so it stays with the signal it goes with.

## Verification

- **`tests/graph.tcyr`,** 96 assertions more:
  - nodes that are pure delays, so the right output is known in closed form: the source times the
    number of paths to the end, late by the total. 150 random graphs, and latencies round the block's
    length and the ring's;
  - swaps: nothing moved, a delay that grows, shrinks, goes and comes back; on and off while it plays;
  - 0 bytes a cycle, and 0 over 100 swaps between two plans; refused memory; one node under two ids; a node
    that gives short blocks; formats with nothing in them.
- **`tests/graph_nodes.tcyr`:** a tone through the convolution, less the same tone past it, is under 1e-12 from the
  first block, where it is over 0.4 uncompensated. The oversampler, the denoiser's bypass and a keyed
  compressor against the same calls made by hand.
- **`tests/dhvani.fcyr`, `waits`:** graphs whose latencies, connections, bypasses and setting change while they play.
  Every node checks each input against all that its source ever put out. 40,000 graphs agreed. Ten faults
  planted in the code were each found in the first round.
- **Mutation check:** 135 mutants of the lines added: 127 caught. Of the other 8, five are equivalent, two change
  an answer that nothing reads, and one moves a limit that only a delay line of 2 GB would reach.
- Both graph suites also pass as aarch64 code, under qemu.

## Consequences

- **Positive:** a late node can stand beside a dry path, and one call lines them up.
- **Negative:**
  - the whole output is as late as its latest path. A host that plays live turns it on for that reason or
    leaves it off;
  - a delay that changes jumps to its new place in the path. So does the late node that caused it;
  - a plan that has gone stale is lined up for the latencies it was compiled with.
- **Neutral:**
  - `dhvani_plan_total_latency()` is the latest of all the graph's ends. The output is the last node's, which is as
    late as that only when no other end is later;
  - it costs 5.7 k instructions for a stereo block of 512 frames that waits, and about 12 a node when it is
    off (`BENCHMARKS.md`).

## Alternatives considered

- **A delay node the host puts in.** The graph would change with each latency that moves, and the node would
  have to be told apart from the host's own.
- **A ring for each connection.** The same audio is kept once for each, and a new connection from an old node
  would have no past.
- **Rings in the plan,** made by compile off the render path. The plan does not know the format, the free-less
  allocator would keep every plan's, and each swap would copy them.
- **Following the latencies live,** without a compile. The delays would move in the middle of a stream whenever
  a node answered another number, and a plan already says when it is stale.

## Not done

- **A crossfade when a delay changes.** The late node's own output jumps there as well.
- **A bypass that keeps a node's latency** (ADR 019), so that bypassing a late node would need no compile.
