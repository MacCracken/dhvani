# ADR 028: Forms that take the Allocator their memory comes from

## Status
**Accepted** (2026-12-31, 2.12.8), for buffers, the clock, the limiter, the graph with its nodes, and the resamplers. The
other constructors wait for somebody who needs them.

## Context

dhvani takes its memory from `alloc()`, which never gives any back. That suits a program that builds its processors once. A game
makes sounds all the time: kiran takes a resampler for each film, buffers for each sound that is read at another rate, and a
whole engine again when the device changes. It led `alloc()` into an arena for each sound with `alloc_push` and reset the
arena at its end. But `alloc_push` refuses for good once the program has started a thread, by the stdlib's design, and kiran
has a job pool. It filed
[the issue](../development/issues/2026-12-30-constructors-that-take-an-allocator.md).

## Decision

1. **`..._a(al, ...)` beside the constructor,** the Allocator first, as in the stdlib, hisab, shabda and shravan 2.12.8. The name
   without `_a` calls it with `default_alloc()`, so `alloc_push` works on it as before.
   - `buffer`: `dhvani_buffer_from_interleaved_a`, `_silence_a`, `_clone_a`, `_mix_a`, `_resample_linear_a`, and
     `dhvani_pool_new_a`;
   - `clock`: `dhvani_clock_new_a`, `dhvani_clock_with_tempo_a`;
   - `limiter`: `dhvani_limparams_new_a`, `dhvani_limparams_default_a`, `dhvani_lim_new_a`;
   - `graph`: `dhvani_graph_new_a`, `dhvani_graph_node_new_a`, `dhvani_graph_compile_a`, `dhvani_graph_proc_new_a`;
   - `graph_nodes`: all twenty nodes, `dhvani_<what>_graph_node_a`. The processor inside keeps to its own memory;
   - the resamplers: `dhvani_resample_sinc_a`, `dhvani_resample_multistage_a`, `dhvani_resample_multistage_min_phase_a`,
     `dhvani_resampler_new_a`, `dhvani_resampler_new_min_phase_a`.
2. **All of it comes from `al`,** the result and what is needed on the way. What an object takes later comes from the same one,
   which it keeps: a graph for its tables and the plans compiled from it, a processor for its buffers, delay lines and swap
   handles, a pool for the buffers it makes when it is empty. A streaming resampler takes nothing later.
3. **No global holds an Allocator.** Two threads can build at once, each from its own. Nodes and processors still take a number
   each from one counter, so make those on one thread or under a lock, as before (ADR 024).
4. **A refused allocation is 0, or an error,** with `_a` and without. Four constructors of these modules and
   `dhvani_graph_compile` could still end the process.
5. **`dhvani_graph_compile_a(al, graph)` takes an Allocator that need not be the graph's,** for a host that compiles a graph again at
   each change and wants the last plan's memory back. A plan has to live until a cycle has taken in the next one.

## Consequences

- **Positive:** a sound's memory comes back with the reset of its arena, whatever threads run.
- **Positive:** no output changes. The two streaming suites, the graph's and the resamplers' pass as they were.
- **Negative:** what is needed on the way stays in `al` until the reset. An offline resampling leaves its filters and the buffers
  between its stages there, as it left them on the heap. Nothing is given back piece by piece, so an arena is the Allocator for this.
- **Negative:** each constructor has two names.
- **Neutral:** the graph, its processor, a swap handle and a pool have one field more.

`tests/allocator.tcyr` runs each form against the one without `_a`, out of bytes that arrive full of junk: the same bits, and
`alloc_used()` stands still. Then it refuses each request in turn, alone and with all after it.

## Alternatives considered

- **A module-wide "current Allocator",** set around a call. Two threads would share it, which is what stops `alloc_push`.
- **All 74 modules at once.** Some sixty constructors more, and nobody has asked. The helpers below them take an Allocator now
  (`dh_vec_zeros_a`, `dh_vec_room_a`, `dh_buffer_make_a`), so each is a few lines.
