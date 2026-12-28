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
4. **What was held goes on over a swap** *(2.12.4; it was known by the node's pointer alone)*. A node is known by a
   number that it gets when it is made, so make all nodes and processors on one thread. Its address will not do: a
   graph built again in the same arena has other nodes at the old addresses. A path gets the ring of:
   - the same node under the same id;
   - else the same node, unless that node is still there under the ring's own id: a host may number its nodes by
     their place, and one node may be there twice;
   - else the same id, when the ring's node is gone: aethersafta makes every node anew under the old ids each
     time it changes its graph. What is in flight plays out, as it would in a delay between the two. So an id has
     to stay with its source, and a host that numbers by place keeps the node objects.

   So a recompile where no latency and no connection moved is not heard. Where a delay grows, the ring's own
   past fills it, as far as it goes back.
5. **Where there is no past, there is silence:** a path begins to wait when compensation is turned on, when a
   latency first appears beside it, when its node is new, or when nothing waited for its node before. The last
   is what taking an insert out of a held path does, or putting one in. A ring that was put aside is cleared
   before it is used again. Turning compensation off and on clears them all, for a graph that is to start with
   nothing of the last one's.
6. **The delays are the plan's,** so they hold until a compile. `dhvani_plan_is_stale()` says when to, as
   before.
7. **Memory:**
   - the first cycle after a swap, or after the setting is turned on, makes what is missing. No other
     cycle allocates;
   - rings and blocks that a plan does not need are kept for the next that does, and a ring is a
     power of two long, so a latency that creeps up a frame at a time takes few new ones;
   - so a swap allocates when a node has to wait longer than its ring and every spare one are long, when the nodes
     and the connections that wait need more blocks together than were ever made, or when there are more nodes, more
     connections that wait, or more inputs into one node, than there was room for. It is not only when the longest
     delay grows;
   - with no memory for any of it the cycle answers 0 and runs no node, and the next one tries again *(2.12.4:
     where an output buffer was refused, the nodes before it had run, and ran again)*.
8. **The key of a keyed compressor waits like any other input,** so it stays with the signal it goes with.
9. **A held block says what its source's said** *(2.12.4)*. One marked with another rate, or with fewer channels
   than the graph's, comes out marked so, once every frame in it has the same marks: a mono key drives its
   compressor whether it waits or not, and a mixer leaves out what it would have left out. In a block that is
   part one and part the other, only the frames in the graph's format are there. When a source changes its marks,
   what still waits under the old ones is silence: a ring keeps one set of them. Silence also stands for the frames a
   source does not claim, and for a block with more channels than the graph's, which a ring has no room for.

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

## Amended in 2.12.4 (the 2.12.x close-out sweep)

The sweep found decision 4 wrong for the consumer it named, and these faults:
- **A graph built again from new nodes lost every held path** for as long as it waits, 1,023 frames beside a
  denoiser, with no latency moved. Decision 4 has the rule now.
- **One node under two ids** could be given the other id's past over a swap, so a source just taken out was heard
  again.
- **A table past 16 places ended the process** when it was refused memory, where the cycle should answer 0. Every
  table gets its room before anything moves, and the pools have room for all that was ever made, so turning
  compensation off allocates nothing either. A plan whose tables are refused stays pending.
- **Every refused try cost 152 bytes,** of a memory that was already short. It costs none.
- **A cycle refused an output buffer had run the nodes before it.** They ran again in the next, so two sources in step
  were a block apart from then on, and what a live one had queued was gone. Every buffer is made before the first
  node runs.
- **A held block had the processor's header, not its source's:** decision 9.
- **A node's own storage stayed in the processor's buffer.** The next cycle's header could claim more than it held,
  and each swap dropped the buffer and made another. The processor puts its own samples back before each use.
  Storage that a node puts into its output counts for that cycle, so it has to do so in every one, and what it finds
  there stays the processor's.

A swap's search for the old rings goes through them once in each of the three steps, and looks for each behind the
last one found. That is linear in the nodes while the paths that wait keep their ids, nodes and order. At worst it is
the paths that waited times the nodes. A desk of 100 paths that wait, built again from new nodes, takes 2.0 M
instructions for that cycle, against 4.8 M in 2.12.3, which lost every path.

**Verification:** `tests/graph.tcyr` has 453 assertions now. The fuzz harness's `waits` part has nodes that are made anew,
move from id to id, stand on two places and mark their blocks for one cycle or for good, and refuses memory at any
allocation. Its model says whose past each path has and what each block is marked with. Of 22 faults planted in
the graph and its nodes, it finds 21, and `tests/graph_nodes.tcyr` the other.
