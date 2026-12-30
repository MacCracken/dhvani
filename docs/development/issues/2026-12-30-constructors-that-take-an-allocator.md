# Memory that can be given back: constructors that take an Allocator

**Status:** open.
**Placement:** unpinned. garjan has the same on its roadmap for 3.0.0 ("Allocator ownership in the API").
**Discovered:** 2026-12-30, sound in kiran (phase 7.1).
**Severity:** Medium for a program that runs for hours and has threads.
**Affects:** dhvani 2.12.5 (tag `2.12.5`), `dist/dhvani-core.cyr`.
**Needed by:** kiran 2.0.0. It has a stand-in (`src/mix.cyr`, `_kiran_heap_open`, `UPSTREAM(L33)`).

## Summary

kiran takes buffers, a limiter, a graph and the resampler from dhvani: some once for each engine, and the resampler for each file that is read at another rate. All of it comes from `alloc()`, which keeps everything until the program ends. A game makes such things all the time.

kiran leads `alloc()` into an arena for each sound with `alloc_push`, and gives the arena back at the end of the sound. That works until the program starts its first thread: from then on `alloc_push` refuses for good, by the stdlib's design, and every sound stays in memory. kiran has a job pool, so a game that uses it is in that state from its first second.

## What would do

An `_a` form of the constructors, `..._new_a(al, ...)`, that draws all it needs from `al`, as the stdlib, hisab and shabda have it. The present ones would call it with `default_alloc()`. What a synth or a buffer takes later, while it runs, has to come from the same one.
