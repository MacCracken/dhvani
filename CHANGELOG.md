# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [2.12.11] — a peak that is the target

salai's port asked for it. No signature, dependency or toolchain changes; cyrius 6.7.24, and 6.7.23 or newer for a consumer.

### Changed

- **`dhvani_dsp_normalize` rounds once** (ADR 029): the peak is the target to the last bit, and every other sample the f64 nearest to
  `sample * target / peak`. It rounded the gain first and then each sample. Of 27,000 samples a quarter were not the nearest, and 406 of
  3,000 peaks missed their target. Samples move by a unit in the last place; whoever holds their bits has to renew them.
- It takes 17 ns a sample in place of 4 (a busy host): 1.7 ms for a second of stereo at 48 kHz.
- **`dist/dhvani.deps` and `dist/dhvani-core.deps` name one stdlib leaf more, `math`,** for its fused multiply-add. `cyrius deps` takes it
  from there.

### Tests

**89 suites, 9,423 assertions, all green headless:** +13, in `dsp`. Seven faults planted in the function and its kernel are all found.
`dsp` passes on aarch64 (qemu) and Windows (wine) as well, and the bundle gate on all three.

## [2.12.10] — the notices of the codecs

No change in dhvani's own code: both bundles differ from 2.12.9's in their version line alone. cyrius 6.7.24, and 6.7.23 or newer for a
consumer.

### Added

- **`LICENSE-THIRD-PARTY`,** in the repository and as a file of the release, beside `LICENSE-CMUDICT`. ⚠ **A program built with dhvani has
  to bring it along,** and the GPL's text, in its documentation or beside it. It holds shravan's audio codecs, which are ported in part from
  libopus, libFLAC, FFmpeg and others, and their licenses ask for that. dhvani did not say so, and its own release went out without them.
- **`LICENSE`,** the GPL's text, is a file of the release too.
- `scripts/check-notices.sh`, in CI: `LICENSE-THIRD-PARTY` is that of the shravan in `lib/`, word for word.

### Changed

- **shravan 2.12.7 → 2.12.11, nidhi 2.3.1 → 2.3.2.** A consumer moves its own tags of the two in the same step. In shravan an AAC file with
  noise in it decodes to the same samples each time, which are not those of 2.12.7, an Ogg file with Vorbis is refused as such, and
  decoding an MP3 or AAC file leaves less memory behind. **On Windows its codecs work:** a program that loaded a sample there did not
  compile, for an `is_err` that Windows lacks, and that warning is gone.

### Tests

**89 suites, 9,410 assertions, all green headless,** as in 2.12.9; no suite changed. The program goes from 8,758,792 to 8,775,536 bytes, all
of it shravan's.

66 files went through nidhi and the sampler bridge, with 2.12.9's dependencies and with these. 48 give the same samples, and 5 are refused
by both. The 13 AAC files with noise differ, and now each gives the same samples at every decode. On aarch64 (qemu) and Windows (wine) the
nine files tried there give the results of x86_64.

## [2.12.9] — a resampler that begins anywhere

One call more, for kiran, a game engine, which brings a sound to its rate page by page, in the order in which they are heard. No name goes, no
signature changes, and no output does. No dependency or toolchain change (cyrius 6.7.24, and 6.7.23 or newer for a consumer).

### Added

- **`dhvani_resampler_seek(self, frame)`** ([ADR 017](docs/decisions/017-multistage-resampling.md),
  [issue](docs/development/issues/2026-12-31-a-resampler-that-begins-in-the-middle.md)). The streaming resampler goes on as if all input
  before `frame` had been pushed and its output pulled. It returns the number of the first output frame that only depends on input
  from there on. From that one the output is that of one whole run, bit for bit, for any two rates and for seeks in any order, back,
  ahead and past the end. It takes 0 bytes and a few additions, however far it goes.

  ```cyrius
  # output frames j on, without what is in front of them
  var from = j * 44100 / 48000 - dhvani_resampler_latency_frames(r);
  if (from < 0) { from = 0; }
  var at = dhvani_resampler_seek(r, from);    # j at the most
  # push the input from frame `from` on; the first frame that pull() gives is `at`
  ```

  - `dhvani_resampler_seek(r, 0)` is `dhvani_resampler_reset(r)`.
  - Nothing changes, and an error is returned, for a frame below 0 (`DHVANI_ERR_INVALID_PARAMETER`) or past the instance's limit
    (`DHVANI_ERR_DSP`).
  - **Not for the low-latency resampler** (`dhvani_resampler_new_min_phase`) between two rates, but for frame 0. Its filters are recursive, so each
    output frame depends on all input before it. It answers `DHVANI_ERR_INVALID_PARAMETER`.
  - `dhvani_resampler_prime` is for the start of a stream, and refuses after a seek past it.

### Tests

**89 suites, 9,410 assertions, all green headless** (2.12.8: 88 / 9,359), +51: `resample_seek`, 49, and one in each of the two bundle suites.
477 seeks over 26 pairs of rates, from whatever state the resampler was in, against the offline output. The frame that is returned is
the first: with other input in front of `frame` the one before it is another, and none from it on. 138 years into a stream the frames
are those near its start. 15 faults planted in copies, all caught.

## [2.12.8] — memory that can be given back, and a resampler that keeps its weights

Two things that kiran, a game engine, found. No name goes, no signature changes, and no output does: every suite passes as it was. No
dependency or toolchain change (cyrius 6.7.24, and 6.7.23 or newer for a consumer).

### Added

- **Forms that take an `Allocator`,** `..._a(al, ...)` as in the stdlib
  ([ADR 028](docs/decisions/028-an-allocator-in-the-constructors.md),
  [issue](docs/development/issues/2026-12-30-constructors-that-take-an-allocator.md)). All they need comes from `al`, and what
  the object takes later too. `alloc_push` does the same only until a program starts its first thread.
  - Buffers: `dhvani_buffer_from_interleaved_a`, `dhvani_buffer_silence_a`, `dhvani_buffer_clone_a`, `dhvani_buffer_mix_a`,
    `dhvani_buffer_resample_linear_a`, `dhvani_pool_new_a`.
  - `dhvani_clock_new_a`, `dhvani_clock_with_tempo_a`, `dhvani_limparams_new_a`, `dhvani_limparams_default_a`, `dhvani_lim_new_a`.
  - The graph: `dhvani_graph_new_a`, `dhvani_graph_node_new_a`, `dhvani_graph_compile_a`, `dhvani_graph_proc_new_a`, and all twenty
    `dhvani_<what>_graph_node_a`.
  - The resamplers: `dhvani_resample_sinc_a`, `dhvani_resample_multistage_a`, `dhvani_resample_multistage_min_phase_a`,
    `dhvani_resampler_new_a`, `dhvani_resampler_new_min_phase_a`.

  ```cyrius
  var arena = arena_allocator(0x100000);
  var r = dhvani_resampler_new_a(arena, 44100, 48000, 2, DH_RESAMPLE_GOOD, 1024);
  # ... the film plays ...
  reset_via(arena);    # the resampler is gone, and its memory is back
  ```

  The other constructors have no such form yet.

### Fixed

- **A refused allocation ended the process** in `dhvani_clock_new`, `dhvani_clock_with_tempo`, `dhvani_limparams_new` and
  `dhvani_lim_new`, and could in `dhvani_graph_compile`. They answer 0. `dhvani_lim_new` answers 0 for null parameters as well.

### Performance

- **The streaming resampler takes a quarter of the time from 44.1 to 48 kHz**
  ([ADR 017](docs/decisions/017-multistage-resampling.md),
  [issue](docs/development/issues/2026-12-30-the-streaming-resampler-works-out-its-weights-for-each-frame.md)). It worked out the
  weights of its filter for each frame, though they come again every 160. It keeps a row for each phase now, where they are at most 1 MB,
  and its sums are shorter. The samples are the same, bit for bit. A block of 1,024 frames through `dhvani_resampler_process`, GOOD, in
  millions of cycles, on a Ryzen 7 5800H, least of 7 alternated runs at a load of 6:

  | | 2.12.7 | 2.12.8 | |
  |---|---:|---:|---:|
  | 44.1 → 48 kHz, stereo | 6.41 | 1.51 | 4.2× |
  | the same, mono | 4.63 | 1.06 | 4.4× |
  | the same, six channels | 13.55 | 4.08 | 3.3× |
  | 48 → 44.1 kHz, stereo | 5.87 | 1.38 | 4.2× |
  | 22.05 → 48 kHz, stereo | 7.33 | 2.47 | 3.0× |
  | 768 → 44.1 kHz, mono | 0.55 | 0.34 | 1.6× |
  | 44.1 → 48 kHz, low latency, stereo | 2.71 | 1.89 | 1.4× |
  | 44.1 → 47.999 kHz, too many phases for rows | 9.70 | 8.61 | 1.1× |
  | 48 → 96 kHz, no fractional stage | 1.21 | 1.25 | 1.0× |
  | `dhvani_resampler_new`, 44.1 → 48 kHz | 10.85 | 11.56 | 0.9× |

  The rows take memory: 200 KB for 44.1 → 48 kHz GOOD.

### Tests

**88 suites, 9,359 assertions, all green headless** (2.12.7: 87 / 8,798): `allocator`, +561. Each form with `_a` gives the bits
of the one without, out of bytes that arrive full of junk, while `alloc_used()` stands still. Then each request is refused in turn,
alone and with all after it: an error each time. The rows are compared with the offline resampler, which has none.

## [2.12.7] — speech without a dictionary in memory

A dependency release. No source module changes, and both bundles have the code they had.

### Changed

- **`shabdakosh` 3.4.0 → 3.5.0 and `shabda` 3.4.0 → 3.6.0.** An English engine no longer loads the dictionary: each word is looked up in
  the program's own data. A program that speaks takes 5.7 MB where it took 20.0, and its engine is ready in 1 ms, from
  33 ms on the same busy machine. What it says is the same.
  - A conversion whose memory is refused returns an error (`shabda_err_out_of_memory`). It ended the process.
  - **For a consumer that declares `shabdakosh` or `shabda` itself:** move both. shabda 3.6.0 does not build with shabdakosh 3.4.0.

## [2.12.6] — more than twice as many words to speak

A dependency release. No source module changes, and both bundles have the code they had.

### Changed

- **`shabdakosh` 3.3.0 → 3.4.0 and `shabda` 3.3.0 → 3.4.0.** The dictionary has 22,985 words, 10,617 before. "heard", "eyes" and
  "nothing" were missing, and shabda guessed them from their spelling. In 31 texts that had no part in choosing the words, 1.2 %
  of the running words have a wrong sound, from 7.4 %. Text that needs only the earlier words sounds as it did.
  - A program that speaks grows by about 0.43 MB, and makes its engine in 22 ms where it took 8 ms.
  - **For a consumer that declares `shabdakosh` or `shabda` itself:** move both to 3.4.0, or it keeps the earlier words.
- **`hisab` 3.6.0 → 3.6.1:** its FFT is about 2.5 times as fast with the same bits.

## [2.12.5] — a core bundle that needs only abaco

A second bundle beside the first, for a program without dhvani's synthesis, voices, sampler, acoustics and sound card. In the
Rust crate those were optional features. `dist/dhvani.cyr` has the code it had, and no source module changes, so every
function gives the bits it gave. No dependency or toolchain change (cyrius 6.7.24, and 6.7.23 or newer for a consumer).

### Added

- **`dist/dhvani-core.cyr` (`[lib.core]`, ADR 027):** 65 of the 74 modules, which are the Rust crate's default features
  (`simd`, `dsp`, `analysis`, `midi`, `graph`). It needs abaco and no other sibling, and compiles without a warning on x86_64,
  aarch64 and Windows. `dist/dhvani.cyr` gives 50 warnings of undefined functions with abaco alone, and 11 in a program with
  the libraries of a game's sound. It leaves out `synthesis`, `sampler`, `voice_synth`, `g2p`, `creature`, `environment`,
  `mechanical`, `acoustics` and `playback`. Include one of the two bundles, never both. For kiran and jalwa, neither of which
  has used it yet; all that jalwa calls is in it.
- **`scripts/bundle-gate.sh`,** in CI as well. It checks that `dist/` is current, that both bundles hold the same modules
  but for those nine, and that a project outside this repo compiles with abaco alone, without a warning, and passes the
  bundle suite, on all three targets.

### Known limits

- **`cyrius deps` brings all of dhvani's siblings with either bundle.** With the core and abaco that is 18.9 MB of source in
  a consumer's `lib/`, where 4.8 would do, and with a game's sound libraries 17.7 where 13.5 would do. They also bring
  warnings of their own, one on Linux and up to four on Windows, so a program that takes the core this way has those. A
  consumer can't refuse them on cyrius 6.7.24. dhvani could leave them out, but then the full bundle's users would have
  to declare them: that is on the roadmap (item 5), not in a patch release.

### Docs

- ADR 006 is amended: abaco alone was enough to link the bundle, but not without warnings. abaco's own unused helpers, which
  the manifest and two documents blamed for warnings, give none.
- The README and the guides say which bundle to take.

### Tests

**87 suites, 8,798 assertions, all green headless** (2.12.4: 86 / 8,758), +40: `bundle_core`, the checks of `bundle` on the new
bundle. Both now include `tests/bundle_surface.cyr`. `bundle_core` also passes as aarch64 code under qemu and as a Windows
program under wine, where no earlier entry records a dhvani suite. Six faults planted in a copy, among them a wrapper left in
the core and a name that goonj has, each fail the gate.

## [2.12.4] — the sweep that closes the mixer line

The last release of the 2.12.x line: an audit of everything 2.12.0 to 2.12.3 added, and its repairs. Three rounds of
review read the new code, attacked it with programs of their own, and then attacked the repairs. No function is
removed and no signature changes. Sound buffers and ordinary settings give the bits they gave, but where an entry
below says so. No dependency or toolchain change (cyrius 6.7.24, and 6.7.23 or newer for a consumer).

### Fixed — what could be heard

- **A source that joined a playing mixer was heard at nearly full level for a block,** muted or not: its place ramped
  from the 1.0 it was made with. It starts at the gain set for the place. So do the gain and pan nodes after a block in
  which nothing was heard, and all three when a swap brings back a node that it had left out (ADR 024).
- **A graph built again from new nodes lost what its compensated paths held:** beside a denoiser at its default
  window every other path fell silent for 1,023 frames. aethersafta builds its graph that way at each change. A path
  goes on by its node, or by its id when the node is gone (ADR 026). A node is told apart by a number of its own, so
  a graph built again in the arena of the last one is right too.
- **One node under two ids** could be given the other id's past over a swap, so a source just taken out was heard
  again.
- **`dhvani_buffer_mix()` played the samples behind a short block's frames,** and `dhvani_convert_mono_to_stereo()`
  copied them. So did every graph node but the mixer, and the PCM conversions, and the peak, RMS, loudness and mono
  spectra measured them. All go by the frames the header claims.
- **The multiband compressor's node stopped when its source was gone,** and played what it held, up to 383 frames, when
  another came. It goes on with silence, as the other nodes do.
- **The de-esser took every channel past those it was made for as sibilance.** One made for mono turned a stereo signal
  down by its full reduction.
- **A cycle that was refused memory for a buffer had run the nodes before it,** and ran them again in the next, so sources
  in step came apart for good. No node runs in a cycle that answers 0.

### Fixed — memory

- **With none left on the render path,** the reverb wrote its block over whatever was behind an empty vec, the de-esser
  and a graph of more than 16 nodes ended the process, and the convolver crashed. The effects leave the block as it is,
  and the graph answers 0. The next block tries again, and a refused try wastes no memory.
- **Off it,** 34 calls that make or measure a buffer, or make a processor or change one, went wrong on one refused
  allocation or another, most of them by a crash. One refused row of the offline stretch gave a buffer of wrong
  samples and wrote past another. They answer 0 or an error, with what they work on as it was (ADR 005).
  `dhvani_graph_compile()` can still end the process, but does not answer a plan that lacks a table.
- **`dhvani_buffer_mix()` took 134 MB** for two buffers of 100 samples whose headers claimed −3 channels. A header with
  channels outside 0 .. 1,024 or a rate outside 0 .. 768,000 is refused, there and in `crossfade`, `resample_linear`,
  `resample_sinc` and the multistage resamplers. The channel maps, `routing_apply`, `crossfade` and `capture_from_pcm`
  refuse before they allocate.
- **A node that put storage of its own into its output** cost the processor a buffer at every swap, for good.
- **`dhvani_conv_ensure_channels()`, for a channel more,** makes one allocation, so a node made for fewer channels than its
  graph takes no memory where there is none to spare. It threw away what it had got, block after block.

### Changed

- **`dhvani_mixer_graph_node`, the gain and the pan node:** when a gain set takes effect without a glide, as above.
- **`dhvani_graph_proc_set_compensation`:** whose past a path has over a swap. An id has to stay with its source, or the
  nodes have to be kept. A graph that is to start with nothing of the last one's: turn it off and on.
- **A node's output comes with the graph's header and the processor's own samples on it, every cycle.** Storage that a
  node of yours puts there counts for that cycle, so put it there in each, and do not keep what you found.
- **Nodes and processors take a number each from one counter,** so make them all on one thread, or under a lock. A gain,
  pan or mixer node belongs to one processor at a time: swapped into another, it starts at the gains set.
- **New answers for a refused allocation:** `dhvani_graph_add_node`, `dhvani_graph_connect`, `dhvani_eq_add_band`,
  `dhvani_eq_set_params`, `dhvani_pool_release`, `dhvani_conv_ensure_channels` and `dhvani_conv_set_ir` can answer
  `DHVANI_ERR_OTHER`, where they answered 0 or ended the process. `dhvani_loudness_compute_lra` answers −1.0.
- **`dhvani_buffer_mix()` and `dhvani_ops_crossfade()`** no longer take a buffer whose rate is past 768,000, which the
  offline stretch and pitch shift do keep.

### Corrections to earlier entries

- **2.12.3:** a swap can allocate for less delay than before, when another node is the one that waits. "A node that is
  in both keeps its past output" held only for a host that keeps its nodes. A node waiting for the first time starts in
  silence, which a taken-out insert makes happen too.
- **2.12.2:** the old noise gate cuts 200 holes a second into that tone, not 201. "Its bits on a mono buffer" needs a range
  of +Inf and finite samples.
- **2.12.1:** an input node needs its silence right before a live source's first block, one graph block of it. The guide
  had none. When a source leaves a mixer, setting the later ones' gains again is not enough: use a gain node for each.
- **2.12.0 to 2.12.3:** the cycle figures were taken on a busy machine, some of them at nearly twice their value. Four
  moving stereo inputs take 0.2 % of a block's time, not 0.3 %. `BENCHMARKS.md` has them again.

### Docs

- ADRs 003, 005, 019, 023, 024, 025 and 026 are amended, and the guides, the threat model and some 50 comments that
  the audit found untrue are corrected. `tests/refused_memory.tcyr` is in the testing guide.

### Tests

**86 suites, 8,758 assertions, all green headless** (2.12.3: 85 / 8,111), +647: `graph` 275 → 453, `graph_nodes`
305 → 467, `buffer` 141 → 223, `gate` 181 → 244, `refused_memory` 40 (new), and 122 more in 14 other suites.

- **Every fix has a test that fails on the code before it.** `tests/refused_memory.tcyr` is new: it refuses 34 calls each
  allocation they make, that one alone and with all after it. On 2.12.3 every one of them goes wrong.
- **The fuzz harness** drives what it could not tell apart before: sources that join, leave and come back, nodes made
  anew or moved from id to id, blocks marked with other formats, and memory refused at any point. Of 22 faults planted in
  the graph and its nodes it finds 21, and a suite the other.
- **502 mutants of the changed lines** of the graph, its nodes and the convolver, and of every new memory check: 408 caught.
  The other 94 were read one by one. They are memory checks that one suite misses and another covers, and changes that
  nothing can observe or that only cost time or memory.
- **The test files are clean:** 73 lines were too long and 44 helpers had no comment, and `cyrius audit` exits 1 for either.
  It did for 2.12.2 and 2.12.3, with every test green. It exits 0 now.
- jalwa's four suites pass with this bundle and no change. The changed suites also pass as aarch64 code, under qemu.

### Benchmarks

108 of 120 rows are within 0.002 % of 2.12.3, in instructions. `dhvani_buffer_mix()` takes 2.9 % more on four stereo
buffers, a mixer node and a held path 1 %, and every other row stays within 0.4 %. The cycle that swaps in a graph of
100 waiting sources, built again from new nodes, takes 2.0 M instructions where it took 4.8 M.

## [2.12.3] — paths that arrive together

The fourth release of the 2.12.x line. A late node beside a dry path smears the sum of the two: the denoiser is
1,023 frames late at its default window, 21 ms, which is heard as an echo. A graph's plan has always said how
long the other paths should wait. Now the processor can make them. It is off unless it is asked for, and then
every output has the bits it had. No function is removed and no signature changes. No dependency or
toolchain change (cyrius 6.7.24, and 6.7.23 or newer for a consumer).

### Added — latency compensation (`src/graph.cyr`, ADR 026)

- **`dhvani_graph_proc_set_compensation(proc, 1)`** holds back every path that is ahead of another where they
  meet, so all of a node's inputs are equally late. Any other value turns it off.
  `dhvani_graph_proc_is_compensated(proc)` tells.
  - The output is then as late as its latest path. That is the price, and why it is off in a new processor.
  - It can be turned on and off while it plays. A path starts to wait in silence, for as long as it waits.
  - A swap to a plan that moves no latency is not heard: a node that is in both keeps its past output.
  - A compressor's key waits with the signal it goes with.
- **`dhvani_plan_connection_delay(plan, from, to)`:** how long what goes from one node into another has to wait.
  `dhvani_plan_compensation_delay()` holds one delay a node, which is wrong for a node that feeds two paths: with 100
  frames needed into one and 40 into the other, it answers with one of the two. It stays as rust-old has
  it.
- **The delays are the plan's.** Compile and swap when `dhvani_plan_is_stale()` says so, as before.
- **Memory:** 0 bytes a cycle. The first cycle after it is turned on, or after a swap to a plan that needs more
  delay than any before, allocates. If there is no memory for a delay, that cycle answers 0 and runs no node,
  and the next one tries again.

### Docs

- ADR 026 is new; ADRs 003, 005 and 019 point to it. The getting-started guide lines up a graph with a late
  node, and the live-path guides say when it allocates.

### Tests

**85 suites, 8,111 assertions, all green headless** (2.12.2: 85 / 8,004), +107: `graph` 179 → 275, `graph_nodes`
295 → 305, `bundle` +1.

- **150 random graphs of late nodes** against what they must give: the source times the number of paths, once,
  late by the plan's total.
- **A tone through the convolution, less the same tone past it,** leaves under 1e-12. Uncompensated it leaves over 0.4.
- **The fuzz harness has a part for it:** graphs whose latencies, connections, bypasses and setting change while
  they play, every node checking its inputs against all that their sources ever put out. 40,000 graphs
  agreed, and ten faults planted in the code were each found in the first round.
- **135 mutants of the new lines: 127 caught.** Of the other 8, five are equivalent, two change an answer that
  nothing reads, and one moves a limit that only a delay of 2 GB would reach.
- Both graph suites also pass as aarch64 code, under qemu.

### Benchmarks

114 of the 118 rows are within 0.0001 % of 2.12.2, in instructions. The four that run a graph take about 12 more
a node, 0.05 % at the most. Two are new:

| row (stereo, 512 frames) | instructions | cycles, best |
|---|---:|---:|
| `late path st 512` (a source into a late gain node and past it into a mixer) | 85.1 k | 37.7 k |
| `late path held st 512` (the same, compensated) | 90.8 k | 41.0 k |

## [2.12.2] — a noise gate that lets a tone through whole

The third release of the 2.12.x line. `dhvani_dsp_noise_gate()` zeroes every sample under its threshold, as
rust-old does, so a tone well over it still loses the samples around each zero crossing: 201 holes a second in
a 100 Hz tone 14 dB over, 13 % of the samples. The new gate has an attack, a hold and a release, and passes
that tone bit for bit once it is open. No function is removed, and no signature or output changes. No
dependency or toolchain change (cyrius 6.7.24, and 6.7.23 or newer for a consumer).

### Added — a noise gate (`src/gate.cyr`, ADR 025)

- **`dhvani_gateparams_new(threshold_db, hysteresis_db, range_db, attack_ms, hold_ms, release_ms)`,** with
  `_default()` and `_validate()`. The defaults open at −40 dB, close at −46 dB to silence, and take 1, 50 and
  100 ms.
- **`dhvani_gate_new(params, sample_rate)`** and **`dhvani_gate_process(gate, buf)`,** in place, for any channel
  count:
  - the peak of the loudest channel opens it, and all channels get one gain, so a stereo image stays
    where it is;
  - it closes when the peak has been under the closing level for longer than the hold. 10 ms carries it
    over the zero crossings of anything from 50 Hz up;
  - the gain moves in a line and arrives: at exactly 1 when open, which keeps the samples' bits, and
    at exact silence when closed with a range of +Inf.
- **`dhvani_gate_set_params(gate, params)`** while it plays: the gain goes on from where it is, with no jump.
- **`dhvani_gate_is_open(gate)`** and **`dhvani_gate_gain(gate)`** for a display, and `_reset`, `_set_bypass`,
  `_is_bypassed` and `_set_sample_rate` as on the other dynamics.
- **`dhvani_gate_graph_node(gate)`,** its node: latency 0, and closed again after a bypass.
- **For aethersafta,** which gates each source with the old call: a gate is kept for each source, and its
  threshold is in dB (`amplitude_to_db()` of the one it has).

`dhvani_dsp_noise_gate()` stays as it is, for parity. A gate whose times and hysteresis are 0 gives its bits on a
mono buffer.

### Docs

- ADR 025 is new, and ADR 024 points to it. The getting-started guide has a microphone's gate, and the
  live-path guides list it.

### Tests

**85 suites, 8,004 assertions, all green headless** (2.12.1: 84 / 7,813), +191: `gate` 181 (new), `graph_nodes`
287 → 295, `bundle` +2.

- **aethersafta's graph** has a gate in each source now, 33 nodes, and still gives the bits of the same calls
  made directly.
- **The fuzz harness has a gate part:** random gates with settings, resets and bypasses at any moment, against a
  model that finds each gain from the line it is on. 40,000 gates agreed, and the whole harness ran 200
  rounds from each of six seeds.
- **193 mutants of the new lines: 183 caught, 10 equivalent.** The first run left 15 more, and each got a
  test. Another showed a needless limit, which is gone.
- The gate's and the nodes' suites also pass as aarch64 code, under qemu.

### Benchmarks

All 116 rows execute the same number of instructions as in 2.12.1. Two are new:

| row (stereo, 512 frames) | instructions | cycles, best |
|---|---:|---:|
| `gate open st 512` | 79.1 k | 18.0 k |
| `gate moving st 512` (its gain on the way) | 121.1 k | 29.8 k |

That is a third and a half of the compressor's 241 k.

## [2.12.1] — a mixing desk out of graph nodes

The second release of the 2.12.x line. aethersafta's audio graph clones its input at every node and builds the
whole graph again when a fader moves. Its nodes are here now: they allocate nothing in a cycle, and a
gain or a pan that moves is heard as a glide, with nothing rebuilt. No function is removed and no
signature changes. No dependency or toolchain change (cyrius 6.7.24, and 6.7.23 or newer for a consumer).

### Added — a mixer's graph nodes (`src/graph_nodes.cyr`, ADR 024)

- **`dhvani_input_graph_node(channels, sample_rate, capacity)`,** where captured or decoded audio enters a graph.
  It queues frames, so blocks of any length go in and the graph's come out.
  - `dhvani_input_graph_node_push(node, buf)` answers how many frames it took, and `_push_from(node, buf,
    start_frame)` pushes the rest. `_frames(node)` says how many wait; `_clear(node)` drops them.
  - A cycle that finds too few plays them, then silence.
- **`dhvani_gain_graph_node(gain)`** with `_set_gain(node, gain)` and `_gain(node)`. A new gain moves across the next
  block and is exact at its last frame (2.12.0's ramp). The first block starts at the gain set.
- **`dhvani_mixer_graph_node(inputs)`** with `_set_gain(node, input, gain)` and `_gain(node, input)`: the sum of
  what is connected, each input at a gain of its own that moves in the same way. Inputs are in the order they
  were connected.
- **`dhvani_pan_graph_node(panner)`.** `dhvani_pan_set_pan()` moves it, and each side's gain goes to its new value
  across the next block, where the panner alone jumps.
- **`dhvani_eq_graph_node`, `dhvani_geq_graph_node`, `dhvani_deesser_graph_node`, `dhvani_delay_graph_node`** and
  **`dhvani_reverb_graph_node`,** each around a processor the caller keeps, whose settings apply at the next
  cycle. The delay's node reports latency 0: its delay is an echo, not something to compensate for.
- **`dhvani_meter_level_graph_node`** and **`dhvani_meter_peak_graph_node`** pass their input on and measure it.
  The second stores each block's stereo peak in a `DhPeakMeter`.

### Fixed

- **`dhvani_ops_crossfade()` on headers that lie.** Two buffers whose headers claimed the same frames, more than
  their samples hold, gave a buffer that claimed them too. It now fades over the frames both hold, and
  refuses channels under 0 or past `DH_MAX_CHANNELS`. Sound buffers give the bits they gave. The longer
  fuzz run found it; 2.12.0 and earlier have it.

### Performance

- **A copy is packed:** `dhvani_buffer_copy_into()` takes 2.7 k instructions for 512 stereo frames, where it took
  21.8 k. Every node copies its input the same way, which takes 0.9 % off the older nodes' benchmark row. One bit
  pattern does not survive it: a signalling NaN comes out quiet.

### Docs

- ADR 024 is new; ADRs 019 and 023 point to it. The getting-started guide has a source on a graph's mixer,
  and the live-path guides say what may be called in a render loop.

### Tests

**84 suites, 7,813 assertions, all green headless** (2.12.0: 84 / 7,616), +197: `graph_nodes` 104 → 287,
`ops` 27 → 38, `bundle` +2, `simd` +1.

- **aethersafta's graph with three sources,** 30 nodes, gives the bits of the same calls made directly for 60
  cycles while its gains and pans move.
- **The fuzz harness has a desk part:** random graphs of one to four sources, with pushes, settings and
  bypasses at any moment, against a model that works out each queue, gain and pan a sample at a time.
  It ran 200 rounds from each of six seeds.
- **147 mutants of the new and changed lines: 146 caught, 1 equivalent** (a limit the allocator has too).
  The first run left 11 more; each got a test, or was a check made twice and is gone.

### Benchmarks

110 of the 112 rows are within 0.02 % of 2.12.0, in instructions. The other two are the copies above. Four are
new:

| row (stereo, 512 frames) | instructions | cycles, best |
|---|---:|---:|
| `desk 39 nodes st 512` (four sources, every effect) | 8.60 M | 2.85 M |
| `desk direct st 512` (the same calls, no graph) | 7.69 M | 2.58 M |
| `mixer nodes 4 st 512` (inputs, gains, mixer) | 220 k | 59 k |
| `mixer moving 4 st 512` (all eight gains moving) | 725 k | 169 k |

## [2.12.0] — mixing into a buffer you own, gains that ramp, and a delay's live settings

The first release of the 2.12.x line, the mixer building blocks. aethersafta mixes with
`dhvani_buffer_mix()` and shruti rebuilds its delay on every block; ported as they are, that would
leak 16.4 KB a mix and 3.8 MB a delay, since the allocator never frees. Both have an answer that
allocates nothing now. Nothing that existed changes: no function is removed, no signature or output
moves. No dependency or toolchain change (cyrius 6.7.24, and 6.7.23 or newer for a consumer).

### Added — into a buffer the caller owns (`src/buffer.cyr`, ADR 023)

- **`dhvani_buffer_mix_into(dst, buffers, gains)`** sums a `vec` of buffers, each times its own gain.
  `gains` is a `vec` of f64, or 0 for 1.0 throughout. No buffers gives silence.
- **`dhvani_buffer_add_into(dst, src, gain)`** adds one buffer at a gain: a send onto a bus.
- **`dhvani_buffer_copy_into(dst, src)`** and **`dhvani_buffer_clear(buf)`.**
- **Gains that ramp:** `dhvani_buffer_apply_gain_ramp(buf, from, to)`,
  `dhvani_buffer_add_into_ramp(dst, src, from, to)` and
  `dhvani_buffer_mix_into_ramp(dst, buffers, from, to)`. The gain moves in a line across the block and is
  exactly `to` at its last frame. Start each block at the gain the last one ended on, and a fader
  moves without a click.
- **In all of them:**
  - the destination decides the length. A longer input is cut at its end; a shorter one is followed by
    silence, or in an add by what was there;
  - everything is checked first, so a refusal leaves the destination as it was. They answer
    `DHVANI_ERR_NONE`, or an error for another channel count or rate, a null buffer, a gain that is not
    finite, too few gains, or a mix whose destination is among its inputs;
  - a constant gain gives the bits of `dhvani_buffer_apply_gain()` and then `dhvani_buffer_mix()`;
  - a gain of 0 adds nothing, so a muted input's NaN stays out of the mix.
- **`dhvani_simd_add_scaled(dst, src, gain)`,** the packed kernel under them, and its `_scalar` form.

### Added — a delay's live settings (`src/delay.cyr`, ADR 005)

- **`dhvani_delay_set_feedback(self, feedback)`** and **`dhvani_delay_set_mix(self, mix)`,** clamped as
  `dhvani_delay_new()` clamps them (0 .. 0.99 and 0 .. 1). A NaN is refused and the setting kept. With
  `dhvani_delay_set_delay_ms()` every setting of a playing delay can move, and its echoes play on.

### Docs

- ADR 023 is new; ADR 005 is amended. The live-path guide says which calls to use in a render loop.
- The roadmap has the rest of the line: graph nodes (2.12.1), a gate with attack, hold and release
  (2.12.2), applied latency compensation (2.12.3) and the closing sweep (2.12.4).

### Tests

**84 suites, 7,616 assertions, all green headless** (2.11.7: 84 / 7,519), +97: `buffer` 64 → 141,
`simd` 106 → 111, `delay` 113 → 126, `bundle` +2.

- **The fuzz harness has a mix part:** random forms, formats, lengths, gains and headers against a sum
  worked out one sample at a time, bit for bit, 1,000 mixes a run. The delay takes any feedback and mix
  through the new setters. It also ran 200 rounds from each of two other seeds, and a ramp planted one frame
  off fails it in the first round.
- **68 mutants of the new lines: 65 caught, 3 equivalent** (a check that a later one repeats, and two
  that change only the speed). The first run left 6 more; each got a test.

### Benchmarks

All 106 rows are within 0.01 % of 2.11.7, in instructions. Six are new:

| row (stereo, 512 frames) | instructions | cycles, best |
|---|---:|---:|
| `copy into st 512` | 21.8 k | 7.0 k |
| `add into st 512` (a gain) | 6.5 k | 3.5 k |
| `mix 4 into st 512` (a gain each) | 44.6 k | 20.9 k |
| `mix 4 ramp st 512` (every gain moving) | 300.8 k | 113.2 k |
| `gain ramp st 512` | 62.2 k | 22.6 k |
| `mix 4 new buf st 512` (`dhvani_buffer_mix`, no gains, 8.2 KB a call) | 30.7 k | 10.6 k |

A ramp costs about 7 times a constant gain in a mix, and only while a gain is moving. Four stereo sources,
all moving, take about 0.3 % of a 512-frame block's time at 48 kHz.

## [2.11.7] — the review's last repairs: sizes, MIDI, fast speed-ups, and a fuzz harness

What was left of the review of 2.11.4 (`docs/development/review-2.11.4.md`): one maximum for
channels and rates, sizes checked before they are used, the MIDI findings, sound lost at a 4×
speed-up, two measurements that did not measure, and a fuzz harness that fuzzes. No public
function is added, removed or changed in signature; no dependency or toolchain change (cyrius
6.7.24, and 6.7.23 or newer for a consumer).

### Check these calls

All leave rust-old (ADR 005, 2.11.7 section).

- **Every constructor that takes a sample rate or a channel count can answer 0** for a rate past 768,000
  (`DH_MAX_SAMPLE_RATE`) or more than 1,024 channels (`DH_MAX_CHANNELS`, new). The one to look for is
  a rate passed as `44100.0`: it reads as 4.7e18, and twelve constructors took it and gave a
  filter that does nothing or an oscillator that is silent.
- **The graphic EQ takes the 0 back.** `dhvani_geq_new` answers 0 like the rest, and `dhvani_geq_process`,
  `_set_settings`, `_set_enabled`, `_set_band`, `_load_preset` and `_reset` do nothing on it and answer
  `DHVANI_ERR_INVALID_PARAMETER`. jalwa makes one for the rate a file claims, which a WAV can put at
  4 MHz, and plays on without it: it needs no change.
- **Every `set_sample_rate` can answer `DHVANI_ERR_INVALID_SAMPLE_RATE`,** with nothing changed, for
  such a rate.
- **They refuse sizes they cannot serve:** `dhvani_routing_new` and `dhvani_routing_identity`,
  `dhvani_graph_proc_new`, `dhvani_meter_bank_new`, `dhvani_conv_ensure_channels` and
  `dhvani_buffer_resample_linear`; the dithers for `target_bits` outside 1 to 64; the SysEx encoders
  and packet counts for a payload that no vec holds.
- **A song position goes in as 0 to 16383,** and a route's fixed velocity as 0 to 127. Others are held
  to the nearest.

### Results that change

- **The tempo's confidence** (`dhvani_detect_tempo`) was 1.0 for everything, noise too. It says how
  much of the onsets repeat at the tempo: over 0.8 for a click track, under 0.3 for noise. A test like
  `confidence > 0.5` now does something.
- **The loudness range** (`dhvani_r128_range_lu`) is EBU Tech 3342's, and meets its cases 1 to 4. It
  read 0 for a programme with a part 20 LU under the rest, where the standard says 20.
- **A 4× speed-up, or any stretch × pitch under 0.5,** loses no sound. A burst of 0.8 between two of the
  vocoder's frames came out at 0.000003. It costs 1.9 times the work there (ADR 009).
- **`dhvani_midisync_spp_to_samples`** answers the sample its clock falls on, up to one later than it did,
  and `dhvani_midisync_spp_from_clock` reads every position back.
- **An automation lane's `value_at`** has a Step's new value at the Step's own frame, as `render_fast` has.
  At any other breakpoint it is the breakpoint's value exactly, where it could be off in the last bit.
- **The saw and the square** above the sample rate, or at a negative frequency, stay near ±1. The saw
  reached 1.96.

### Fixed — sizes and shapes

- **A header that claims 2^40 channels** over no samples ran the process out of memory, crashed it, or
  looped for seconds, in the converters, the waveform, the dynamics, the loudness, the level meter, the
  noise reducer, the convolver, `dhvani_acoustics_process_fdn` and seven constructors.
- **A hugely negative frames field** in a buffer's header could wrap into a positive byte count in the
  panner, the de-esser and the saturator, which then wrote past the samples. The new fuzz harness
  found it, and the level meter looping on a buffer with no channels.
- **`dhvani_dither_tpdf` and `dhvani_dither_noise_shaped`** gave full-scale noise at 65 bits.
- **`dhvani_oversampler_new`, `dhvani_oversampler_new_min_phase` and the resampler plans** check every
  allocation. They could still crash when memory ran out.
- **`dhvani_resample_sinc`** took 49 MB of scratch, never given back, for 10 frames from 768 kHz to 1 Hz.
  It takes what the buffer's own length needs.
- **`dhvani_meter_bank_new`** crashed on a huge capacity, and uses 24 bytes a slot where it used
  about 32.
- **A capture or a render with a bad rate** is refused before the device is read or the sound is made.
  Captured frames were lost, and a refused render left 30 MB behind.

### Fixed — MIDI

- **A malformed SysEx7 or SysEx8 packet** left its message open, and the next end reported it done with
  bytes missing: 12,984 of 20,000. The message is dropped and counted (ADR 014).
- **The SysEx UMP encoders** ended the process past about 0.8 GB of payload.
- **The clock follower:** a song position of 0 received while running put the clock at sample −1,000, and
  `dhvani_clockfollow_apply` did not move the clock until a tempo was known (ADR 013).
- **`dhvani_midisync_clock_ticks_into`** never returned for a block that ends at 2^63.
- **A note held "until stopped"** was never active unless it began at 0.
- **`dhvani_midi_clip_quantize`** with a negative grid ended the process or moved notes to the wrong
  boundary. It does nothing for a grid of 0 or under.
- **`dhvani_voice_manager_new(-5)`** reported a capacity of −5.

### Fixed — the rest

- **`dhvani_detect_tempo`** answered an infinite tempo for a `max_bpm` of NaN, under 0, or past 60
  onset frames a second.
- **An automation lane** keeps a copy of the breakpoint it is given. One breakpoint moved and added again
  moved the first point too.
- **The parametric EQ at a partial mix** rounded the last bit of channels it does not filter.
- **The convolver** started afresh after a buffer with no channels.
- **`dhvani_ops_fade_out`** did nothing for a buffer whose header claims too many frames.
- **`dhvani_graph_node_is_bypassed`** answered 2 for a node that runs.

### Changed — the release

- **`SHA256SUMS` names the program as it downloads.** It said `build/dhvani`, so `sha256sum -c` did not
  find it.

### Docs

- ADRs 005, 009, 013 and 014 are amended. The guides have a section on limits, one on fuzzing, and the
  cost of a fast speed-up.
- **Every other passage the review found wrong is put right,** in the README, the guides, the port audit,
  the threat model and nine ADRs.
- `scripts/version-bump.sh` and `scripts/bench-history.sh` still drove the Rust crate. They work on this
  one.

### Tests

**84 suites, 7,519 assertions, all green headless** (2.11.6: 84 / 7,196), +323. Every repair has a
group that fails, crashes or never ends on the 2.11.6 sources.

- By suite, those with five or more: `sysex` 296 → 324, `key` 16 → 41, `midi_sync` 379 → 395,
  `loudness` 36 → 50, `midi` 158 → 170, `buffer` 52 → 64, `simd` 95 → 106, `routing` 40 → 51, `eq`
  50 → 60, `dither` 13 → 23, `beat` 19 → 29, `stretch_rt` 245 → 254, `graphic_eq` 46 → 55, `graph`
  170 → 179, `oversample` 153 → 161, `delay` 105 → 113, `playback` 164 → 171, `oscillator` 35 →
  42, `meter` 108 → 115, `automation` 37 → 44, `ops` 21 → 27, `deesser` 42 → 48, `convolution` 59
  → 64, `convert` 62 → 67, `biquad` 59 → 64. 26 others gained one to four.
- **A fuzz harness in place of an empty one** (`tests/dhvani.fcyr`, `cyrius fuzz`, plain and `--poison`):
  the MIDI, SysEx, MTC and MIDI-CI parsers on malformed bytes, seventeen processors on bad samples and
  settings, and the buffer functions on headers that lie. Seeded, 40 rounds in 6 seconds of CPU; it
  also ran 840 rounds from two other seeds. It fails on 2.11.6 and on 2.11.4.
- **Ported tests as strong as Rust's:** `key`, `simd` and `proptest` had checks weakened in the port, and
  the integration and bundle suites passed `44100.0` as a rate, so their high-pass filtered nothing.
- **204 mutants of the changed lines: 196 caught, 8 equivalent** (an early exit, or a guard that a later
  check repeats). The first run left 27 more; each got a test.
- **Ordinary audio keeps its bits.** The processors and offline calls this release touches gave 2.11.6's
  output, hashed, on mono and stereo signals (the processors on three channels too), but for what
  "Results that change" lists and the dither at 64 bits, whose noise has the other sign.

### Benchmarks

All 106 rows, in instructions. **Against 2.11.6, 101 are within 0.5 %:**

| row | 2.11.6 | now | |
|---|---:|---:|---:|
| `midi clock ticks 512` | 526 | 553 | +5.1 % |
| `osc_sample triangle` | 458 | 463 | +1.1 % |
| `osc_sample sine` | 389 | 391 | +0.5 % |
| `resample 1s st 48k` | 1,145 M | 1,130 M | −1.3 % |
| `rs sinc 768k->44.1k 1s` | 16.58 G | 16.36 G | −1.4 % |

- **A stretch under 0.5** is in no row. Half a second of audio at 0.25× takes 1.86 times the
  instructions of 2.11.6, and at 0.4× 1.88 times (mono). From 0.5 up it takes the same.
- **Against the 2.11.4 baseline,** over the three releases of repairs: 82 rows are within 0.5 %. The
  noise reducer takes 42 % more and R128 26 % less (both in 2.11.5), the per-sample biquad and SVF
  calls 13 to 15 % more (2.11.6), the MIDI clock 7 % and the triangle 6 % more. The rest move by less
  than 5 %. `BENCHMARKS.md` has the table.

## [2.11.6] — the review's second repairs: bad values, old audio, live paths

The rest of what the review of 2.11.4 (`docs/development/review-2.11.4.md`) found about values and
state: NaN parameters the 2.7.2 sweep missed, single bad samples that outlived their block, old
audio played back after a pause, and two allocations on the audio path. 31 findings, and none
changes ordinary audio: every changed module gives 2.11.5's output bit for bit on a mono,
stereo and three-channel test signal, but for the meter's peak hold. No public function is
added, removed or changed in signature; no dependency or toolchain change (cyrius 6.7.24, and
6.7.23 or newer for a consumer).

### Check these calls

Each took a value it could not use, and gave NaN or silence from then on. All leave rust-old
(ADR 005, 2.11.6 section).

- **They can answer 0 now:** `dhvani_pan_new` for a NaN position, `dhvani_lfo_new` for a NaN depth,
  and `dhvani_env_new` for parameters `dhvani_adsr_validate` rejects.
- **They can refuse, with nothing changed:** `dhvani_pan_set_pan`, `dhvani_moddelay_set_params` (a
  NaN or negative base, depth or rate), `dhvani_geq_set_band` and
  `dhvani_acoustics_process_fdn` (a NaN) answer `DHVANI_ERR_INVALID_PARAMETER`.
  `dhvani_routing_set_gain` answers 0 for a gain that is not finite.
- **`dhvani_deesserparams_validate`** wants a finite threshold and Q. A NaN threshold passed, and the
  de-esser did nothing.

### Results that change

- **The level meter's peak hold** is never under the block's own peak. A steady 0.5 read 0.5 and
  0.387 by turns, and a display showed −20.9 dB of hold beside a −0.4 dB peak.
- **The dynamic range of `dhvani_analyze_dynamics`** is taken over the channels that carry a signal,
  and is 0 for silence. It was +inf with one silent channel, and NaN for silence.
- **A compressor at a ratio of 1** shows no gain reduction. It showed what it had when the ratio
  got there.

### Fixed — one bad sample

- **`dhvani_acoustics_process_fdn`** answered NaN from one NaN to the next `fdn_reset`. The network is
  fed 0 for such a frame.
- **`dhvani_biquad_process_sample`, `dhvani_svf_process_sample` and `dhvani_simd_biquad_stereo`** held
  every later output at NaN. They clear the state, as the block forms do.
- **The denoiser** took a click for the noise floor: one sample of 8,388,608 had the stream 19.5 dB
  down for a second. A click of any size, up to a window long, now leaves it within 0.2 dB (ADR
  010 amended).
- **`dhvani_dither_noise_shaped`** spoiled the rest of the buffer, usually a whole file.
- **Finite samples too large to square** did what an infinity had: the level meter's RMS was +inf
  until its reset and its LUFS at the floor for 10 minutes, and the convolver answered NaN for
  the IR's length. The meter and `analyze_dynamics` skip a sample of 2^480 or more, and the
  convolver reads one of 2^512 or more, in the stream or the IR, as 0.
- **`dhvani_analyze_dynamics`** read a loud buffer with one NaN as silent. The sample counts as
  silence, not the buffer.
- **The spectra** (`dhvani_fft_spectrum`, `dhvani_analysis_spectrum_dft`, the STFT) gave infinite bins
  for finite samples past about 1e154.

### Fixed — old audio

- **A channel that leaves the stream and returns starts from silence.** After stereo, mono, stereo
  the right channel played what it held when it left: an SVF rang out at 15 times full scale,
  a delay played its echo. It is so in the biquad, the SVF, both EQs, both delays and the
  reverb. An empty block changes nothing.
- **A compressor's ratio automated to 1 and back** ducked quiet audio by the old gain reduction, 12 dB,
  however long after. The same for a band of the multiband compressor.
- **An SVF whose design could not be used for a while** rang out when it could again.
- **The pitch-shift node, its stretch moved from 1 and back,** played 2,239 frames of what it had
  buffered before.

### Fixed — values

- **`dhvani_ops_normalize_to_lufs`** multiplied the buffer by a gain that was not finite, and with a
  target of 7000 reported success. It answers NaN and leaves the buffer alone.
  `dhvani_dsp_normalize` leaves it alone too, where its peak is infinite or too small to divide by.
- **`dhvani_analysis_suggest_gain`** could answer NaN, outside its 0.1 to 10. It answers 1.
- **A biquad or SVF with a Q of +Inf** had no damping: 0.1 at its centre reached 3,132 in 10
  seconds. A design without damping is a pass-through. A bad gain no longer makes one of an SVF
  mode that has no gain.
- **The gain smoother** stayed at NaN after a NaN coefficient, or after two targets whose difference
  overflows. It keeps its last good value.
- **The triangle oscillator** sat at −1 or 1 for a negative frequency, or for up to a second after one
  huge one. It is stable at any frequency, and past the sample rate plays what it aliases to.
- **The clock:** `dhvani_clock_with_tempo` checks its tempo as `set_tempo` does, and
  `dhvani_clock_advance` cannot take the position below 0 or past the top of its range.
- **`dhvani_geq_set_band` with a NaN** returned 0 and restarted every band. It answers the error and
  the EQ plays on.
- **`dhvani_simd_biquad_stereo_scalar`** ended the process on a short vec. It checks, as the other form
  does.

### Changed — the audio path

- **`dhvani_eq_set_params` allocates nothing while the band count stays the same.** It took 3,816
  bytes a call for 10 stereo bands, never freed. It still starts every filter afresh, which can
  click: to move one band under a signal, use `dhvani_eq_set_band`.
- **The level meter allocates nothing in `process`.** It reserves its 10 minutes of blocks, 12 KB, in
  `new`.
- **`dhvani_moddelay_set_params`** lost 304 bytes a call for a delay longer than any ring can be.

### Docs

- ADR 005 has a 2.11.6 section; ADRs 010 and 019 are amended.
- The real-time and production guides say what `dhvani_eq_set_params` does now, and that a block with
  fewer channels resets the ones it leaves out.

### Tests

**84 suites, 7,196 assertions, all green headless** (2.11.5: 84 / 7,040), +156. Every new group
fails, or crashes, on the 2.11.5 sources.

- By suite: `delay` 91 → 105, `svf` 41 → 52, `simd` 86 → 95, `clock` 14 → 21, `biquad` 52 → 59,
  `oscillator` 28 → 35, `meter` 101 → 108, `pan` 14 → 20, `ops` 15 → 21, `routing` 34 → 40, `eq` 44
  → 50, `dsp` 33 → 39, `dynamics` 41 → 47, `acoustics` 56 → 62, `graph_nodes` 98 → 104, `analysis`
  31 → 36, `dither` 9 → 13, `graphic_eq` 42 → 46, `compressor` 46 → 50, `gain_smoother` 27 → 31,
  `envelope` 26 → 30, `deesser` 38 → 42, `convolution` 55 → 59, `denoise` 65 → 69, `reverb` 34 → 36,
  `lfo` 27 → 29, `stft` 26 → 28, `multiband` 206 → 208, `fft` 54 → 55.
- **Two references changed with the behaviour:** `tests/meter.tcyr`'s copy of rust-old's loop holds the
  peak as the meter does now, and `tests/lfo.tcyr` sets a NaN depth on the LFO's own field.
- **`tests/denoise.tcyr`'s 0.5 dB bound was 1 dB:** it took 10 log10 of an RMS ratio. It is 0.5 now, and
  still holds.
- **93 mutants of the changed lines, all caught,** five of them only after the tests above were
  tightened. Three redundant checks found on the way were removed.

### Benchmarks

All 106 rows against 2.11.5, in instructions. 89 are within 0.5 %, and the block processors do not move:

| row | 2.11.5 | now | |
|---|---:|---:|---:|
| `svf per-sample` | 252 | 288 | +14 % |
| `biquad per-sample` | 208 | 235 | +13 % |
| `osc_sample triangle` | 438 | 458 | +4.6 % |
| `midi clock ticks 512` | 517 | 526 | +1.7 % |
| `moddelay stereo 512` | 390.7 k | 376.0 k | −3.8 % |
| `dynamics mono_1s` | 20.07 M | 19.28 M | −4.0 % |

- **`process_sample`** tests its state after every sample, 27 and 36 instructions. The block forms do it
  once a block.
- The rest, ±1.4 % at the most, are in `BENCHMARKS.md`.

## [2.11.5] — the review's first repairs: loudness, stereo spectra, short delays

A review of the whole engine at 2.11.4 (`docs/development/review-2.11.4.md`) found functions that
gave wrong output, or ended the process, on ordinary input. Four of them were faithful copies of
a rust-old bug. This release repairs those, and the worst of the memory faults it found. No public function is
added, removed or changed in signature; no dependency or toolchain change (cyrius 6.7.24, and
6.7.23 or newer for a consumer).

### Results that change

Two of these repairs move numbers a consumer may have stored or tuned against. Both leave
rust-old (ADR 005, 2.11.5 section).

- **EBU R128 loudness reads about 4 LU higher in stereo and 0.95 higher in mono,** where the
  standard has it. So **`dhvani_ops_normalize_to_lufs` applies that much less gain:** a stereo
  programme it brought to "−14 LUFS" was at −10. A gain chosen by ear against the old readings
  has to move with them.
- **A spectrum of a stereo buffer, and the chroma and key found from it, are of the mean of its
  channels.** They were of the interleaved samples read as one channel. Mono results are the
  same, bit for bit.

### Fixed — wrong output on ordinary input

- **`dhvani_loudness_measure_r128`** read −26.95 LUFS for EBU Tech 3341's −23.0 test signal. Its
  offset was applied twice, the channels were averaged where BS.1770 sums them (surrounds at
  1.41, no LFE), and the K-weighting's shelf sat too high. It now meets Tech 3341's cases 1, 2,
  3, 5 and 6 to 0.1 LU. One NaN no longer hides the rest of the file from it, which had made the
  normalizer apply 30 dB: a sample that is not finite, or is 2^480 or more, is read as 0.
- **`dhvani_fft_spectrum` and `dhvani_analysis_spectrum_dft`** halved every frequency of a stereo
  buffer: 1000 Hz read 495. Key detection on a left-only mix was wrong in 8 of 8.
- **`dhvani_noise_reduce` and the noise reducer** turned quiet noise into peaks of up to 190 in the
  first and last hop, and left the samples past the last whole frame as they came. Every
  sample under two whole frames keeps its bits.
- **Delays under one sample** played the whole ring's length: a delay of 0 ms in a 100 ms line came
  out 4,800 samples late, and a flanger that swings through 0 jumped to its longest delay. 0
  samples is the input itself now. From one sample up nothing changes, bit for bit.
- **`dhvani_midisync_spp_from_clock`** was a sixteenth low on some exact boundaries: 153 of the
  first 1,999 at 100 BPM and 48 kHz. It now agrees with `clock_ticks_into` on every one.
- **The MIDI clock follower** left clocks stamped with one sample out of its mean, so 120 BPM
  stamped by 2,048-frame blocks read 58.6. It counts them.

### Fixed — aborts and memory

- **Long recordings no longer end the process.** `dhvani_routing_apply` (1 to 8 channels past
  11 min 39 s at 48 kHz), `dhvani_convert_f32_to_i24_packed` (15 min 32 s of stereo),
  `dhvani_convert_mono_to_stereo` (46 min 36 s) and `dhvani_convert_planar_to_interleaved` answer
  0 when the output would pass what a vec holds, as the resamplers do. **Check for that 0.**
- **A refused allocation is 0 from everything that makes a buffer.** `dhvani_resample_sinc` and
  `dhvani_ops_crossfade` wrote their whole output off the heap; `silence`, `clone` and `mix`
  came back as headers claiming frames that were not there; the converters, `resample_linear`
  and `resample_sinc_scalar` ended the process. A graph cycle that cannot make an output buffer
  answers 0, and `dhvani_pool_new` answers 0 rather than a pool of null buffers.
- **Frame counts that wrap are refused.** `dhvani_capture_read` of 2^62 + 1024 frames gave the
  kernel 2^28 frames to write into 4 KiB. The same in the synthesis and sampler
  `render_to_buffer`, `dhvani_playback_write`, `dhvani_player_push_from`,
  `dhvani_acoustics_process_fdn`, `dhvani_capture_from_pcm` and the player and recorder
  constructors.
- **`dhvani_acoustics_convolve_multiband` with a NaN mix** answers
  `DHVANI_ERR_INVALID_PARAMETER`. It had crashed since 2.7.2.

### Changed

- **The buffer converters allocate their output once, at its exact size.** They pushed value by
  value and left every outgrown copy behind.

### Docs

- **The README's quick start compiles.** No statement ended in `;`, and what it called `lufs` was
  a gain.
- **The guides name the four parameter setters that allocate** (`dhvani_eq_set_params` first); they
  had called all of them real-time safe.
- **The player loop keeps what a full ring refuses,** through `dhvani_player_push_from`.
- **The NaN safety net is the envelope limiter.** `dhvani_dsp_hard_limiter`, which the
  troubleshooting page named, passes a NaN through.
- **Device enumeration is yukti's,** not vani's, and is not in the bundle.
- **The graph's comment on plan swaps:** the first swap away from a larger plan can grow the list of
  spare buffers once, by an amount that follows the plan's size.
- ADR 005 and ADR 013 have a 2.11.5 section.
- **The review itself:** `docs/development/review-2.11.4.md`, its evidence beside it, and the
  demand-gated list in `roadmap.md` re-ranked by the gaps it found.

### Tests

**84 suites, 7,040 assertions, all green headless** (2.11.4: 84 / 6,897), +143. Every new group fails,
or crashes, on the 2.11.4 sources.

- By suite: `loudness` 14 → 36, `midi_sync` 359 → 379, `fft` 38 → 54, `delay` 76 → 91, `buffer` 40 →
  52, `playback` 152 → 164, `noise_reduction` 12 → 22, `convert` 54 → 62, `acoustics` 50 → 56,
  `routing` 29 → 34, `key` 12 → 16, `synthesis` 25 → 29, `graph` 167 → 170, `ops` 12 → 15,
  `resample` 32 → 34, `sampler` 12 → 14, `integration_advanced` 125 → 124.
- **`tests/loudness.tcyr`** pins EBU Tech 3341's signals. The bounds the old tests took from
  rust-old were wide enough to hold its error, and one held only the wrong answer: 0 dBFS in
  both channels is 0.0 LUFS, where `tests/integration_advanced.tcyr` had asked for under −1.
- **`tests/resample.tcyr`** keeps a canary block behind the arena it lets run out, since a store past
  an empty vec does not always crash.
- **64 mutants of the changed lines:** 59 caught, 7 of them only after the tests above were
  tightened. Three were redundant checks, now removed. Two are equivalent: a spectrum is
  normalized to its peak, so a sum of the channels gives what their mean does; and the
  resampler's two kernel rows are the same size, so the second's check covers the first.

### Benchmarks

All 106 rows against the 2.11.4 baseline (`docs/development/review-2.11.4/benchmarks.md`), in
instructions, which repeat exactly from run to run. Six rows moved, each on a path changed here:

| row | 2.11.4 | now | |
|---|---:|---:|---:|
| `r128 stereo_1s` | 43.24 M | 32.33 M | −25 % |
| `noise_red st 4096` | 39.51 M | 56.24 M | +42 % |
| `delay stereo 512` | 156.1 k | 160.2 k | +2.6 % |
| `moddelay stereo 512` | 384.6 k | 390.7 k | +1.6 % |
| `clock follow F8 + bpm` | 325 | 330 | +1.5 % |
| `clock follow ump + bpm` | 470 | 475 | +1.1 % |

- **The loudness measurement** walks the filtered samples' storage where it read each through
  `vec_get`.
- **The noise reducer** transforms the two hops past the ends as well: a fixed cost for each
  channel and call, so it shows most on a short block.

## [2.11.4] — what dhvani keeps stays its own; cyrius 6.7.24 and the current dependency set

A maintenance release: one defect repaired, the AVX2 check handed back to the stdlib, and the
toolchain and all 18 dependencies moved. No public function is added, removed or changed in
signature.

**84 suites, 6,897 assertions, all green headless** (2.11.3: 83 / 6,853).

### A consumer has to

- **build with cyrius 6.7.23 or newer** (it was 6.7.18): hisab 3.6.0 needs it;
- **move its own tags of these packages in the same step,** to the versions in the table below. A
  consumer that names only dhvani gets them with it;
- **add nothing for the two stdlib leaves the bundle now asks for.** `dist/dhvani.cyr` includes
  `freelist` and `simd` itself, and the new `dist/dhvani.deps` names them for `cyrius deps`;
- **ship `LICENSE-CMUDICT`** with a program that links `shabdakosh` (see below).

### Fixed — memory dhvani keeps between calls

- **What dhvani keeps in a global no longer comes from the caller's allocation scope.** cyrius
  6.7.19 lets a program route `alloc()` to an arena of its own (`alloc_push`) and take the arena
  back afterwards; `alloc_reset()` takes the whole heap back. Four things dhvani makes at first use
  came from `alloc()`, and its global went on pointing at them afterwards. When that first use fell
  inside such a scope and the memory was handed out again, on 2.11.3:
  - **the FFT's twiddle tables:** the next transform of that size gave wrong values, after
    `alloc_reset()` too;
  - **the pitch shifter's kernel table:** the next pitch shift crashed;
  - **the MPE responder's message** (`dhvani_ci_mpe_respond`): the next answer was written over the
    caller's memory;
  - **the scratch of the blocking device calls** (`dhvani_playback_write`, `_write_dop`,
    `_idle_dop`, `dhvani_capture_read*`): the next block went over the caller's memory.

  The tables and the scratch now come from the stdlib's freelist, which neither call touches, and
  the message is static. The outputs are the same, bit for bit.
- **A device scratch that grows gives back the block it outgrew.** Each larger block size used to
  leave the smaller scratch behind for the life of the process.

### Fixed — licence notice

- **The CMU Pronouncing Dictionary's copyright notice** (`LICENSE-CMUDICT`, named in the README). The program holds
  shabdakosh's word list, which comes from that dictionary, and its licence asks a program's documentation to carry
  the notice. No release so far did; from this one on it is published beside the program.

### Changed

- **The AVX2 gate is the stdlib's `simd_has_avx2()` alone.** dhvani carried its own CPUID and XCR0
  check since 2.4.0, because the stdlib read the CPU's feature bit and nothing else; cyrius 6.7.19
  checks the OS state and the maximum CPUID leaf too. `dhvani_simd_avx2_usable()` keeps its name and
  its answer: 0 under `qemu-x86_64 -cpu max,-xsave`, `Haswell,level=4`, `Haswell,-avx2` and
  `Nehalem`, 1 under `max` and `Haswell`.
- **The same-size PCM decoders multiply by 2^-k instead of dividing by 2^k:** `dhvani_simd_i16_to_f32`,
  `_i24_to_f32` and `_u8_to_f32`, `dhvani_convert_i32_to_f32` and `_i8_to_f32`. The samples are the
  same, bit for bit; every 16-bit, 24-bit and 8-bit code was compared, and 19 million 32-bit ones.
- **Toolchain: cyrius 6.7.18 → 6.7.24.**
- **Dependencies:**

  | package | 2.11.3 | 2.11.4 | | package | 2.11.3 | 2.11.4 |
  |---|---|---|---|---|---|---|
  | abaco | 2.8.0 | 2.11.0 | | garjan | 2.8.0 | 2.9.0 |
  | sakshi | 2.5.10 | 2.7.1 | | prani | 2.3.3 | 2.4.0 |
  | hisab | 3.5.0 | 3.6.0 | | varna | 2.6.0 | 2.7.0 |
  | goonj | 2.3.2 | 2.4.0 | | shabdakosh | 3.2.0 | 3.3.0 |
  | naad | 2.3.5 | 2.3.6 | | shabda | 3.2.0 | 3.3.0 |
  | sankoch | 2.8.9 | 2.10.2 | | patra | 1.16.6 | 1.17.3 |
  | shravan | 2.12.6 | 2.12.7 | | yukti | 2.3.18 | 2.5.1 |
  | svara | 3.14.0 | 3.15.0 | | vani | 1.2.10 | 1.3.2 |
  | nidhi | 2.3.0 | 2.3.1 | | ghurni | 2.8.0 | 2.8.1 |

- **What that moves in the output,** against 2.11.3 on cyrius 6.7.18. Two sets were compared: 52
  outputs from every synthesis layer and most of the DSP and analysis, with the phonemes of six
  English sentences; and a sweep of settings over dhvani's own users of `f64_exp` and `f64_pow`,
  4,637 renders and sets of values.
  - **On x86_64 every one is the same,** bit for bit.
  - **On aarch64 (under qemu) what takes a gain or a time constant from `f64_exp` can move in its
    last bits.** cyrius 6.7.21 rounds it better there. In the sweep:

    | output | settings that moved | largest move, as a part of the peak |
    |---|---:|---:|
    | peaking and shelving filters, -24 to 24 dB (both equalizers use them) | 108 of 1,443 | 9.2e-14 |
    | compressor | 40 of 40 | 6.3e-16 |
    | limiter | 36 of 40 | 3.4e-16 |
    | multiband compressor | 34 of 40 | 4.0e-16 |
    | de-esser | 7 of 40 | 1.9e-16 |
    | pitch shift with the formants kept | 24 of 24 | 5.6e-16 |

    These are the largest found, not limits. The rest of the sweep did not move: the plain pitch
    shift, the state-variable filter, the saturator, the denoiser, the loudness values and the
    normalizer to a loudness, automation curves, note frequencies and the multi-stage resampler. Of
    the 52 outputs the rain and the impact move too, and the convolution through its test impulse
    response, which is made with `f64_exp`; none by more than 5e-16.
  - **The synthesis engines can move more at other settings.** The changelogs of naad 2.3.6, svara
    3.15.0, garjan 2.9.0 and ghurni 2.8.1 say where. Three kinds of their results move on x86_64
    too, through hisab 3.6.0: naad's transforms of 2,048 points or more, its additive DCT, and
    `svara_spectral_analyze`.
- **The pitch shifter's kernel table is one entry shorter.** Nothing read the zero after its end.
- **A device handle opened for the other direction is refused** (vani 1.3.1). `dhvani_playback_write`
  on a capture handle, and the capture reads on a playback handle, moved frames the handle's own way
  and reported success; they answer -1 (`dhvani_capture_read` and `_read_fmt` 0) before any transfer.

### Docs

- **`SECURITY.md` covers 2.x.** It still described the Rust 1.x releases.
- **Statements about the toolchain that had stopped being true** are corrected in the README, the
  guides, ADR 002, the port audit, `CLAUDE.md`, the manifest, and the comments of the modules and
  tests, each checked on 6.7.24:
  - a decimal literal above 2^24, a negative one, or one of 16 digits parses to the nearest f64;
  - the packed verbs no longer write past an odd count, and `f64_max` ignores a NaN on either side;
  - `cyrius bench` runs the `.bcyr` files, and `cyrius test` the hardware suite with the others;
  - a `path` beside a dependency's `tag` counts only under `CYRIUS_LOCAL=1`;
  - `var buf[N]` is N bytes in a function only. At module scope it is N 8-byte slots.
- **The metering is no longer called lock-free.** The port runs on one thread, and its meters hold
  plain fields where the Rust had atomics.
- **The bundle's contents are stated right.** Every ported module is in `dist/dhvani.cyr` except
  `device.cyr`. The architecture overview left `playback.cyr` out too, and the README and the
  manifest's comment left nothing out.
- **The graph's plan swap is described as it is in the port.** `docs/guides/rt-safety.md` still had
  the Rust version's `Mutex` in `swap()` and its `HashMap` in `compile()`; the port's graph has
  neither. `swap()` stores one pointer and allocates nothing. The cycle that takes the plan
  allocates for one larger than any before, and can once more at the first swap away from it; the
  docs said once, or never.
- **bhava is in Cyrius** since its 3.0.0 (2026-12-11), so nothing blocks the `bhava-voice` bridge any
  more. It is not ported yet; the roadmap lists it first among the demand-gated work.
- **`roadmap.md` schedules a review and gap analysis next** (2026-12-04):
  - a P(-1) review of the whole engine, the first since 2.3.3, which also reads the 2.7.x
    debt line's changes, never swept;
  - then a gap analysis against `rust-old`, the consumers' calls, the Goal in `CLAUDE.md`
    and upstream.

  It has not been done yet. Defects it finds ship as 2.11.x patches. Gaps re-rank the demand-gated
  list.
- **Completed items leave the roadmap:**
  - the 2026-12-01 ordering, whose lines have all shipped (its rule is kept in the rules
    list);
  - the multiband sidechain and band solo / mute, which shipped in 2.4.3 but were still
    listed as demand-gated;
  - the stdlib's AVX2 fix, taken in this release.
- **jalwa's pin is 2.7.2,** in `roadmap.md` and `state.md`. It stayed there because its build came to
  more `#derive` registrations than cyrius's limit of 512; cyrius dropped that limit in 6.7.19. A
  copy of jalwa 1.5.2 with its pins moved builds against this release, and its DSP suite passes
  (42 assertions).

### Tests

- **`tests/alloc_scope.tcyr`** (35 assertions, new): the first use of each kept block inside an
  allocation scope, the scope's memory handed out again, then a second use. It must give the same
  bits and leave the caller's memory alone. Each of its four groups fails, or crashes, on the
  2.11.3 sources. It also checks every entry of the pitch shifter's table, after a freelist block
  of that size was used and given back.
- **`tests/simd.tcyr`** drives the stdlib's AVX2 rule with the vectors that drove dhvani's, and with
  this CPU's own registers (85 → 86).
- **`tests/playback.tcyr`** counts the scratch beside `alloc_used()`, which does not see the freelist
  (147 → 152).
- **`tests/convert.tcyr`** checks the 32-bit decoder's scale exactly (51 → 54). The round trip had
  room for 256 codes, which hid a scale of 2^31 - 1.
- **A NaN fails its measurement.** `tests/stretch.tcyr` and `tests/stretch_rt.tcyr` folded with
  `f64_max` and `f64_min`, which drop a NaN since cyrius 6.7.21.
- **`tests/dsp_reference.tcyr`** has 1/sqrt(2) in full, where it had nine digits of it.
- **Two tones meant to differ do** in one `tests/eq.tcyr` group: `1000.0 + k` with an integer `k` is
  1000.0 whatever `k` is.
- **The suites end with `SYS_EXIT`,** not the number 60, which is Linux's on x86_64 alone.

### CI

- **The workflows download cyrius's installer, then run it.** In `curl … | sh` a failed download is
  an empty script, which succeeds.

### Benchmarks

2.11.3 built with cyrius 6.7.18 against 2.11.4 built with 6.7.24, on one x86_64 machine (Ryzen 7
5800H) that other programs kept busy. So the CPU's own counters were read, for the benchmark's
instructions and cycles alone, over five alternating runs of all 106 rows. The table in
`BENCHMARKS.md` has more rows and the method.

- **Every row executes fewer instructions,** or as many: 0 to 54 % fewer, 38 % in the middle row.
  Apart from the PCM decoders dhvani's DSP code is the same, so this comes from the compiler and the
  dependencies.
- **Cycles, median of the five runs:** 31 % fewer in the middle row.

  | row | 2.11.3 | 2.11.4 | |
  |---|---:|---:|---:|
  | biquad, one sample | 142 | 84 | -40 % |
  | FFT spectrum, 1024 points | 912,000 | 626,000 | -31 % |
  | compressor, 1 s stereo | 30.1 M | 23.1 M | -23 % |
  | limiter, 1 s stereo | 20.7 M | 15.1 M | -27 % |
  | reverb, 512 stereo frames | 378,000 | 256,000 | -32 % |
  | time stretch 1.25x, 1 s stereo | 633 M | 434 M | -32 % |
  | i16 to float, 512 samples | 7,330 | 3,930 | -46 % |

- **Two rows are slower in the median: the plain gain,** +24 % on a 512-sample block (506 to 629
  cycles) and +37 % on one second of stereo. Their best runs are level (+0.6 % and -5.8 %). The
  loop's instructions are the same in both releases. What differs is the address it lands at, which
  costs time only while another program shares the core. In sixteen builds, eight of each release
  with the code shifted by 0 to 56 bytes, the block took 297 to 312 cycles once the core was free.

## [2.11.3] — the 2.11.x close-out: a P(-1) sweep of DoP, ambisonics and the G.711 extras

The last release of the 2.11.x formats line. It sweeps what the line added: DoP (2.11.0),
ambisonics (2.11.1) and the G.711 extras (2.11.2), about 1,800 lines in `src/dop.cyr`,
`src/ambisonics.cyr`, `src/g711.cyr` and the DoP glue in `src/playback.cyr`.
- **The method:** three read-only audits, each claim proved with a probe on the 2.11.2
  bundle.
- **What they found:**
  - **one P-1:** a direction vector under about 1e-154 gave wrong ambisonic gains;
  - **four P-2s:** a refused DoP write could allocate up to 2 GiB; DoP detection read before
    it checked the channel count; valid huge or tiny direction vectors were refused; and an
    in-place ambisonic decode was accepted but wrong;
  - **text errors in all three ADRs,** among them a false claim in 2.11.2's own amendment.
- **Found sound:**
  - DoP's packer, detector and unpacker, against the standard, MPD and squeezelite;
  - the ambisonic harmonics, rotation, weights and conversions;
  - the G.711 concealment, against `lowcfe.c` on 7,300 random scenarios;
  - the transcoding tables.

Every line scheduled on 2026-12-01 has now shipped (`roadmap.md`). No dependency or toolchain
change (cyrius 6.7.18).

**83 suites, 6,853 assertions, all green headless** (2.11.2: 83 / 6,821). `tests/dop.tcyr`
134 → 141, `tests/playback.tcyr` 138 → 147, `tests/ambisonics.tcyr` 192 → 208. Each new
`sweep_2_11_3` group fails on the 2.11.2 sources.

### Fixed — DoP device glue and detection (ADR 021)

- **A refused DoP write no longer allocates.**
  - `dhvani_playback_write_dop` and `_idle_dop` sized the module's scratch
    (`frames × bytes`) before the packer checked anything, and that scratch only grows.
  - So a null source of 16 Mi bytes allocated 64 MiB, and a frame count whose bytes wrap
    past 2^64 allocated what the wrap came to, up to 2 GiB, each before the call was
    refused.
  - Now a null source is refused first, and both writers bound the count by division
    before they multiply.
- **`dhvani_dop_detect` checks the channel count and container before its first read.** With
  0 channels the stream is 0 bytes long, and 2.11.2 read a byte of it (a fault at a
  no-access page). A PAIR stream still needs an even count, checked once the marker is read.

### Fixed — ambisonic directions and in-place decoding (ADR 022)

- **Any finite direction vector but 0 now gives its unit vector's gains.**
  `dhvani_ambi_sh_xyz` and `dhvani_ambi_enc_set_xyz` normalized by an unscaled
  √(x² + y² + z²):
  - **under about 1.5e-154** the squares went subnormal and the gains were wrong: X = 1.035
    at 2.3e-162, and ACN 63 at order 7 ×3.9;
  - **over about 1.3e154, or under 1e-200,** a valid vector was refused.

  A vector whose largest coordinate is outside [2^-500, 2^500] is now scaled by 2^600 or
  2^-600 first, which is exact. Inside that range nothing changes, bit for bit.
- **The decoder works in place.** With as many loudspeakers as channels,
  `dhvani_ambi_dec_process(dec, buf, buf)` was accepted but read the frame it was
  overwriting. It now copies such a frame first, to a one-frame scratch the decoder holds.

### Corrected — docs

- **ADR 021:** its mutation note called the negative idle count's guard harmless and
  unreachable. It is reachable, and without it a wrapped count grows the scratch.
- **ADR 022 and `BENCHMARKS.md`:** the order-3 rotator touches 83 matrix entries a frame,
  not 84 (W passes as is).
- **The 2.11.1 entry above** says `dhvani_ambi_sh` and `_sh_xyz` "take no trigonometry and
  are exact at the poles". That holds for `_sh_xyz`. The angle form builds its unit vector
  with cos and sin, and cos(π/2) is 6.1e-17.
- **ADR 016's 2.11.2 amendment, and the module's comment:** the reference's overlap-add
  clamps were said to "cannot act". They do, by a few ulps on a full-scale history.
  Truncation gives the same integer, so no output sample changes, but the argument is now
  stated correctly.
- **More ADR 016 corrections:**
  - seven comparisons per table, not eight;
  - not every piece boundary meets its neighbour: the 2.11.2 entry's "the pieces meet at
    their knots" is narrowed to the eight boundaries the mutants moved;
  - a loss pattern had been listed as a signal;
  - the `f32_to_u8` NaN note, fixed in 2.6.3, is marked so.
- **Module comments:** `_set_ypr` turns about the fixed axes by roll, pitch, then yaw. The
  pitch search compares the last 20 ms with windows 40 to 120 samples back. On an uneven
  layout, a source's loudness varies with its direction.

### Tests

- **`sweep_2_11_3` groups:**
  - **`dop`:** detect at a no-access page with 0, negative and 129 channels and a bad
    container; PAIR markers on an odd count.
  - **`playback`:** four refused DoP writes, smallest first, each allocating nothing.
  - **`ambisonics`:**
    - axis vectors from 5e-324 to 1.8e308, including the two just past each threshold, with
      the unit vector's 64 gains bit for bit;
    - tiny and huge diagonals;
    - NaN or infinity in each coordinate;
    - the encoder;
    - in-place decodes at orders 1 and 2.
- **Mutation check:** 22 mutants of the changed lines, 20 caught.
  - Two are equivalent by design: raising the scale-up threshold (scaling by a power of two
    is exact), and copying every decoded frame, not only in place.
  - The first run left two more alive, each a test gap now closed: PAIR markers on an odd
    count, and a test vector whose square is exact even as a subnormal.

### Benchmarks

- No new rows. A row-filtered A/B of the 2.11.2 bundle against 2.11.3, under another session's
  load: the decoder row moved +2.2–2.7% median, together with `dop unpack`, whose code did
  not change (+2.1–2.2%). That is the new bundle's layout; the decoder's added compare costs
  nothing measurable (`BENCHMARKS.md`).

## [2.11.2] — G.711 extras: µ-law ↔ A-law transcoding, zero suppression, Appendix I packet-loss concealment

The three G.711 extras ADR 016 had left demand-gated, as the formats line scheduled them (ADR
016 amended). No consumer has asked for them yet. No dependency or toolchain change (cyrius
6.7.18).

**83 suites, 6,821 assertions, all green headless** (2.11.1: 83 / 6,699). `tests/g711.tcyr`
93 → 213; `tests/bundle.tcyr` +2. `cyrius audit` passes whole: fmt, lint, docs, tests and
benches.

### Added — `src/g711.cyr` (ADR 016, amended)

- **Transcoding by Tables 3 and 4:**
  - `dhvani_g711_ulaw_to_alaw(code)` and `dhvani_g711_alaw_to_ulaw(code)`, octet to octet,
    with A-law's even-bit inversion handled as the tables' Notes 1 require;
  - buffer forms `dhvani_convert_ulaw_to_alaw` and `dhvani_convert_alaw_to_ulaw`.
  - **These are not decode-then-encode.** The tables align the two laws by their load
    capacities, about 1.985 µ-law units per A-law unit, not G.191's 2. Each is the nearest
    quantized value but at one entry: the departure its Note 2 names, which makes µ-A-µ and
    A-µ-A change at most the last bit. On the 16-bit scale, decode-then-encode differs from
    them at 19 and 17 entries.
- **Zero suppression (§3.2):** `dhvani_g711_ulaw_suppress_zero(code)` and
  `dhvani_convert_ulaw_suppress_zero`. They send the all-zero µ-law octet as 0x02 (−7519
  units), for links that must not carry it, whether it came from the encoder or from Table 4.
- **Packet-loss concealment (Appendix I):** `dhvani_g711_plc_new()`, `_receive(plc, frame)`,
  `_conceal(plc, frame)`, `_reset`, `_pitch` and `_concealed`. Frames are 10 ms, 80 16-bit
  samples. The output runs 3.75 ms (30 samples) late, the Appendix's algorithmic delay.
  - **The synthesis:** a lost frame repeats the last pitch period (40–120 samples, from a
    normalized cross-correlation). The repeated stretch widens to two and three periods,
    and from the second lost frame the output fades by 20% per 10 ms, to silence at 60 ms.
    The first good frame cross-fades back.
  - **It is the Appendix's code** (the STL's `lowcfe.c`) in double precision, operation for
    operation, so it gives the reference's samples bit for bit.
  - **Hardening:** null arguments and frames that are not 80 samples are refused, and a
    refused call changes nothing. Inputs saturate to 16 bits. Nothing is allocated after
    `new`.
- **In the bundle:** `tests/bundle.tcyr` transcodes an octet and conceals a frame.

### Tests

- **`tests/g711.tcyr`** 93 → 213, in seven new groups.
  - **`transcode`:** every octet of both laws through the decoders, against Tables 3 and 4
    as transcribed. The nearest-level rule at the load capacities' ratio is computed in the
    test and reproduces every entry but the two Note 2 names. Note 2's bit-8 claims, the
    octets' low 8 bits and the buffer forms are checked too.
  - **`zero_suppression`:** §3.2's octet and value, the other 255 octets unchanged, after
    the encoder and after Table 4.
  - **`plc_reference`:** five signals and loss patterns (losses of 1, 2, 3, 4 and 10 frames,
    a loss at the start, alternating loss) against a double-precision Python transcription
    of `lowcfe.c`, written for the test. Every output sample (hash and energy) and every
    pitch match.
  - **`plc_delay`, `plc_pitch`, `plc_fade`:** the Appendix's statements directly:
    - the 30-sample delay;
    - exact periods from 40 to 120, the 40 / 120 bounds, lag 41 for silence, and the
      correlation's energy floor on two quiet histories;
    - a periodic signal continued within 2 LSB under the 20%-per-10-ms fade;
    - exact silence past 60 ms;
    - the linear fade back in after a long loss.
  - **`plc_state`:** refusals change nothing (the output matches an unrefused twin),
    saturation, the counter, and reset to a new state's output.
  - **`no_allocation`:** the transcoders, and 20 frames of concealment with a reset, take 0
    bytes.
- **Mutation check:** 82 mutants, 73 caught, 9 equivalent (ADR 016's amendment).
  - The first run's one gap is now closed: the correlation's energy floor, which no loud
    history can see. Two quiet histories now pin it.
  - The equivalent ones: eight piece boundaries of the Table 3 / 4 code, which meet at
    their knots, and one sign-bit mutant that the even-bit inversion cannot reach.

### Benchmarks

- Three new `bench_dsp.bcyr` rows:
  - 4096 octets µ-law → A-law → µ-law, about 82 µs, or 10 ns an octet each way;
  - a received concealment frame, about 1.25 µs per 10 ms (0.013% of real time);
  - a lost frame then a received one, about 15 µs, mostly the loss's pitch search.

  Another job held most of the cores while they ran. The figures are from the full-file
  audit run, whose existing G.711 row matched its earlier value (`BENCHMARKS.md`).

## [2.11.1] — Ambisonic channel layouts: AmbiX at orders 0–7, encode, rotate, decode

Ambisonics in the AmbiX layout (ADR 022), for game audio: ACN channel order with SN3D
normalization, at orders 0–7. The roadmap asked for first-order encode, decode and rotation
"with higher orders on the same layout". All three are general in the order by construction,
and each has an exact identity to test at every order, so they ship for orders 0–7. No
dependency or toolchain change (cyrius 6.7.18).

**83 suites, 6,699 assertions, all green headless** (2.11.0: 82 / 6,502). New:
`tests/ambisonics.tcyr` (192); `tests/acoustics.tcyr` +3, `tests/bundle.tcyr` +2. `cyrius audit`
passes whole: fmt, lint, docs, tests and benches.

### Added — `src/ambisonics.cyr` (ADR 022)

- **Layout:**
  - `dhvani_ambi_channels(order)`, `_order(channels)`, `_acn(n, m)` and `_acn_order(acn)`;
  - in place: `dhvani_ambi_sn3d_to_n3d` / `_n3d_to_sn3d` (× √(2n + 1)) and first-order
    `dhvani_ambi_fuma_to_ambix` / `_ambix_to_fuma`.
  - Frame: x front, y left, z up. Azimuth is left-positive and elevation up-positive, in
    radians.
- **Spherical harmonics:** `dhvani_ambi_sh(order, az, el, dst)` and `_sh_xyz(order, x, y, z,
  dst)`. They take no trigonometry and are exact at the poles.
- **Encoder:** `dhvani_ambi_enc_new(order)`, `_set_dir`, `_set_xyz`, `_reset`, `_process`
  (overwrite) and `_mix` (add, for a shared bus). A move ramps the gains linearly across the
  next block, exact at its end, so a moving source does not click.
- **Rotator:** `dhvani_ambi_rot_new(order)`, `_set_matrix`, `_set_ypr`, `_set_head`, `_reset`
  and `_process` (in place).
  - Higher bands come from the Ivanic–Ruedenberg recursion.
  - `_set_matrix` refuses a matrix that is not a rotation within 1e-6, a reflection among
    them.
  - `_set_head` compensates a listener's head orientation.
  - A change crossfades the matrix across the next block.
- **Decoder:** `dhvani_ambi_dec_new(order, az, el, weighting)`, `_process` and `_gain`.
  - It is the sampling decoder for up to 64 loudspeakers.
  - Weightings: `DH_AMBI_BASIC`, `DH_AMBI_MAX_RE` (a_n = P_n(r_E), r_E the largest zero of
    P_(N+1)) and `DH_AMBI_IN_PHASE`. `dhvani_ambi_weight` exposes the weights.
- Setters refuse non-finite angles, zero vectors and non-rotations, and change nothing. Process
  calls check their buffers' shapes and allocate nothing. The processors hold no signal state.
- **In the bundle:** `[lib].modules` lists `src/ambisonics.cyr` after `src/pan.cyr`.
  `tests/bundle.tcyr` encodes the front.

### Tests

- **`tests/ambisonics.tcyr`** (192 assertions, 13 groups). The oracles are identities, with
  the Legendre, Gauss-Legendre and rotation code on the test side:
  - the addition theorem at orders 0–7;
  - exact quadrature orthogonality of all 64 × 64 pairs;
  - the AmbiX closed forms to order 3, and hand values;
  - rotate(Y(d)) = Y(R·d) for 12 random rotations at every order;
  - the in-phase pattern ((1 + cos γ)/2)^N;
  - max-rE's r_E as the largest zero of P_(N+1);
  - on the octahedron and the icosahedron: gains that sum to 1, constant energy, and an
    energy vector of length r_E;
  - the ramps, the conversions, refusals and alloc-free calls.
- **`tests/acoustics.tcyr`** +3: goonj's `spherical_harmonics(3)` equals `dhvani_ambi_sh(3)`.
  goonj's B-Format through `dhvani_acoustics_decode_bformat_stereo` equals twice the in-phase
  stereo decode.
- **`tests/bundle.tcyr`** +2.
- **Mutation check:** 120 mutants, 115 caught on the first run (ADR 022). Of the 5
  survivors: one test gap, now closed (the rescale's frame stride, now tested over three
  frames); two pieces of dead code, now removed (band 0's stored 1.0 and a redundant
  finiteness loop); and two equivalent.

### Benchmarks

- Three new `bench_dsp.bcyr` rows, per 512-frame block:
  - a moving source encoded at order 3, about 50 µs;
  - an order-3 bus rotated for a turning head, about 440 µs;
  - order 2 decoded to 12 loudspeakers, about 220 µs.

  That is 0.5%, 4.1% and 2.1% of real time at 48 kHz (`BENCHMARKS.md`).

### Not done (demand-gated; roadmap)

- AllRAD and energy-preserving decoders for uneven layouts, binaural decoding, mixed-order and
  2D layouts, FuMa above first order, mirroring and zoom, and a slerped rotation for large
  jumps within a block.

## [2.11.0] — DSD over PCM (DoP): pack, unpack, detect, idle, and the device write

DSD for DACs that take it as DoP (ADR 021), from the DoP open standard v1.1. This is the
first item of the 2.11.x formats line. No dependency or toolchain change (cyrius 6.7.18).

**82 suites, 6,502 assertions, all green headless** (2.10.3: 81 / 6,342). New:
`tests/dop.tcyr` (134); `tests/playback.tcyr` +24, `tests/bundle.tcyr` +2. `cyrius audit`
passes whole: fmt, lint, docs, tests and benches.

### Added — `src/dop.cyr` (ADR 021)

- **A packer,** `dhvani_dop_new(dsd_channels, mode, bit_depth, bytes)`:
  - **`DH_DOP_STD`**: one PCM channel per DSD channel, markers 0x05 / 0xFA, PCM rate = DSD
    rate / 16 (DSD64 176.4 kHz, DSD128 352.8 kHz, DSD256 705.6 kHz).
  - **`DH_DOP_PAIR`**: section 3's channel-pair method for links that stop at 176.4 kHz.
    DSD channel c rides PCM channels 2c and 2c + 1 (the older 16 bits in the lower one),
    markers 0x06 / 0xF9, PCM rate = DSD rate / 32.
  - **Containers**: `(24, 3)` packed (WAV / FLAC), `(24, 4)` ALSA S24_LE, `(32, 4)` ALSA
    S32_LE. The words are integers; DoP never passes through a float.
  - **Input**: DSD bytes MSB-first, one per channel, interleaved (DSDIFF / ALSA DSD_U8).
- **`dhvani_dop_pack(dop, src, n, dst, dst_bytes)`** packs n DSD bytes per channel. Bytes
  that do not fill a frame wait for the next call, and the markers run on across calls, so
  any block cut packs exactly as the whole. `dhvani_dop_frames_for` sizes the output;
  `dhvani_dop_pending` and `dhvani_dop_reset` round it out.
- **`dhvani_dop_idle(dop, dst, frames, dst_bytes)`**: 0x69 idle frames under the running
  markers, to keep a DAC in DSD mode through a pause. The first carries any pending bytes,
  padded, so one idle frame flushes a stream's tail.
- **`dhvani_dop_detect(src, frames, channels, bit_depth, bytes)`**: the method of a PCM
  stream from its first 32 frames (section 4's PCM → DSD rule), or 0 for PCM.
- **`dhvani_dop_unpack(…)`**: DoP back to DSD bytes. It stops at the first frame where
  any channel lacks the marker due (section 4's DSD → PCM rule) and returns the count.
- **`dhvani_dop_pcm_rate(dsd_rate, mode)`** and **`dhvani_dop_pcm_channels(dsd_channels,
  mode)`**.
- Refusals return 0 / −1 and leave the packer as it was. pack, idle, detect and unpack
  allocate nothing. Up to 64 DSD channels.
- **In the bundle:** `[lib].modules` lists `src/dop.cyr` after `src/g711.cyr`.
  `tests/bundle.tcyr` packs one frame.

### Added — DoP to a device (`src/playback.cyr`)

- **`dhvani_playback_write_dop(dev, dop, src, n)`** and
  **`dhvani_playback_idle_dop(dev, dop, frames)`**. Open the DAC with
  `dhvani_playback_open_fmt` at the DoP rate and 24 or 32 bits.
- Each checks, before packing anything, that the packer writes the device's storage layout
  (`(24, 4)` on S24_LE, `(32, 4)` on S32_LE) and channel count. They pack into the module
  scratch and write every frame, retrying a short write.

### Tests

- **`tests/dop.tcyr`** (134 assertions, 12 groups):
  - frame vectors hand-written from the standard's section 2 diagram and section 3 table,
    in all three containers;
  - MPD's `DsdToDop` loop, written out, gives the same 24-bit words for 1–6 channels;
  - squeezelite's DoP silence word, 0x05696900;
  - `unpack(pack(x)) = x` for both methods, three containers and 1–6 channels;
  - block cuts of 1, 3, 7, 64 and 1000 bytes pack as one call;
  - detection's 32 frames, unpacking's stop, refusals, overflow, and alloc-free calls.
- **`tests/playback.tcyr`** +24 (`dop_device_glue`) on vani's fake handle: every mismatch is
  refused before packing; a match packs, then fails at the write.
- **`tests/bundle.tcyr`** +2.
- **Mutation check:** 86 mutants, 83 caught, 3 equivalent (ADR 021). The first run found
  two gaps, closed with +5 assertions: a PAIR stream opening on 0xF9, and a PAIR output
  one byte short.

### Benchmarks

- Two new `bench_dsp.bcyr` rows: `dop pack 1s dsd64 st` and `dop unpack 1s dsd64 st`.
  Packing one second of stereo DSD64 (176,400 S32_LE frames) takes 5.6 ms and unpacking
  it 4.2–4.5 ms, 0.6% and 0.5% of real time (`BENCHMARKS.md`).

### Not done (demand-gated; roadmap)

- Native DSD output (needs vani's DSD format codes), DSD → PCM conversion, polarity
  inversion. DSF and DSDIFF parsing belongs to the file layer.

## [2.10.3] — the 2.10.x close-out: a P(-1) sweep; transients rebuilt, real-input transforms

The last release of the 2.10.x phase-vocoder line. A P(-1) sweep of everything the line
added: the channel lock (2.10.0), transients (2.10.1) and formants (2.10.2), about 1,000
lines in `src/stretch.cyr` and `src/stretch_rt.cyr`. Four audits, each claim proved with a
probe on the 2.10.2 bundle, found the lock and formants sound, doc wording aside. They found
2.10.1's opt-in transients sound only where its tests looked (sparse bursts, stretches
1.25–2, window 2048, 44.1 kHz): five P-1s, among them an endless re-take that silenced a
stream and made an offline call return 0, debts never paid back, attacks off the grid by up
to 25 ms, and a reset of every bin that dipped steady tones by up to 18 dB. The transient
engine is rebuilt to fix them, and its reset and detector redesigned (a user decision,
2026-12-03). Every frame's transforms now take real input: half the butterflies, with the
output moved by rounding only (also a user decision, 2026-12-03).

No dependency or toolchain change (cyrius 6.7.18).

**81 suites, 6,342 assertions, all green headless** (2.10.2: 81 / 6,266).

### Fixed — transients (ADR 009)

- **One attack, one transient.** The gap to the next transient counted from the moved frame.
  At pv > 1 a frame can move back before its attack, and the held frames found the same
  attack again, and again: one burst at 16 kHz and 3× (or at window 8192 and 44.1 kHz) gave
  hundreds of transients, a silent stream that dropped its input, and an offline call that
  returned 0. The gap now runs between attacks, from each one's rough position.
- **Every move is paid back.** A move with no hold was never paid, and a move during a
  payback was snapped away by its last step in one hop over a window. At 0.25–0.4× the debt
  grew to tens of thousands of samples, until the input FIFO overflowed. Every move and
  every change of stretch or pitch now plans the payback again, and the debt stays within
  its bounds (a window ahead; behind, 1.5 windows or what two whole-window hops repay).
- **Attacks land on the grid during a hold or a payback.** The move left out the deviation,
  so attacks there played off the grid by pv × tdev: bursts every 54 ms up to 1100 samples
  out, 16ths at 120 bpm at 0.5× 9–14 ms late. Within 13 samples now.
- **Past a stretch of 2** a frame may move 1.5 windows back (the input FIFO keeps two windows
  behind the next frame; its size is unchanged), and the hold lasts while the held frames
  still hold the attack. Attacks at 3× and 4× landed up to 25 ms early, worse than with
  transients off; within 30 samples now.
- **The end of the input plays.** A transient after `finish()` started a hold the frames left
  could not end. None is taken after `finish()`.
- **A change of stretch or pitch in a hold** plans the hold and payback again. 2.10.2 kept
  both: hops past a window, or under half the new one, and at a 4× speed-up a payback of
  INT64_MAX steps (a division by 0). At exactly 4×, a debt behind the grid left by such a
  change is paid in eighth-hop steps that skip that input; there is no other way to catch up.
- **Switched on mid-stream,** a moved frame no longer reads zeros where input had been: the
  FIFO keeps its margin whether transients are on or off.
- **An attack in the stream's first half window is taken** (the first frame may take a
  transient).
- **`process()` feeds its whole block:** it pulls only into the part already fed, where 2.10.2
  ignored `dh_str_feed`'s count (the long-standing `#must_use` warning) and could lose input.
- **The least gap** rounds up without wrapping near INT64_MAX.
- **A locked transient's frame** sums the channels' magnitudes again before the lock finds its
  peaks (the onset search reuses that row).

### Changed — the reset and the detector (ADRs 008, 009)

- **Only what rose is reset.** At a transient's frame, a region whose peak rose keeps its
  analysis phases, and every other region carries on at the frequency the last frame gave it.
  The held frames reset what rose too. A steady tone through attacks, or through false ones,
  keeps its level: 330 Hz beside bursts in the other channel at 1.5×, 0.310 → 0.477 (0.477
  with transients off); 400 Hz in noise at 0.75×, 0.058 → 0.475.
- **The detector** scores a frame against one a synthesis hop back at least, and a bin rises
  only over the largest bin of that frame within a glide's reach (3000 Hz a second, the
  SuperFlux maximum filter). False transients in 2 s: white noise at windows 512–2048 and
  0.25–1×, 4–32 → 0; a 3% vibrato at windows 2048–8192, 10–35 → 0; at window 256 and
  0.25–0.5×, 32–34 → 3–5. Bursts, kicks and tone bursts are all still found, including
  150 Hz kicks at 4× and window 8192, which a quarter-hop comparison missed. A bin that is
  not finite counts as silent.

### Changed — real-input transforms (ADR 008)

- **`dh_fft_real_fwd` / `dh_fft_real_inv`** (fft.cyr, not a port): n real points through one
  complex transform of n / 2 and a separating pass, 1.9× faster than the complex transform of
  the same frame (196 → 104 µs at 2048). The vocoder's analysis, synthesis, onset search and
  formant envelope use them. **The output moves by rounding only:** at most 1.5e-13 of the
  peak (−257 dB) over a stretch, a pitch shift, the lock, transients and formants. The engine
  still equals the whole-buffer loop, and streams the offline calls, bit for bit.

### Fixed — formants and docs

- **The formant envelope** refuses a frame with a NaN bin or a floor that underflows (2.10.2
  returned an envelope of NaN, which only the gain's fallback kept out).
- **Docs that were wrong:**
  - the locked calls said the output's downmix is `time_stretch_win`'s of the input's downmix
    (it is a stretch of it at its level; a channel that is a mix of the others comes out as
    that mix of their outputs);
  - "unlocked runs each channel alone" (with transients on, the channels share the frames'
    timing);
  - `set_formants` said only a raise's glide read frames made for the old pitch (any change
    does, about three quarters of a window);
  - `set_transients` now says that switching it on in a primed stream comes up short once,
    by up to the 1.5 windows its latency grows;
  - 2.10.1's "0 on white noise" held at 1.5× and window 2048 only, and the steady tone's one
    transient was its end, not its start;
  - the 2.10.2 tests' "beside silence or noise, alone or locked" holds beside noise for
    channels alone only.

### Kept (decided, documented)

- **A slow attack's onset** is its first 16 samples holding a quarter of the peak energy
  (−6 dB), within the 6–15 dB under the peak where Vos and Rasch (1981) put a sound's
  perceived onset. It is the perceived attack that lands on the grid; a 150 Hz kick's
  physical start is (r − 1) × 0.9 ms late.
- **Strong vibrato at large windows** (6% on 880 Hz with its harmonics, at window 4096) still
  fires false transients: a wider glide would hide tonal onsets near the partials sounding.

### Tests

- **+76 assertions:** `tests/stretch_rt.tcyr` +55 (245), `sweep_2_10_3`; `tests/stretch.tcyr`
  +2 (246); `tests/fft.tcyr` +19 (38), `real_transforms_2_10_3`. Every sweep check
  fails on the 2.10.2 sources (21 of 26 there; the rest are the setup's own checks, and the
  streamed re-take aborts the run).
- **2.10.1's tests rewritten:** over the steady bed the attack is measured on the first
  differences (with the bed's phase carried on, |bed + burst| first passes a level at the
  stretch's phase, not the input's); the payback's least count is a window of input.
- **Mutation check:** 63 mutants of the engine, the frame code and the real-input transforms:
  58 caught, 4 equivalent, and 1 that showed a redundant check (`dh_fft_real_prepare`'s
  n < 4: the table for n / 2 refuses n = 2), now removed.
  - **The first run left 16.** Eleven were test gaps, closed: the gap's rounding up, a burst
    reached only after `finish()`, two bursts 40 ms apart, switching off and on over a louder
    tone, both bounds of the move, the hold and payback right after a change of stretch or
    pitch, and a steady tone's level within 2% (5% let a wrong carried frequency through).
  - **The equivalents:** the cheap score check before the rough onset (`dh_pv_transient`
    checks it again), `process()`'s pull into the fed part (the FIFO never refuses input in
    the bounded engine), the first frame's bin-centre frequencies (only a transient at frame
    1 reads them, which the start's gap blocks), and the rise width's floor of 1 (`ceil` of a
    positive width is at least 1).

### Bench

An interleaved A/B against the 2.10.2 bundle (six rounds, load 2.6–4.1; BENCHMARKS.md):
- **The vocoder is 22–33% faster:** a 1 s stereo stretch 138.6 → 93.7 ms, +3 semitones
  173.6 → 135.2 ms, the real-time stretch 1.289 → 0.868 ms a 512-frame block. The controls
  moved −0.9% and −0.5%.
- **Transients on** cost 3.6–6.8% on steady input (0.4–2.4% in 2.10.1); **formants on**, 39%
  over the plain pitch shift (58% in 2.10.2).

## [2.10.2] — formant preservation for pitch shift: an opt-in cepstral envelope kept in place

The third release of the 2.10.x phase-vocoder line (ADRs 008, 009 amended). A pitch shift
can keep the spectral envelope where it was, so a voice shifted keeps its vowels and its
size instead of turning small going up or large going down. Each vocoder frame's bin k is
scaled by A(p · k) / A(k), A the frame's cepstral envelope (Rubber Band R3's), before the
read-back moves every frequency by p. On a vowel, its harmonics land within 2.2–3.6 dB RMS
of the envelope at pitches of 100–300 Hz and shifts from an octave down to an octave up
(6.4 an octave down from 300 Hz), against 9.2–14.4 dB without it. It is opt-in, offline
and in real time, with or without the channel lock and transients. Off, the output is
2.10.1's bit for bit.

No dependency or toolchain change (cyrius 6.7.18).

**81 suites, 6,266 assertions, all green headless** (2.10.1: 81 / 6,198).

### Added — formant preservation (ADR 008)

- **The envelope:** the real cepstrum of the frame's magnitudes, liftered to its first
  sr / 650 coefficients (quefrencies under 1/650 s, so the harmonics of a pitch up to
  650 Hz fall outside), the last at half weight, and transformed back. The lifter is held
  within 2 .. N/4. The log magnitudes are floored 1e-8 under the frame's loudest bin, so a
  level change moves the whole envelope and the gain not at all.
- **The gain:** bin k by A(p · k) / A(k), A(p · k) read by linear interpolation of the log
  envelope (past N/2, A(N/2)), the ratio held within 1/60 .. 60 (±35.6 dB). It runs after
  the phase step and before the synthesis, so the phases, and everything the phase step
  carries to the next frame, are the analysis's. At pitch 1 the frame is left as it is.
- **Channels:** each alone takes its own envelope; locked, every channel takes the
  envelope of their summed magnitudes, one real gain per bin, so a linear relation between
  them (a mono downmix) still holds.
- **The real-time stretcher:** `dhvani_stretcher_set_formants(st, on)` and
  `dhvani_stretcher_formants(st)`. A setting, kept through `reset()`; it takes effect from
  the next vocoder frame, at the pitch set when the frame is made. No latency, no state
  (switched on mid-stream, the output is the always-on stream's bit for bit within a
  window), 0 bytes a block.
- **Offline: `DH_PV_OPT_FORMANTS`** in `dhvani_pitch_shift_ratio_opts` (and
  `dhvani_time_stretch_opts`, where pitch 1 makes it change nothing).

### Why it is built this way

- **Rubber Band R3's envelope, not R2's:** R2's one-sided transform halves the log
  envelope, so it applies the square root of the ratio, half the correction in dB. R3
  squares it back, and interpolates where R2 took the nearest bin. Here the cepstrum is
  two-sided.
- **The whole band:** R3 corrects only up to 10 kHz, which pitched down an octave plays
  the input's 10–22 kHz at 5–11 kHz under the envelope's level, with a step in the gain.
- **One cepstral pass, not the true envelope** (Röbel and Rodet, DAFx 2005). With its
  order set from the pitch, the true envelope tracks a vowel to 0.1–1.8 dB where one pass
  does 2.3–5.6 (single frames, pitches 100–400 Hz). At a fixed order it is no better. It
  needs a pitch track per frame, which an octave error breaks, and 7–42 iterations of two
  FFTs each. On the roadmap as demand-gated.
- **Each channel's own FFTs.** Two channels' cepstra fit in one complex FFT, which would
  halve the cost for stereo, but the butterflies' rounding would mix the channels: a
  channel alone would no longer be its mono shift, bit for bit.

### Measured (`tests/stretch.tcyr`, `formants_2_10_2`, window 2048)

The vowel is an impulse train through the formants of /a/ (730, 1090, 2440, 3400 Hz). The
figure is the RMS distance, in dB with the mean removed, of its harmonics under 4 kHz from
the envelope at the frequencies they land on:

| Vowel pitch | × 0.5 | × 0.75 | × 1.33 | × 1.5 | × 2 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 100 Hz | 2.7 | 2.6 | 2.6 | 2.2 | 2.4 |
| 150 Hz | 3.5 | 3.0 | 2.8 | 2.5 | 3.4 |
| 225 Hz | 3.6 | 3.0 | 3.1 | 3.2 | 3.5 |
| 300 Hz | 6.4 | 3.6 | 3.0 | 3.0 | 3.1 |
| Without (the default) | 13.2–14.4 | 9.6–11.0 | 9.2–9.6 | 10.5–11.0 | 12.7–14.3 |

Without it the harmonics sit on the moved envelope to 0.01 dB, which checks the
measurement. The 6.4: an octave down from 300 Hz, the output's lowest harmonic falls under
the input's, where the envelope is extrapolated.

**Not for lone tones.** A lone partial is its own envelope, so moving it off its peak
drops it: a 440 Hz sine up 5 semitones loses 13.8 dB, a 1 kHz sine goes to the floor
(−35.6 dB). Any partial 650 Hz or more from its neighbours reads as a formant, as in
Rubber Band. White noise is unchanged (within 0.14 dB).

### Fixed

- **The 2.10.1 transient tests put the grid in the wrong place** (test-only; the engine is
  unchanged). They took the place found in the input times the ratio. That place is the
  first sample past a level, some samples into the burst, and the hold plays the attack as
  it was, so in the output it sits that many samples after start × ratio.
  - Over the 200 Hz bed, where |bed + burst| first passes 0.8 up to 40 samples in, the grid
    fell inside the attack: on other noise realizations, a false pre-echo (0.26) and
    attacks off by 0.75 ms. This release's new tests changed the realization, and the
    2.10.1 bounds failed.
  - On a 150 Hz kick it hid a real offset. The onset found is the kick's first 16 samples
    holding a quarter of the peak energy, about 0.9 ms in, so its start lands
    (r − 1) × 0.9 ms late: 0.84–0.88 ms at 2×, where 2.10.1 reported 0.41.
  - Corrected over 10 noise realizations, in ADR 009's 2.10.2 section: noise bursts within
    0.23 ms, over the bed 0.3 ms, over a floor 0.27 ms, all with no pre-echo. The bounds
    on the bursts' envelope (0.25) and the kick's (0.7) are set from them. The transients
    group seeds its own noise, so that tests added before it no longer change it.

### Tests

- **+68 assertions:**
  - `tests/stretch.tcyr` +49 (244), `formants_2_10_2`:
    - the vowel at 150 Hz up and down 5 semitones and at 225 Hz an octave up and down,
      within 4.5 dB kept and over 8 dB off, and the default on the moved envelope to
      0.05 dB;
    - a level change at 2^−20 giving the same output to 1e-12; pitch 1 and silence left
      as they are, bit for bit;
    - a lone sine's pitch, its drop, and the gain's floor of −35.6 dB;
    - channels: a vowel beside silence or noise is its mono shift bit for bit, alone or
      locked (with transients too); locked, the downmix relation to 1e-12;
    - white-box: the lifter's length at its floor and cap; the envelope of a known
      cosine series (each coefficient kept, halved or dropped); a silent or infinite
      frame refused; the gain's interpolation, its ends past N/2, both clamps and a NaN;
    - the engine against the whole-buffer reference, bit for bit, with the formants kept
      alone and locked (390 runs), on samples that overflow the FFT, and at rates 1 and
      5e7 (the lifter at its floor and cap).
  - `tests/stretch_rt.tcyr` +19 (190): the setter, its refusals and `reset()`; the
    stream equal to the offline calls in any blocks at pitches 0.7–2, locked and with
    transients; switched on mid-stream, the off stream's output up to the switch and the
    on stream's within a window; 0 bytes a block through pitch changes and toggles.
- **Mutation check:** 52 mutants on the final code, run on focused copies of the two
  suites: 48 caught, 4 equivalent.
  - **Walking the list before the run found three gaps**, closed first. The whole-buffer
    reference calls the same frame code, so it cannot see a mutant inside it: an envelope
    shared by channels that are not locked, or a stale sum of magnitudes after a
    transient's onset search. Tests of a vowel beside noise, and of bursts beside silence
    locked with transients, now pin both. An infinite bin at Nyquist pins the loudest-bin
    search's last bin.
  - **The equivalents:** clearing the cepstrum's imaginary part (it holds the first
    transform's rounding); interpolating at exactly N/2 (the step is 0); the pitch-1
    shortcut (the gain there is exactly 1, so it only saves the time); and the locked path
    for one channel (its summed magnitudes are its own).

### Bench

An interleaved A/B against the 2.10.1 bundle (six rounds, load 1.9–3.1; BENCHMARKS.md):
- **Off, nothing measurable:** every vocoder row within −0.5% .. +0.9%, the rounds' signs
  mixed, as the untouched controls' (+0.0%, +2.5%).
- **On, a pitch shift costs 54–58% more:** `pitch 1s st formants` 272.42 ms against
  172.69 ms off, `rt pitch formants` 2.714 ms against 1.768 ms a 512-frame block. That is
  two complex FFTs a channel a frame, as many as the analysis and synthesis take, and a
  log and an exp per bin.
- New rows: `pitch 1s st formants` and `rt pitch formants`.

## [2.10.1] — transients kept as played: an opt-in detector, phase reset and ratio-1 hold

The second release of the 2.10.x phase-vocoder line (ADRs 008, 009 amended). The vocoder
can keep attacks as they were played. It finds the onsets as it streams, resets the phase
there, holds ratio 1 across the attack, and makes the time up in the steady frames after
it. The attacks keep the input's envelope and land on the beat grid within 0.15 ms, or
0.7 ms under a steady tone or a noise floor. Without it they smear over about a window
(46 ms at 2048 and 44.1 kHz) and ramp in 1.6–4.9 ms early. It is opt-in, offline and in real
time, with or without the channel lock (a user decision, 2026-12-03). Off, the output is
2.10.0's bit for bit.

No dependency or toolchain change (cyrius 6.7.18).

**81 suites, 6,198 assertions, all green headless** (2.10.0: 81 / 6,074).

### Added — transients (ADR 009)

- **The detector** streams, one frame at a time, on every channel's magnitudes summed. A
  frame's score is the share of its magnitude in bins that rose by 3 dB or more since the
  last frame. It is a transient when that share passes 0.35 and 1.1 × the previous
  frame's, at least 50 ms (of input) after the last one: Rubber Band's real-time rule.
  - Rubber Band counts the risen bins instead. On a steady 440 Hz sine that count took 25
    false transients in 2 s: the far leakage bins swing with the tone's phase. Weighted by
    magnitude, they count for nothing.
  - **Measured:** a steady sine gives 1 (its own start), a vibrato chord 1, white noise 0,
    and four noise bursts 4.
- **At a transient** every channel keeps its analysis phases (the phase reset), the frame
  is moved so the attack plays on the grid, and the next 4 frames hold ratio 1. They
  advance the input by the synthesis hop, so each places the attack where the reset frame
  did.
- **Finding the onset takes two looks.** The frame that passed the detector gives the
  centre of the new energy, from the phase slope across its risen bins (the group delay
  Röbel's 2003 transient detector reads). A frame centred there gives the onset: those
  bins, and the ones that rose since, back in time, and the first 16-sample block that
  holds a quarter of the largest one's energy. The reset frame then re-reads the input
  −(pv − 1) × that offset on, at most half a window either way.
- **The time is paid back.** A hold moves the input position off the nominal grid. The
  frames after it pay that back in equal steps, at least 8 of them, each hop between half
  the nominal hop and a whole window, so no input is read twice or skipped.
  - The deviation is bounded: a window ahead, or what two whole-window hops repay behind.
    A hold that would pass those bounds is shortened, so near a 4× speed-up only the reset
    is left.
  - `finish()` pays back a deviation behind the grid at whole-window hops, so the end of
    the input still plays.
- **The real-time stretcher:** `dhvani_stretcher_set_transients(st, on)`, `_transients(st)`
  and `_transient_count(st)`, the transients taken since `new()` or `reset()`. It is a
  setting, kept through `reset()`, like the channel lock. The detector runs only while it
  is on; switched on mid-stream, the next frame only primes it, so the switch is never
  taken for a transient.
- **Offline: `dhvani_time_stretch_opts(buf, ratio, window_size, opts)` and
  `dhvani_pitch_shift_ratio_opts(buf, factor, window_size, opts)`** take the options as one
  word, `DH_PV_OPT_LOCK | DH_PV_OPT_TRANSIENTS`. Options 0 and `DH_PV_OPT_LOCK` are the
  `*_win` and `*_locked_win` calls, bit for bit, and an unknown bit is refused.
- **Latency:** while transients are on, `latency_frames()` grows by 1.5 windows: a hold's
  lead, plus half a window for a moved frame. `output_delay()` stays the nominal delay.
  Around a transient the output runs off the grid by the deviation, then comes back.

### Why it is built this way (measured, window 2048, 44.1 kHz, stretch 1.5 unless noted)

- **A phase reset alone changes nothing visible.** The roadmap planned one at onsets. On a
  prototype, a noise burst's attack ramped in over about 8 ms, with energy 10 ms early,
  reset or not. A frame plays everything it holds at its own output position. At any
  ratio but 1 those positions drift apart, so the four or so frames that hold an attack
  play it four times, spread over a window. The reset fixes one frame's phases. The smear
  comes from where the frames sit, which is what the hold fixes.
- **Neither look at the onset is enough alone:**
  - The first frame to reach an attack may hold only its first samples, under the
    window's tail. Over a noise floor 32 dB down, the floor's bins that rose by chance
    pulled the energy's centre to the frame's middle: attacks played 5–9 ms early.
  - In a frame centred on an attack, the energy's centre trails the onset by the decay:
    2.4 ms late at 1.5× and 4.9 ms at 2×, on 50 ms bursts.
  - A first frame that holds 34 samples of a 1 kHz burst flags its far bins but not the
    tone's own. Without those, the inverse FFT spreads the missing lobe over the frame and
    put the onset 243 samples early. Hence the bins that rose between the two frames.

### Measured (`tests/stretch.tcyr`, `transients_2_10_1`, stretches 1.25, 1.5 and 2)

The table compares the envelope (largest |x| per ms) within 5 ms either side of an attack
to the input's, as the largest difference (0–1); gives where the attack lands relative to
the grid; and gives the pre-echo, how far the 30 ms before it rise above the input's:

| Input | Transients on | Transients off |
| --- | --- | --- |
| Noise bursts | 0.05, within 0.11 ms, no pre-echo | 0.79–0.96, 4.1–4.9 ms early, 0.64–0.86 |
| 1 kHz tone bursts | 0.06, within 0.14 ms, none | 0.50–0.62, 1.6–3.3 ms early, 0.44–0.59 |
| Noise bursts over a 200 Hz bed at 0.5 | 0.12, within 0.3 ms, none | |
| Noise bursts over noise at 0.02 | 0.02, within 0.07 ms, none | |
| 150 Hz kicks over noise at 0.02 | 0.22, within 0.41 ms, none | |

Probed further (beds up to 0.7, noise floors 0.005–0.05), every attack landed within
0.7 ms. Lengths stay round(frames × ratio).

### Changed

- **One phase step for every case** (`dh_pv_phase_step`): a reset, the lock across
  channels, or each channel alone. `dh_pv_synth` and `dh_pv_lock_frame` are gone.
- **The real-time input FIFO** keeps half a window more behind the next frame while
  transients are on, for a frame that moves back. Its size is unchanged.
- **The default output is 2.10.0's bit for bit:** 391,140 samples hashed through both
  bundles (1–3 channels, offline and streamed, with a pitch change mid-stream).

### Tests

- **+124 assertions:**
  - `tests/stretch.tcyr` +82 (195), `transients_2_10_1`:
    - noise and 1 kHz bursts at 1.25, 1.5 and 2, with the envelope, timing and pre-echo
      bounds both ways;
    - bursts over a 200 Hz bed and over a noise floor, and kicks over the floor;
    - the last attack at 0.5×; exact lengths; stretch 1 equal to the plain vocoder;
    - the detector's counts, and its rules at their exact edges;
    - the onset's two estimates on frames built in the test: the energy's centre weighed
      by magnitude, the quarter-energy threshold, the interpolation within a block, and no
      energy giving 0;
    - dual mono staying equal;
    - the options word, with refusals that allocate nothing.
  - `tests/stretch_rt.tcyr` +42 (171):
    - the setter, the default and the count; latency + 1.5 windows;
    - streaming in any blocks equal to the `*_opts` calls at stretches 0.6, 1.5 and 3 and
      at pitch 1.4 locked;
    - full blocks at pitches 0.25–4 on bursts; 0 bytes allocated while toggled;
      `reset()` clearing the count; a steady tone switched on mid-stream taking none;
    - the placement clamp, the hold's bounds, the payback's steps (the last exactly onto
      the grid), `finish()` mid-hold, the lookahead after transients are switched off, and
      the FIFO's margin at every push.
- **Mutation check:** 65 mutants on the final code: 63 caught, 1 equivalent, and 1 that
  showed a redundant guard, now removed.
  - **The first run**, on the first design (47 mutants), left 20. Most were the hold and
    payback arithmetic, which the burst tests cannot see from outside. White-box tests now
    pin the placement clamp, the hold's bounds, every payback step and the FIFO's margin.
    Two survivors showed redundant code (an options check, a guard in the rise test), now
    gone. Another showed the input FIFO did not need to grow, so it is back at 2.10.0's
    size.
  - **The second run** left 7. Five were in the onset estimates: the magnitude weighting,
    the quarter-energy threshold (raised or lowered), the interpolation's floor term, and
    the no-energy guard. Frames built in the test now pin them. The sixth was a redundant
    guard on the detector's total, now removed.
  - **The three on the detector's gating** (below, Bench) were caught: the priming, and
    the summed magnitudes the lock across channels still needs.
  - **The equivalent kept:** the options check as a mask, or as a bound, refuses the same
    words, because a negative word comes back negative and the caller refuses it.

### Bench

- **Off, the vocoder is within noise of 2.10.0** (`BENCHMARKS.md`, 2.10.1). The first
  A/B found the detector running with transients off: every vocoder row 0.7–1.2% slower,
  the locked offline row 2.9%. It now runs only while transients are on, and the
  magnitudes are summed only for it or the lock across channels.
- **On, the detector costs 0.4–2.4% on steady input:** a 1 s stereo stretch takes 134.45 ms
  against 131.25 ms off, and a real-time block 1.218 ms against 1.213 ms. An attack adds
  three FFTs per channel.
- **New rows:** `stretch 1s st trans` and `rt stretch trans 512`.

## [2.10.0] — an opt-in stereo phase lock for the phase vocoder

The first release of the 2.10.x phase-vocoder line (ADRs 008, 009 amended). The vocoder
can lock its channels' phases, so the phase relation between channels survives a time
stretch or pitch shift: any mix of the output's channels, a mono downmix among them, is
that mix of the input processed, to rounding. The lock is off by default (a user
decision, 2026-12-03): it costs a channel's partials that sit close to a louder partial in
another channel, so existing output is unchanged, bit for bit.

No dependency or toolchain change (cyrius 6.7.18).

**81 suites, 6,074 assertions, all green headless** (2.9.5: 81 / 6,031).

### Added — the channel lock (ADRs 008, 009)

- **How it locks.** Identity phase locking gives every bin of a peak's region one rotation.
  The lock finds the regions once, on the channels' summed magnitudes, propagates each
  peak's phase from the channel loudest there, and gives every channel's bins in the
  region that same rotation. Each channel keeps its magnitudes, so every channel's
  spectrum is its analysis spectrum turned by one shared angle per bin.
- **`dhvani_stretcher_set_channel_lock(st, on)` / `_channel_lock(st)`** on the real-time
  stretcher. It is a setting, kept through `reset()`, and takes effect from the next frame.
- **`dhvani_time_stretch_locked_win` / `dhvani_pitch_shift_ratio_locked_win`,** the offline
  calls with the lock on.
- **Mono is unaffected:** with one channel the lock is the existing locking, bit for bit.

### Why it is opt-in (measured at window 2048, 44.1 kHz)

- **What it gives:** with L and R carrying two tones 12 Hz apart in different proportions,
  plus noise, a third channel (L + R) / 2 comes out as the mean of L's and R's outputs to
  −310 dB. Each channel alone, it is +2 dB off: the phase relation is scrambled. That is
  the mono-compatibility loss Rubber Band documents for its default ("mono mixes from
  stereo can sound phasy").
- **What it costs:** a channel's partial within about 3 bins of a louder partial in another
  channel takes that partial's rotation. 452 Hz alone in one channel beside a louder 440 Hz
  in the other drops 18 dB; 470 Hz vanishes; 520 Hz is untouched. Each channel alone keeps
  them all.
- **Where it matters little:** a source in both channels, with independent noise around
  it, drifts at most 0.12 rad between the channels unlocked.

### Changed

- **The vocoder's frame code is split** into analysis, phase step and resynthesis
  (`dh_pv_analyze`, `dh_pv_lock_frame`, `dh_pv_resynth`), and the peak and region rules
  into two helpers both locks share. The default output is 2.9.5's bit for bit: 391,140
  samples hashed through both bundles (1–3 channels, offline and streamed, with a pitch
  change mid-stream).

### Tests

- **+43 assertions:**
  - `tests/stretch.tcyr` +28, `stereo_lock_2_10_0`: the downmix identity locked (stretch
    0.75 / 1.25, pitch +3) and scrambled unlocked; mono, two equal channels (with silent
    gaps), a silent channel beside a tone or noise, all bit for bit; the loudest of three
    channels keeping its level; the trade-off both ways; non-finite input; refusals.
  - The whole-buffer reference now runs frame by frame, every channel per frame, locked or
    not: 270 comparisons, bit for bit.
  - `tests/stretch_rt.tcyr` +15: the setter, the default, streaming in any blocks equal to
    the locked offline calls, and the lock toggled mid-stream with 0 bytes allocated.
- **Mutation check:** 38 mutants, 32 caught and 6 equivalent.
  - The first run left 11. Five were test gaps, now closed: a pure sine hid how regions are
    found (its sidelobe peaks share one frequency), so a noise case was added; the
    reference choice needed three channels; silent frames needed a gap inside the stream
    and a louder second channel; and an empty buffer skips the engine, so the locked
    calls' own refusals needed one.
  - Four were the peak and region rules, written out twice. Both locks now share them
    (`dh_pv_is_peak`, `dh_pv_region_end`), so a mono test sees a mutant in them.
  - **Six equivalents kept:** the rules' exact-tie choices (three, unchanged since 2.4.0);
    a zero-magnitude peak in a silent frame, which can only turn the phase of what follows
    a silence by one constant angle; the first of equally loud channels as the reference;
    and a mono buffer through the locked path, which gives the same bits by design.

### Bench

- **The default path is within noise of 2.9.5** (`BENCHMARKS.md`, 2.10.0): the split
  costs nothing measurable.
- **The lock costs nothing either:** a locked 1 s stereo stretch takes 141.7 ms against
  141.8 ms unlocked, and a real-time block 1.313 ms against 1.321 ms. Each peak is
  propagated once for all channels.
- **New rows:** `stretch 1s st locked` and `rt stretch lock 512`.

## [2.9.5] — the 2.9.x close-out: a P(-1) sweep; the MPE Profile at level 7F, a SysEx8 abort

The last release of the 2.9.x MIDI line. It is a P(-1) sweep of everything the line added:
the six source files changed since 2.8.3, about 3,800 new lines (SMF extras, the MIDI 1.0
gaps, UMP system messages, SysEx content and MIDI-CI).

The method is 2.8.3's. Four parallel audits, one per area, proved each claim with a probe
before it was fixed, and every behaviour fix has a `sweep_2_9_5` test that fails on the
2.9.4 sources. They found one P-1: the MPE Profile responder refused a Set Profile On at level
7F, the level the Common Rules tell a sender to use, so MPE was never enabled (2.9.4).
They also found 13 P-2s and 26 P-3s. Most were refusals, limits and docs; four were
quadratic or unbounded costs in the SMF and clip code.

No dependency or toolchain change (cyrius 6.7.18).

**81 suites, 6,031 assertions, all green headless** (2.9.4: 81 / 5,806).

### Fixed — the MPE Profile and MIDI-CI (ADRs 015, 020)

- **A Set Profile On at level 7F enables the MPE Profile.** The profile ID's fifth byte is
  its level, and M2-102 §3.2 has a sender use 0x7F, "highest possible", in Set Profile On.
  2.9.4 matched all five bytes, so it NAKed that request 0x04 and never enabled MPE; Set
  Profile Off at 7F was NAKed too. The responder now takes level 01 or 7F, and its replies
  name level 01.
- **Enabling the profile starts its zone fresh** (M2-120 §3.3, §3.5, §3.6). 2.9.4 reset
  only the channels whose zone or role changed. A channel already in the lower zone kept
  its held notes, a Mode 4 set by CC126 (which the profile then ignores), and the
  manager's stored bend: at the profile's range of 48, a stored +1 semitone became +24.
- **Set Profile On over the enabled profile** answers with a Disabled Report for the
  channels it had, then an Enabled Report (M2-120 §3.4). 2.9.4 reconfigured in place with
  one report, under held notes.
- **In the profile's zone:**
  - All Sounds Off (CC120) on a member is `DH_MPE_RX_PASS`, as §4.7 asks; it was
    ignored.
  - An upper zone's MCM is taken while it leaves the profile's channels alone. 2.9.4
    ignored it, so an MPE 1.x upper zone beside the profile could not be changed by MIDI.
  - `rx_set_mono` stops the zone's notes when the response changes, as the mode messages
    do. 2.9.4 kept them sounding, so a mono channel could hold two.
  - `rx_set_zone` ending the profile stops its channels' notes and rests their controls.
- **A Mode 4 note-on with no idle voice takes the held note's own voice** (since 2.9.1).
  With stealing off, a full pool refused the note after stopping the held one, so the
  string went silent; with stealing on, it could take another channel's sounding note.
- **`ci_read` reads the header before checking the body,** so a message with a bad byte in
  its body can still be NAKed 0x41. Its doc said so; the code left the header at −1.
- **Set Profile On and the Enabled / Disabled Reports refuse a channel count other than 0**
  for a group or function block address (M2-101 §7.8, §7.10, §7.11).
- **`mpe_mode_write` checks `m` for Poly On** as it does for Mono On.

### Fixed — SysEx (ADR 014)

- **A SysEx8 end with byte count 15 aborts its message** (UMP §7.8.1):
  `DH_SYSEX_ERR_ABORTED`, the message dropped and its slot freed. Since 2.5.2 it was refused
  as malformed. The message kept its slot, and a later packet on its stream was joined to
  the aborted bytes and completed as a message.
- **Another UMP on a SysEx7 message's group ends it** (UMP §7.7.1). A SysEx8 or Mixed Data
  Set packet on the group does so in `ump_sysex_rx_packet`. The new
  `dhvani_ump_sysex_rx_other(r, w0)` takes the first word of any other UMP the caller
  receives: a message on a group that is not System Real Time ends the SysEx7 there.
- **`ump_mds_packets(n)` is −1 for any size the encoder refuses;** it gave a count, and
  overflowed near INT64_MAX.

### Fixed — MIDI sync (ADR 013)

- **The MTC functions take sample rates of 1 .. 768,000,** the library's ceiling.
  - At a rate of 2^62 the overflow check in `mtc_count_to_samples` divided by zero
    (SIGFPE); at 2^62 + 1 it passed a wrong value.
  - Reverse positions went negative above about 8.9e8 Hz.
  - `mtc_cue_to_samples` refused results that fit above about 35.6 MHz.
  - `midisync_spp_to_samples` refuses the same rates.
- **The MTC follower refuses a byte outside 0..127.** It masked it into a piece, so an EOX
  after pieces 0..6 completed a wrong timecode, and a clock byte started a reverse cycle.
- **A Time Code Offset's time is checked when read,** as the writer checks it. Only the
  Enable, Disable and Clear Event List and System Stop Specials ignore their time; 2.9.1
  read the offset unchecked. The writers refuse a Special event past 5, which is reserved;
  the readers read one as sent.
- **No generator lists more messages than a vec holds.** The quarter-frame generators,
  both directions, and the clock tick generator refuse a block of more than
  `VEC_CAP_MAX` messages instead of reaching `vec_push`'s abort.

### Fixed — Standard MIDI Files and clips (ADR 012)

- **What parses also writes.** The event cap counts the events `write()` emits, one end of
  track per track whether the file has one or not, in both readers. A file of 2^22 events
  with no end of track used to parse, then write one event more than either reader takes.
- **`from_clip` refuses what has no SMF form instead of masking it:**
  - a key, velocity, controller or CC value outside 0..127, or a channel outside 0..15:
    controller 128 was written as a bank select, velocity 200 as 72;
  - a negative position or duration, or a note whose end passes the i64 range. A
    negative duration wrote the note-off before its note-on, so the note hung.
- **Nothing quadratic left in the tempo map or `merge`:**
  - the merged tempo map of a format 0 / 1 file is built by one stable sort; 2 tracks ×
    16,000 interleaved tempos took 6.5 s, now 16 ms;
  - `clip_merge` is one linear merge; 2 × 16,000 interleaved bends took 2.2 s, now 2 ms.
  Both give the same results as before, bit for bit.
- **`to_clip`'s key tables belong to the file.** Each call allocated 48 KiB, so a
  lane-per-track import of 4,096 tracks allocated 210 MB; it now allocates 8.3 MB.
- **Limits:** `tempo_at` past every tick answers with the last tempo (`tick + 1` wrapped);
  `frame_to_tick` saturates at the i64 maximum (it wrapped onto the error codes).
- **A running-status repair is recorded only for an event that is kept.**

### Changed

- **Behaviour a caller can see,** each in the Fixed sections above:
  - the profile changes (fresh zone, CC120, the upper MCM, `rx_set_mono`, `rx_set_zone`);
  - a SysEx8 or data set packet on a group ends its SysEx7;
  - the MTC sample-rate ceiling, and the Special event check;
  - `from_clip`'s refusals;
  - a strict file of exactly 2^22 events with no end of track is now `DH_SMF_ERR_LIMIT`.
- **Four tests that pinned 2.9.x behaviour now pin the specs':** a SysEx7 and a SysEx8
  message on one group moved to two groups (two tests); an MCM on channel 16 beside the
  profile; notes sounding on across `rx_set_mono`.

### Added

- **`dhvani_ump_sysex_rx_other(r, w0)`,** for the UMPs the SysEx assembler does not see.

### Docs

- **ADRs 012, 013, 014, 015 and 020** each have a 2.9.5 section, and their 2.9.x statements
  the sweep proved wrong are corrected in place.
- **The roadmap:** the 2.9.x line is done. Its open items (MIDI-CI property exchange, the
  other universal SysEx codecs, JR timestamps and others) moved to the demand-gated list.

### Tests

- **+225 assertions** in `sweep_2_9_5` groups: smf +54, midi +6, midi_sync +33,
  sysex +44, midi_ci +40, mpe +48.
- **Every behaviour the sweep changed fails its test on the 2.9.4 sources.** The pins,
  which hold what the fixes had to keep, pass there too. Suites that call new API ran there
  with a stub. A test that aborts on 2.9.4 (a vec overflow, a SIGFPE) was proved in a copy
  of its own.
- **Mutation check:** 149 mutants, all caught but 8 equivalents (161 runs in three
  batches: the later two re-checked what the A/B fixes and the earlier survivors changed).
  - **Seven test gaps closed:**
    - a negative fraction in the cue writer;
    - the lowest of two idle voices for a retrigger;
    - the zone's last channel when the profile is enabled;
    - a SysEx event at the event cap;
    - a note left open across tracks (the key tables' generation);
    - a track that starts with one slot left;
    - a negative note position that only the end-overflow check refused, by wrapping. That
      check now subtracts the duration, known to be non-negative, so it cannot wrap.
  - **Redundant code removed:**
    - the responder's disable before it re-enables: `rx_profile_on` starts the zone fresh;
    - `from_clip`'s checks of key, velocity, controller and value, which `add_channel`
      makes.
  - **Eight equivalents kept:**
    - six performance guards whose removal or tightening changes no result: the SysEx7
      group mask's three, the clock count's guard, legato's idle search, and the tempo
      map's in-order shortcut;
    - a boundary that gives the same quarter frame either way (`lo > 0` or `>= 0`);
    - a rounding step in the clock count that cannot run below about 1e16 samples.

### Bench

- **A Mode 4 note-on is about 40% cheaper:** about 210 ns where it was 365. The idle voice
  comes from the walk that stops the held note.
- **Strict SMF parsing costs about 2% more** (1.8 ns an event), for the count of the events
  `write()` will emit.
- **Everything else is within noise of 2.9.4.** The first A/B found four costs in the new
  checks (clock and reverse quarter-frame generators, the SysEx7 search, the Mode 4
  idle search under legato); each was removed before release (`BENCHMARKS.md`, 2.9.5).

## [2.9.4] — MIDI-CI: discovery and profile configuration, and the MPE Profile

The fifth release of the 2.9.x MIDI line (ADR 020, new; ADR 015 amended). Devices can
find each other and agree on a profile with MIDI Capability Inquiry. An MPE receiver can
be set up through the MIDI-CI MPE Profile, which replaces MPE 1.x's MCM, and says which
expression controllers it takes.

No dependency or toolchain change (cyrius 6.7.18). One new module, `src/midi_ci.cyr`, and
one new suite.

**81 suites, 5,806 assertions, all green headless** (2.9.3: 80 / 5,531).

### Added — a MIDI-CI codec (ADR 020)

- **Writers for every discovery and profile configuration message of MIDI-CI 1.2:**
  - discovery and its reply, endpoint inquiry and reply, invalidate MUID, ACK and NAK;
  - profile inquiry and reply, set profile on / off, the enabled / disabled / added /
    removed reports, details inquiry and reply, and profile specific data.

  They write the SysEx payload, for `sysex_write` or UMP SysEx7. Discovery takes 2.9.3's
  `DhSysexIdentity`.
- **`dhvani_ci_read(data, n, msg)`** reads any of them into a `DhCiMsg`.
  - Version 1 messages read without the fields version 2 added. A later version's extra
    fields are skipped.
  - A reserved version bit is `DH_CI_ERR_VERSION`, with the header still read, so the
    receiver can answer with NAK 0x02.
  - Property exchange and process inquiry messages read as headers.
- **Helpers:** MUID checks and `dhvani_ci_muid(x)` (the caller supplies the randomness),
  and profile IDs as one integer, with `DH_CI_PROFILE_MPE` = 7E 31 00 01 01.

### Added — the MPE Profile (ADRs 015, 020)

- **`dhvani_mpe_rx_profile_on(rx, channels)` / `_off`.** The profile's zone is manager
  channel 1 and up to 15 members. In it:
  - pitch-bend sensitivity starts at 48 everywhere and is set on the manager for the whole
    zone;
  - the MCM and CC124–127 are ignored;
  - `dhvani_mpe_rx_set_mono` sets the device's chosen channel response.
- **`dhvani_ci_mpe_respond(rx, muid, data, n, out, lens)`** answers MIDI-CI for the
  receiver: profile inquiries, details inquiries (the channel count, and the features),
  and Set Profile On / Off with their reports, NAKing what it cannot do.
- **The negotiated controllers:** the features reply says pitch bend, channel pressure and
  CC74. The 14-bit bipolar alternatives are not taken; MIDI 2.0 per-note controllers are
  outside the profile. `dhvani_ci_mpe_response_write` sends the Channel Response Type
  Notification.

### Changed

- **`dhvani_mpe_rx_set_zone` on the lower zone ends the MPE Profile,** as does an upper
  zone taking its channels. The zone becomes an MPE 1.x zone, with its ranges.

### Tests

- **+275 assertions:**
  - `tests/midi_ci.tcyr` (225), a new suite:
    - every message's bytes, worked by hand from the spec's tables;
    - version 1 and later messages;
    - the reader's and writers' refusals;
    - payloads framed for MIDI 1.0 and assembled from UMP SysEx7;
    - the MPE Profile negotiation of M2-120 appendix A, run through the responder.
  - `tests/mpe.tcyr` +50 (526), in `mpe_profile_2_9_4`: the profile zone's sensitivity,
    MCM, mode messages, channel response, an MPE 1.x upper zone beside it, and how it
    ends.
- **The new tests need API that 2.9.3 does not have;** 2.9.3's MPE tests pass unchanged.
- **Mutation check: 96 mutants, all caught.**
  - The first run left six. Five were test gaps, now closed:
    - a fifth profile-ID byte out of range;
    - a 17-byte product ID that was refused for its zero bytes before its length;
    - an Added report with channels;
    - and two responder cases each stopped by an earlier check: a reserved responder MUID
      to which the message is addressed, and a message from the responder's own MUID to
      it.
  - **The sixth was a redundant check,** now removed: the responder's range check on the
    channel count, which `rx_profile_on` makes itself.
  - Walking the mutant list before the run found two more redundant checks, also removed:
    a negative-channel guard in the profile zone check, and the responder's copy of it.
  - One mutant is caught by a crash on the path it broke: a missing null check
    dereferences the null.

### Bench

- **The changed MPE paths are within noise of 2.9.3** (`BENCHMARKS.md`, 2.9.4). The A/B
  ran three trees back to back per round: 2.9.3, 2.9.4, and 2.9.4 without `midi_ci.cyr`.
  A first two-tree A/B read every row, untouched ones included, about 3% slower in 2.9.4.
  That was drift between batches, gone when the trees run back to back.
- **New rows:** `ci discovery read`, 190 ns; `ci mpe respond`, 316 ns to answer a details
  inquiry.

## [2.9.3] — SysEx content: the Mixed Data Set, the universal SysEx catalogue, device inquiry

The fourth release of the 2.9.x MIDI line (ADR 014 amended). The UMP assembler takes the
Mixed Data Set it used to refuse, and SysEx payloads can be read for what they are:
universal messages are named from the MMA's table, and device inquiry is written and
read.

No dependency or toolchain change (cyrius 6.7.18).

**80 suites, 5,531 assertions, all green headless** (2.9.2: 80 / 5,383).

### Added — the UMP Mixed Data Set (ADR 014)

- **`dhvani_ump_mds_encode_into(group, mds_id, mfr, device, sub1, sub2, data, n, out)`**
  writes a data set of any length and 8-bit bytes. Each chunk is a header packet and
  14-byte payload packets, and holds up to 57,316 bytes. `dhvani_ump_mds_packets(n)` is
  the packet count.
- **The assembler takes statuses 8 and 9,** which it refused as malformed. Data sets are a
  third kind in the same fixed slots, keyed by (group, MDS ID):
  - chunks must arrive in order;
  - a chunk numbered 0 aborts the set (`DH_SYSEX_ERR_ABORTED`);
  - a chunk count of 0 means unknown, for streaming;
  - a set ends at the chunk whose number is the count.
- **A completed set** reads as any message does, with kind `DH_SYSEX_MDS`, plus its
  header's fields: `dhvani_ump_mds_msg_mfr`, `_device`, `_sub1`, `_sub2`.
- **A chunk's valid-byte count is read as the spec words it:** the packets' bytes, header
  included, so 16 + 2 a packet + the data. cmidi2 reads it as data bytes; ADR 014 says
  why the spec text was followed.

### Added — the universal SysEx catalogue and device inquiry (ADR 014)

- **`dhvani_sysex_universal_read(data, n)`** reads a payload's header: real-time or not,
  device ID, sub-IDs. The sample dump and handshake messages carry data where a sub-ID #2
  would be, and report `DH_SYSEX_NO_SUB2`.
- **`dhvani_sysex_universal_name(rt, sub1, sub2)` and `_group(rt, sub1)`** name every
  message in the MMA's table of universal messages, as it words them. Ranges it hands to
  other documents get the family name, such as "MMC Command" or "MIDI-CI Message".
- **Device inquiry:**
  - `dhvani_sysex_identity_request_write` and `_read`;
  - `dhvani_sysex_identity_reply_write` and `_read`, into a `DhSysexIdentity`: device,
    manufacturer ID, family and member codes, revision.
  - The writers write payloads, for `sysex_write` or `ump_sysex7_encode_into`.
- **`dhvani_sysex_id_to_ump` / `_from_ump`** convert manufacturer IDs to and from the
  UMP's 16-bit MfrID, which SysEx8 and Mixed Data Set headers use.

### Changed

- **A Mixed Data Set packet is no longer `DH_SYSEX_ERR_PACKET`** unless its header is
  malformed. The one existing test that pinned the refusal sends a header claiming 0
  valid bytes, which is still refused, now for that reason.

### Tests

- **+148 assertions** in `tests/sysex.tcyr` (252), in four groups:
  - `mixed_data_set_2_9_3`:
    - a set's packets worked by hand;
    - every size around a packet and chunk boundary, up to 120,000 bytes in 3 chunks,
      assembled exactly;
    - two sets and a SysEx8 message interleaved on one group;
    - the abort, streaming, early-end, overflow, sequence and slot cases;
    - 0 bytes allocated once sized.
  - `mfr_ids_2_9_3`: the spec's Table 21 examples, and every 1- and 3-byte ID
    round-tripped.
  - `universal_2_9_3`:
    - headers, including a SysEx8 payload's;
    - 28 rows named as the table words them;
    - every named (rt, sub-ID #1, sub-ID #2) counted against the table.
  - `identity_2_9_3`:
    - a reply's bytes by hand;
    - 500 random replies through both assemblers;
    - the refusals, which leave the identity as it was.
- **The new tests need API that 2.9.2 does not have.** The one existing test that pinned
  the Mixed Data Set refusal holds, for its malformed header.
- **Mutation check: 66 mutants, all caught.**
  - The first run left one, a test gap: the slot freed after an overflowed set was
    reused by the same MDS ID, which would have taken it anyway. It is now reused by
    another.
  - One check the walk-through found redundant was removed before the run: the "not
    chunk 0" condition on a set's last chunk. An aborted chunk is seen first.
  - Two mutants are caught by a crash on the path they broke: a missing length limit
    reads past the data, and a missing null check dereferences it. A third crashed in
    `assert_streq` on a null name; the test now checks for null first and fails with its
    message.

### Bench

- **The SysEx paths are within noise of 2.9.2** in an interleaved A/B, the SysEx8 row
  included, which now checks for a data set first.
- **New rows** (`BENCHMARKS.md`, 2.9.3):
  - `ump mds 64 KB rt`: 1.372 ms, about 21 ns a byte, as SysEx8;
  - `sysex identity rt`: 101 ns to write and read an Identity Reply.

## [2.9.2] — UMP system messages: clock, SPP and MTC as MIDI 2.0 packets

The third release of the 2.9.x MIDI line (ADR 013 amended). `midi_sync` speaks the
Universal MIDI Packet as well as MIDI 1.0 bytes. Its system messages go as UMP words, its
followers take them, and the SysEx-based MTC messages read straight from either SysEx
assembler.

No dependency or toolchain change (cyrius 6.7.18).

**80 suites, 5,383 assertions, all green headless** (2.9.1: 80 / 5,307).

### Added — system messages as UMP words (ADR 013)

- **`dhvani_ump_system_word(group, status, d1, d2)`** writes the ten MIDI 1.0 system
  messages in the UMP's format (message type 1, UMP spec §7.6): quarter frame, SPP, song
  select, tune request, clock, start, continue, stop, active sensing and reset.
  - It refuses a reserved status (F0, F4, F5, F7, F9, FD), a data byte past 127, and a
    byte the message does not use that is not 0.
- **`dhvani_ump_system_read(w)`** reads one. The bytes a message does not use are not read:
  the spec reserves them for future revisions.
- **`dhvani_midisync_spp_ump(group, pos)`**, and **`dhvani_mtc_qf_to_ump(group, bytes)`**,
  which turns either quarter-frame generator's bytes into words in place.
- **`dhvani_clockfollow_ump(f, w, group, at)` and `dhvani_mtc_follow_ump(f, w, group, at)`**
  follow the group they are given, as §7.6.1 has a receiver choose one. Each word goes
  through the byte path as the bytes it carries, so a follower behaves the same on both
  transports.

### Added — the SysEx MTC readers take a payload (ADR 013)

- **`dhvani_mtc_full_frame_read_payload`, `_user_bits_read_payload` and
  `_cue_read_payload`** read the bytes between F0 and F7. That is what both of
  `sysex.cyr`'s assemblers give, from a MIDI 1.0 byte stream and from UMP SysEx7. Before,
  a message that came through either one had to be framed again to be read.
- To send one over UMP, write it and encode its payload with
  `dhvani_ump_sysex7_encode_into(group, p + 1, n - 2, out)`.

### Tests

- **+76 assertions** in `tests/midi_sync.tcyr` (326), in `ump_system_2_9_2`:
  - every status F0..FF, and every song position, against `spp_write`'s bytes;
  - **two followers fed the same events,** one as bytes and one as UMP words, compared
    after each event:
    - the clock pair: start, 200 blocks of clocks, stop with an SPP, continue;
    - the MTC pair: forward and reverse.

    The UMP followers also see another group's clocks and quarter frames, channel-voice
    words, and other system messages on their own group, and must ignore them.
  - the full frame, user bits and a cue carried through both SysEx assemblers and read
    from their payloads.
- **2.9.1's 250 assertions pass unchanged** on the refactored readers. The new tests need
  API that 2.9.1 does not have.
- **Mutation check: 46 mutants, all caught.** The first run left three, each a test gap,
  now closed:
  - an SPP MSB of −1 OR-ed into the word gives −1, the refusal value, so −2 is tested
    too;
  - a malformed word reads as group 15 under one mutant, so group 15 is now followed in a
    test;
  - a framed message without its F0 is now tested.
  Two checks the mutants showed to be redundant were removed before the run: the
  followers' group-range check (a word's group is always 0..15) and the framed readers'
  data-byte check (the payload readers make it).

### Bench

- **No benchmarked path changed,** and an interleaved A/B against 2.9.1 shows every sync
  and SysEx row within its round-to-round spread (up to 2.8%).
- **New rows** (`BENCHMARKS.md`, 2.9.2):
  - `clock follow ump + bpm`: 55 ns, against 39 ns for the byte;
  - `mtc qf 512 ump 29.97`: 195 ns for a block's quarter frames as words, against 162 ns
    as bytes.

## [2.9.1] — MIDI 1.0 gaps: Modes 3 / 4, data increment / decrement, reverse-play MTC, MTC cueing and user bits

The second release of the 2.9.x MIDI line (ADRs 013 and 015 amended). It fills the gaps
the MPE receiver and MIDI sync left in MIDI 1.0 itself:
- an MPE zone or a plain channel can be monophonic;
- CC96 / 97 step the pitch-bend range;
- MTC runs in reverse as well as forward;
- MTC user bits and cueing messages are written and read.

No dependency or toolchain change (cyrius 6.7.18).

**80 suites, 5,307 assertions, all green headless** (2.9.0: 80 / 5,062).

### Added — MIDI Modes 3 / 4 (ADR 015)

- **Mono Mode On (CC126) and Poly Mode On (CC127) are taken on an instrument's basic
  channel,** as MPE §2.2.3 and Table 1 direct:
  - **an MPE zone:** its lowest member channel. On the manager, or on another member,
    they are ignored;
  - **a non-MPE channel:** an instrument of its own, reaching only itself.
- **Mono On with M puts the instrument's first M channels in Mode 4** and the rest in
  Mode 3 (M = 0: all of them). Poly On puts them all in Mode 3. Both release the
  instrument's held notes, as MIDI 1.0's mode messages do.
- **A note-on on a Mode 4 channel stops the note held there** (§2.2.2). By default the
  held note is released and the new one takes its own voice. With
  `dhvani_mpe_rx_set_legato(rx, 1)` the sounding voice takes the new note instead,
  keeping its envelope, age and expression: a legato transition.
- **Program change and bank select on a Mode 4 member** are `DH_MPE_RX_PASS`, for the
  caller (§2.3.3); on a Mode 3 member they are still ignored.
- **CC124 / 125 (Omni) are ignored in a zone** (Table 1, note 4), and passed to the caller
  on a non-MPE channel.
- A channel that changes zone or role goes back to Mode 3; `rx_reset` puts every channel
  in Mode 3.
- New: `dhvani_mpe_rx_is_mono`, `_rx_set_legato`, `_rx_legato`, `dhvani_mpe_tx_basic`
  (a zone's basic channel) and `dhvani_mpe_mode_write` (`Bn 7E m` / `Bn 7F 00`).

### Added — data increment / decrement for RPN 0 (ADR 015)

- **CC96 / 97 step the pitch-bend range a semitone at a time,** held to 0..127, keeping
  the cents. The value byte is ignored. On a member channel the step applies to the whole
  zone, as any RPN 0 entry does (MPE §2.4).
- **RP-018's text is not public.** The rule is TiMidity++'s, whose source was read: it
  steps the selected RPN's data entry MSB, held to 0..127. It also matches MIDI's own CC
  table, "Data Increment (Data Entry +1)".
- Without RPN 0 selected (null RPN, an NRPN or another RPN), CC96 / 97 answer as other
  CCs do. A step of RPN 6 is ignored: the MCM is a data entry.

### Added — reverse-play MTC quarter frames (ADR 013)

- **`dhvani_mtc_qf_reverse_into(start, frames, sample_rate, rate, offsets, bytes)`** lists
  the quarter frames of a block played backwards: offset i plays sample start − i.
  - Reverse play walks the forward grid down. QF q is on the first sample at or before q
    quarter frames, with the byte it carries forward.
  - So a cycle's pieces go out 7..0, and piece 0 is on the frame its cycle codes, the
    "coded moment" the references describe.
  - Like the forward form, it is stateless and allocates nothing once the vecs have
    grown.
- **The follower takes either direction.**
  - 0..7 completes a forward timecode, and 7..0 a reverse one.
  - A piece 0 or 7 out of turn starts a cycle in its direction, and a cycle cut by a turn
    gives nothing.
  - `dhvani_mtc_follow_direction` reports the last timecode's direction, and in reverse
    `mtc_follow_position_samples` is the sample piece 0 went out on.

### Added — MTC user bits and cueing (ADR 013)

- **User bits:** `dhvani_mtc_user_bits_write(p, bits, flags, device)` and `_read(p, n)`,
  `F0 7F dev 01 02 u1 .. u9 F7`. The 32 bits are binary groups 1..8 (u1 the top nibble),
  and `flags` the two binary group flag bits.
- **Cueing:**
  - `dhvani_mtc_cue_write` writes the set-up form (`F0 7E dev 04 …`: a time code with
    hundredths of a frame, an event number, and optional information as nibbles).
  - `dhvani_mtc_cue_rt_write` writes the real-time form (`F0 7F dev 05 …`, no time).
  - `dhvani_mtc_cue_read` reads either into a `DhMtcCue` (`dhvani_mtc_cue_new`). Its
    getters give the type, event, time, rate, fraction and information.
  - The `DH_MTC_CUE_*` constants name the types, and the `DH_MTC_SPECIAL_*` constants the
    Special event numbers.
- **`dhvani_mtc_cue_to_samples(tc, fraction, sample_rate, rate)`** gives a cue's first
  sample, in integers.
- The Specials that the spec says ignore their time are read with it as sent. A time code
  offset can be a duration that is not a frame label.

### Fixed

- **`dhvani_mtc_full_frame_write` refuses a device outside 0..127.** It masked the device
  to 7 bits, so a device of 0x80 addressed device 0.

### Tests

- **+245 assertions:**
  - `tests/mpe.tcyr` +115 (476), in `modes_2_9_1` and `data_increment_2_9_1`;
  - `tests/midi_sync.tcyr` +130 (250), in `reverse_quarter_frames_2_9_1`,
    `user_bits_2_9_1` and `cueing_2_9_1`.
- **The reverse generator is checked against a model** that finds each quarter frame's
  sample a different way, at every rate, at three sample rates. Generator → follower runs
  in reverse at every rate, and a transport rocking at random (400 legs per rate) checks
  every timecode the follower completes against its direction's rule.
- **On the 2.9.0 sources** a probe written in 2.9.0's API fails all six of its checks:
  - the full-frame writer takes device 128;
  - Mono On on the basic channel is ignored;
  - a second note on that channel leaves the first sounding;
  - CC96 is passed on and the range stays;
  - a 7..0 quarter-frame cycle gives no timecode.

  The other new tests need API that 2.9.0 does not have.
- **Mutation check: 87 mutants, 85 caught, 2 equivalent.**
  - **The clamp at 0 semitones on a decrement:** without it the step passes −1, which
    `range_entry` reads as "leave the semitones", so the result is the same. Kept, so the
    rule does not lean on that convention.
  - **`qf_reverse_into`'s check for a block of 0 or fewer frames:** the walk lists
    nothing for one anyway. Kept as the stated contract, as in the forward form.
  - **Three survivors of the first run were test gaps,** each now caught:
    - a stream that jumps mid-cycle (pieces 0..3 of one timecode, then 2..7 of another)
      could have joined two cycles without the drop on an out-of-order piece;
    - a set-up message 9 or 11 bytes long passed every check but the length guard;
    - a refused cue read could have overwritten the event number without anything
      noticing.

### Bench

- **The changed paths cost nothing measurable** in an interleaved A/B against 2.9.0:
  `mpe rx 64 expr msgs`, `mpe 15-note chord rt`, `mpe rac zone of 15` and `mtc qf 512` are
  within 1.3% of it, inside their own round-to-round spread.
- **New rows** (`BENCHMARKS.md`, 2.9.1):
  - `mtc qf rev 512 29.97`: 118 ns a block, against 162 ns forward;
  - `mpe mode 4 64 notes`: about 340 ns a note-on, which stops the held note and takes a
    voice;
  - `mpe legato 64 notes`: about 130 ns, with no allocation.

## [2.9.0] — SMF extras: lenient reading, per-track tempo maps, a clip that keeps bend, pressure and program

The first release of the 2.9.x MIDI line (ADR 012 amended). It finishes what a DAW meets
first when it imports and exports Standard MIDI Files:
- broken files are salvaged instead of refused;
- a format-2 file's sequences each keep their own tempo;
- a clip keeps pitch bend, pressure and program changes.

Building them also fixed two things in 2.5.0's design: the strict reader refused known
metas longer than defined, and simultaneous notes came back from a round trip reordered.

No dependency or toolchain change (cyrius 6.7.18).

**80 suites, 5,062 assertions, all green headless** (2.8.3: 80 / 4,839).

### Added — a lenient reader (ADR 012)

- **`dhvani_smf_parse_lenient(str)`** / `_parse_lenient_bytes(p, n)` salvage what a broken
  file holds, and `dhvani_smf_check_lenient(str)` / `_check_lenient_bytes(p, n)` give the
  reason when nothing can be salvaged.
- **A file the strict reader accepts reads exactly as strict reads it,** with no repairs.
- **A file it refuses is repaired.** The repair unit is midly's: a track ends at the
  first event it cannot read, and keeps the events before it. The smaller faults are
  repaired in place:
  - A format past 2, or format 0 with several tracks, reads as format 1.
  - Every MTrk chunk is read, however many the header declares, up to the 65,535 a
    header can count.
  - A chunk whose length runs past the end is the rest of the bytes.
  - Running status carries over a meta, sysex or system-common event.
  - A data byte ≥ 0x80 reads as 127, as mido's `clip` does.
  - A system message in a track is dropped with its data bytes.
  - A meta the reader refuses is dropped: shorter than defined, a tempo of 0, or a type
    of 0x80 or more.
- **What still refuses:** no `MThd`, a header cut short or under 6 bytes, a bad division,
  no MTrk chunk, and the event cap.
- **Each kind of repair is a bit.**
  - `dhvani_smf_repairs(s)` returns the `DH_SMF_FIX_*` bits and `dhvani_smf_repair_count(s)`
    the count; `dhvani_smf_repair_name(bit)` names a bit.
  - A file read strictly, or built, reports 0.
- **A salvaged file is an ordinary file object.** It converts to a clip, and `write()` of
  it reads back strictly with the same events.
- **Modelled on midly and mido,** whose sources were read, not run.
  - Every prefix of a valid file salvages exactly the whole events before its cut.
  - Of the 3,000 random mutants the strict reader is tested on, 1,217 it refuses are
    salvaged, and every salvage writes a strictly valid file.

### Added — per-track tempo maps (ADR 012)

- **A format-2 file's tracks each have their own tempo map.** They are independent
  sequences. 2.5.0 merged every track's tempo metas into one map, so one pattern's tempo
  moved another's notes. In a format-2 file whose second track has no tempo meta, a note
  on it lasted 36,000 frames, timed by the first track's tempos, instead of 48,000.
- **`track_*` forms work for any format:** `track_tempo_at`, `track_tick_to_seconds`,
  `track_tick_to_frame` and `track_frame_to_tick`. Formats 0 and 1 read the file's map
  through them, bit for bit.
- **`dhvani_smf_track_to_clip(s, t, sample_rate, name)`** converts one track: one lane per
  track for a format-1 import, or one pattern of a format-2 file.
- `to_clip` times each track through its own map.

### Added — a clip that keeps pitch bend, pressure and program changes (ADR 012)

- **`DhMidiClip` gains `messages`:** pitch bend, channel pressure, poly pressure and
  program change as `DhMidiEvent`s, sorted by position. rust-old's clip held only notes
  and CCs, so an imported file lost the rest.
  - Adders: `dhvani_midi_clip_add_pitch_bend`, `_add_aftertouch`, `_add_poly_aftertouch`
    and `_add_program_change`. Each refuses a value or channel out of range with
    `DHVANI_ERR_INVALID_PARAMETER`.
  - `dhvani_midi_clip_messages(c)` and `messages_in_range[_into](start, end)`, which
    allocates nothing once `out` has room.
  - `DhMidiEvent` getters: `note`, `velocity`, `controller`, `value`, `pressure`,
    `program`.
  - `merge`, `quantize` and `event_count` cover the messages. `transpose` moves a poly
    pressure's key with the notes.
- **`to_clip` keeps them, and `from_clip` writes them.**

### Changed

- **A known meta longer than defined is read,** strict mode included. The spec tells a
  reader to "ignore everything past what they know about". 2.5.0 refused it, against
  ADR 012's own rule of tolerating what the spec says to ignore. A tempo of 4 bytes is its
  first 3; a shorter meta still refuses. The builder still writes only the defined
  length.
- **`from_clip` writes control changes before the note-ons at a shared tick.** The order is:
  1. earlier notes' offs;
  2. CCs;
  3. program change, channel pressure and pitch bend;
  4. note-ons;
  5. poly pressure;
  6. zero-length notes' offs.

  A bank select now precedes its program change, which precedes the note it is for.
- **The file-wide time functions refuse a format-2 file with a ppq division:** `tempo_at`,
  `tick_to_frame` and `frame_to_tick` return `DH_SMF_ERR_FORMAT`, and `tick_to_seconds`
  returns NaN. Such a file has no file-wide map, so any answer would be a guess. An SMPTE
  division is still answered.
- **`to_clip` orders simultaneous notes by their note-ons.** It inserted each note as it
  closed, so a chord came back from clip → SMF → clip in close order. A grid clip now
  round-trips exactly.

### Fixed

- **`to_clip` was quadratic on files with several tracks.** It inserted each event into
  the clip's sorted vecs, and interleaved tracks insert mid-vec. 16 tracks × 3,000 notes
  and CCs took 38 s; one stable merge sort per kind now takes 0.14 s.

### Tests

- **+223 assertions:**
  - `tests/smf.tcyr` +164 (330), in three groups (`clip_messages_2_9_0`,
    `track_tempo_2_9_0`, `lenient_2_9_0`); one pin changed: an end of track of length 1
    now reads;
  - `tests/midi.tcyr` +59 (152), in `clip_messages_2_9_0`.
- **On the 2.8.3 sources:**
  - the format-2 tempo test's note lasts 36,000 frames instead of 48,000;
  - the multi-track `to_clip` test takes 38 s against its 1 s bound;
  - the shared-tick order test finds the CCs after the note-ons.
  The other new groups need API 2.8.3 does not have.
- **Mutation check: 68 mutants, 66 caught, 2 equivalent.**
  - Six were caught by a crash rather than a failed assertion, each on a path the mutant
    broke.
  - **The upfront tick checks in `from_clip`:** `add_channel` / `add_meta` refuse the same
    ticks, and `from_clip` fails on that. The checks are removed, for notes and CCs too.
  - **The truncation before a format-2 tempo map is rebuilt:** nothing removes an event,
    and re-adding the same tempos replaces them in place, so the rebuilt map is the same.
    It is kept so a rebuild stays from scratch.
  - Changes made after the run were re-checked by hand, and each is caught:
    - the 65,535-track cap fails its test without the cap;
    - the one-pass lenient parse fails the strict-first test without its strict pass;
    - the sorted-list shortcut and the per-track map fetch in `to_clip` each fail a test
      when broken.

### Bench

- **`smf parse` and `smf write`** are within noise of 2.8.3 in an interleaved A/B.
- **`to_clip` on one track costs 8% more** (the new `smf to_clip 10k ev` row: 1.85 ms
  against 1.70). The build gathers every event and then adds it in order, a second pass
  that keeps several tracks linear: 38 s became 0.14 s.
- **New rows:** `smf lenient 10k ev`, 721 µs for a valid file (one strict pass, the cost
  of a parse), and `smf salvage 10k ev`, 725 µs (`BENCHMARKS.md`, 2.9.0).

## [2.8.3] — the 2.8.x close-out: a P(-1) sweep; a pitch raise glides in, a bypass restarts cleanly

The last release of the 2.8.x live-path line. It is a P(-1) sweep of everything the line
added: the 8 source files changed since 2.7.2, about 2,100 new lines (the streaming
resampler, the low-latency plan, the minimum-phase oversampler, the low-delay crossover,
live node state and the graph-node forms).

The method is the 2.6.3 one. Four parallel audits, one per area, proved each claim with a
probe before it was fixed, and every fix has a regression test (`sweep_2_8_3` groups) that
fails on the 2.8.2 sources. They found four P-1s:
- a pitch raise left silence in the real-time pitch shift's output (since 2.4.1);
- the pitch node's latency was wrong after a pitch change (a 2.8.2 claim);
- the low-latency halfband design gave NaN near half the rate;
- an overflowed allpass section kept its NaN.

They also found P-2s, mostly refusals, limits and docs. Two fixes needed a decision (user
decisions, 2026-12-02):
- a pitch raise now glides in;
- every processor now restarts cleanly when it leaves a bypass. The rust-old ports
  replayed state frozen at the bypass, and the user asked that they work correctly rather
  than keep rust-old's behaviour (ADR 005).

No dependency or toolchain change (cyrius 6.7.18).

**80 suites, 4,839 assertions, all green headless** (2.8.2: 80 / 4,634).

### Fixed — the real-time pitch shift (ADR 009)

- **A pitch raise no longer leaves silence.**
  - A raise read the stretched samples already made at the new pitch at once. The output
    ran ahead of its input, and `process()` filled the shortfall with silence. On 2.8.2
    at window 1024: 14 frames for +1 semitone, 80 for 1 → 2, 848 (18 ms) for 0.25 → 4,
    about 0.85× `latency_frames()` at worst.
  - Now, when the input in hand does not cover the raise, that span plays at the largest
    rate below the new pitch that it covers, with that rate's read-back kernel. If none
    above the old rate fits, it plays on at the old one. The raise lands once that span
    has played: 16 ms from pitch 1 at window 1024 and 48 kHz, 32 ms from 0.5, 53 ms from
    0.25. From a steady stream the span usually plays on at the old pitch; a real glide
    takes slack, as after a lowering.
  - Every lowering, and every change the input in hand covers, takes 2.8.2's path: from
    the same state, the same output bit for bit.
  - Measured: no short block after any single change between 0.25 and 4 at windows 256,
    1024 and 2048, nor under random changes over the whole range or as a vibrato.
- **Stepping off pitch 1 left silence too** (1 → 0.999: 14 frames). Pitch 1 reads with no
  taps, so 2.8.2's prime gave no room for the 16 that every other pitch reads with.
  `latency_frames()` now counts them at pitch 1 as well (see Changed).

### Fixed — graph nodes (ADR 019)

- **The pitch node reports its real delay.** 2.8.2 reported frames in minus frames out,
  which a pitch change does not move. After 1 → 0.5 the output was 640 frames later than
  reported, and the plan stayed current. The node now reports the new
  `dhvani_stretcher_output_delay()`, and a pitch change makes the plan stale.
- **At a stretch other than 1** the pitch node passes input through undelayed. It now
  reports latency 0 then, and does not prime the stretcher. With a graph of another
  channel count it does not prime either.
- **While the pitch node drains after `finish()`**, its latency keeps the value `finish()`
  saw. It used to fall to 0, so the plan read stale on every drain cycle.
- **The multiband compressor's node** asks its latency live: 0 under the compressor's own
  `set_bypass()`, which leaves buffers undelayed. It kept reporting 256 + delay.
- **A node's latency reads as at most `VEC_CAP_MAX`.** Two queries answering 2^62 in
  series wrapped the plan's total.
- **Leaving the graph's bypass restarts the node's processor** (ADRs 003, 005; a user
  decision, 2026-12-02).
  - The graph does not run a bypassed node, so 2.8.2, like rust-old, replayed what its
    processor held when it came back: a reverb's tail, filter history, a pitch shift's
    buffered frames, a compressor's or limiter's old gain reduction.
  - Leaving the bypass now calls the node's reset. Every node form registers one: the
    processor's `reset()`, or the denoiser's stream clear, which keeps the noise estimate.

### Fixed — leaving a bypass restarts the processor (ADR 005: a rust-old divergence; ADRs 010, 011)

- **A processor leaving its own bypass now restarts as a fresh stream.** It clears what
  its `reset()` clears: delay buffers, filter state, detector envelopes. It keeps its
  settings.
  - The bypass leaves buffers untouched and does not run the processor, so its state
    froze. rust-old's `set_bypass` only sets a flag, so un-bypassing replayed the frozen
    state.
  - Measured on 2.8.2, in 48,000 frames of silence after un-bypass:
    - a 300 ms delay gave 14,376 non-zero frames;
    - the reverb gave 30,501;
    - a peaking biquad at Q 20 rang out at 2.27, louder than the 0.8 tone that left it;
    - the low-delay multiband compressor replayed 383 frames of a tone at full level;
    - the denoiser replayed 1,024 frames.
  - Frozen compressor, limiter and de-esser envelopes ducked quiet audio after un-bypass
    with gain reduction from before it.
  - Covered: the biquad, SVF, compressor, limiter, de-esser, delay line, modulated delay
    (its LFO restarts at phase 0, as in `reset()`), reverb, parametric EQ and multiband
    compressor (band envelopes included).
  - The denoiser clears its stream but keeps its learned noise estimate, a model of the
    environment rather than of the signal.
  - Setting the state a processor already has changes nothing, and nothing allocates.
- **A parametric-EQ band switched back on starts from zero state,** whether by `set_band`
  or through its live config handle. The EQ remembers each band's flag from the last
  block.
- **The graphic EQ restarts every band on its first block after skipped ones,** when
  re-enabled by `dhvani_geq_set_enabled` or the live settings handle. The API is unchanged:
  jalwa's DSP tests pass against the new bundle, 42 of 42.
- **Steady-state output is unchanged.** With no bypass toggled, every processor touched
  here gives 2.8.2's output bit for bit, measured on noise for 19 processors.

### Fixed — the low-latency resampling plan (ADR 017)

- **The halfband design no longer gives NaN near half the rate.** 1 − kk lost its digits
  to cancellation. Between a high rate and one under about 300 Hz:
  - 768 kHz → 1 Hz came out silent;
  - 50 Hz → 768 kHz came out half NaN;
  - 768 kHz → 80 Hz BEST aliased at −84 dB.
  The difference is now computed without cancellation below k = 1e−3. Designs above
  that keep their bits, including every oversampler design. A plan with a non-finite
  coefficient is refused.
- **An overflowed allpass section no longer keeps its NaN.**
  - A finite sample near ±1e308 could overflow a section, and the NaN stayed for the rest
    of the stream. A halving's sum could also overflow.
  - Every IIR stage now reads a sample as 0 when it is non-finite or its magnitude is at
    least 2^512 (1.3e154): one integer test on the exponent at the stage's entry.
  - Below 2^512 no section can overflow. A first-order allpass section's l1 gain is
    1 + 2|c|; the largest |c| any design reaches is 0.979, and the deepest branch has 7
    sections. So every value stays below 2^560, far inside the f64 range, and nothing
    inside the recursion needs a test.
  - A NaN, an Inf or a burst near 1e308 now gives exactly the output of 0s there.
  - Every real sample keeps its bits. Offline and streaming stay identical.

### Fixed — the streaming resampler (ADR 017)

- **`process()` takes all of its input or none of it.** With output left unpulled after
  `push()`, it took part or none of a block and returned the frames written, so the caller
  could not tell input was lost. It now refuses up front with `DHVANI_ERR_LENGTH_MISMATCH`
  and changes nothing. `process()` alone behaves as before.
- **A refused `new()` keeps only its plan.** 8 kHz → 768 kHz, stereo, max_block 2^20 left
  3.2 GB of stage FIFOs behind; it now uses 2 KB.
- **The stage FIFOs no longer hold the lookahead.** At 768 kHz → 1 Hz, max_block 1, they
  take 95 KB instead of 784 MB. The output and the schedule are unchanged.
- **A per-instance frame limit replaces overflow.** Position products overflowed i64 after
  about 181 days at 768 kHz. `push()` and `process()` now refuse with `DHVANI_ERR_DSP`
  past a limit fixed in `new()`, until `reset()`. `output_frames(n)` refuses what they
  would: a negative n (`DHVANI_ERR_INVALID_PARAMETER`) or one past the limit.

### Fixed — the oversampler (ADR 018)

- `up()` and `process()` refuse a buffer rate above 768 kHz. factor × rate wrapped to 0
  or below.
- **The minimum-phase chain reads a bad sample as 0.**
  - One NaN or Inf made the rest of its block non-finite: a NaN at frame 0 gave 512
    non-finite frames of 512. A finite burst near ±1e308 also overflowed its sections.
    2.8.2 cleared the state only at the end of each block.
  - Now each IIR stage applies the low-latency resampler's entry rule: a non-finite sample,
    or one at or above 2^512, reads as 0. That covers the up stages and the down stages,
    including what the stage in the middle leaves at the top rate.
  - A NaN, an Inf or a burst now gives exactly the output of a 0 there, and the output is
    always finite.
  - The end-of-block scrub is gone. Every real sample keeps its bits.

### Added

- **`dhvani_graph_node_set_reset(node, fp)`**: a node's reset fn(state), which the graph
  calls when the node leaves its bypass.
- **`dhvani_oversampler_graph_node_set_stage_reset(node, rfp)`**: the reset of the stage
  an oversampler node runs, such as `dhvani_lim_reset`, so the stage restarts with the
  chain.
- **`dhvani_stretcher_output_delay()`**: how late `process()`'s output is at stretch 1.
  It is frames in minus frames out, plus how far settings changes moved the output
  timeline, and it holds through a drain.

### Changed

- **`dhvani_stretcher_latency_frames()` at pitch 1 counts the read-back's 16 taps**, and
  `prime()` pushes it: 1,041 frames at window 1024, 2,065 at 2048 (2.8.2: 1,025 and
  2,049). A pitch change after priming has room for the kernel it reads with. At other
  pitches nothing changes.
- **40 of the 675 low-latency plans between the 15 standard rates** change in the last
  bits: every plan with a stage at k < 1e−3. The rest, and the oversampler, are unchanged.

### Docs

- ADR 019 corrected:
  - the pitch node's latency;
  - the multiband node's "the fixed field is right";
  - "realigns by recompiling". The plan reports compensation delays for the host to
    apply, as rust-old does; the processor delays no path. README and the RT-safety guide
    say so too.
- ADR 017: the spec does not cover what folds through a halfband's own transition (−63 dB
  for 27 → 21 kHz at 192 → 44.1 GOOD). `resample_hq.cyr`'s header corrected; the
  lookahead figures and the passband error per quality in `resample_mp.cyr`.
- The multiband `latency_frames()` doc covers the low-delay mode. The oversampler
  documents its −1 for a negative frames field.
- The graph-node docs state their preconditions: the graph's channel count, the
  convolution node's `channels`, and the oversampler node counting only the chain's
  latency.

### Tests (+205)

- **The stretcher and the graph:**
  - `tests/stretch_rt.tcyr` +26 (114):
    - no short block after raises at three windows and four phases, nor under random
      changes;
    - impulses come out `output_delay()` late, and the delay holds through a drain;
    - 0 bytes;
    - white-box tests of the glide's two fit checks;
    - a covered raise takes the 2.8.2 path;
    - a 16 kHz tone through a glide's span;
    - `set_stretch` during a glide.

    One pin moves: pitch 1's lookahead, 1,025 → 1,041.
  - `tests/graph_nodes.tcyr` +25 (98):
    - the stale plan after a lowering;
    - stretch 1.25 and a channel mismatch;
    - the drain;
    - un-bypassing in the graph, for every node with state.

    The 2.8.2 test that pinned "the lag holds" now asserts the opposite.
  - `tests/graph.tcyr` +14 (167): the latency clamp, and the reset hook on 1 → 0 only.
- **The resamplers and the oversampler:** `tests/resample_rt.tcyr` +15 (108),
  `tests/resample_mp.tcyr` +20 (65), `tests/resample_hq.tcyr` +3 (107) and
  `tests/oversample.tcyr` +16 (153).
- **The bypass class:**
  - `tests/multiband.tcyr` +21 (206), `tests/eq.tcyr` +11 (44), `tests/delay.tcyr` +10 (76)
    and `tests/denoise.tcyr` +8 (65);
  - `tests/biquad.tcyr` +7 (52), `tests/graphic_eq.tcyr` +7 (42), `tests/svf.tcyr` +5 (41)
    and `tests/reverb.tcyr` +5 (34);
  - `tests/compressor.tcyr`, `tests/limiter.tcyr` and `tests/deesser.tcyr` +4 each.
- **Checked against 2.8.2:** run on the 2.8.2 sources, every behaviour assert fails.
  - Suites that call a new function compile there with a stub.
    - `stretch_rt` then fails 14, among them 161 short blocks over the changes and 379
      under random ones.
    - `graph` fails 8 and `graph_nodes` 16.
  - `resample_mp` compiles without its guard asserts, and fails 23.
  - The rest fail 2 to 15 asserts each.
  - The asserts that pass there are preconditions, no-op guards, 0-byte pins or the
    bit-identity pin.
- **Mutation check: 106 mutants, 105 caught, 1 equivalent and deleted.**
  - The sweep: 37 mutants over every fix, 27 caught at first.
    - 9 of the 10 survivors are caught by tests added for them: always gliding, the
      glide's kernel, each fit check alone, `set_stretch` during a glide, the
      resampler's plan check, the allpass scrub, the even branch's zeroing and the
      low-latency plan's guard. The scrub and the branch zeroing were later replaced by the
      entry screen, along with their code.
    - The last was equivalent and its line is gone: the glide loop's lookahead bound, which
      the first-frame check implies to within half a frame.
  - The bypass and residual rounds, run on scratch copies so no repo file was mutated:
    - 39 over the processors' bypasses, all caught. One was caught only after the delay
      test's blocks were made longer than the delay.
    - 13 over the graph's reset hook and the node registrations, all caught.
    - 17 over the IIR entry screens: each site, removal, and the threshold moved either
      way. All caught.
  - The entry screen replaced a first scheme, which tested every branch output and cleared
    the state per sample. That scheme was correct, and its 12 mutants were caught, but it
    cost up to 12.5% on the oversampler bench.

### Bench

Interleaved A/Bs of the 2.8.2 and 2.8.3 bundles over every row the changes touch
(`BENCHMARKS.md`, 2.8.3):
- **No cost above the noise** for the stretcher and the pitch shift (offline and real
  time), the streaming and low-latency resamplers, the filters, delays, reverb, EQ and
  dynamics, and the multiband compressor. Each is within 0.97–1.02 of 2.8.2.
- **The minimum-phase oversampler pays 2.6% at 2× and 4.4% at 4×** for its IIR entry
  screens. A first per-branch scheme cost 8.7% and 12.5% there, and was replaced.

## [2.8.2] — graph-node forms

The third release of the 2.8.x live-path line. Graph nodes now report their state live, as
rust-old's `AudioNode` methods do, and a compiled plan can say when it has gone stale. The
streaming processors get node forms on top of that: compressor (plain and keyed), limiter,
saturator, convolution, denoiser, the oversampler with its stage, and the real-time pitch
shift (ADR 019).

No dependency or toolchain change (cyrius 6.7.18). The graph's existing behaviour is
unchanged except for a bypassed node's latency, below.

**80 suites, 4,634 assertions, all green headless** (2.8.1: 79 / 4,523).

### Added

- **Live node state** (`src/graph.cyr`, ADR 019; ADRs 003 and 005 amended):
  - `dhvani_graph_node_set_latency_query(node, fp)` and
    `dhvani_graph_node_set_finished_query(node, fp)`: fp(state) is asked each time the
    latency or the finished flag is read. Without a query the fixed fields answer, as
    before.
  - `dhvani_plan_is_stale(plan)`: 1 once some node's latency differs from the latency
    compile read, so `total_latency()` and the compensation delays no longer hold.
    Recompile and swap. A control-rate call; it allocates nothing.
- **Node forms** (`src/graph_nodes.cyr`, new). Each wraps a processor the caller keeps,
  copies input 0 into its output, processes it in place and supports bypass. Each one's
  output is its processor's, bit for bit, and a cycle allocates nothing.
  - `dhvani_comp_graph_node(comp)`, and `dhvani_comp_graph_node_keyed(comp)` with input 1
    as the key; `dhvani_lim_graph_node(lim)`; `dhvani_saturator_graph_node(sat)`. Latency 0.
  - `dhvani_conv_graph_node(conv, channels)`: latency one block, or 0 with an empty IR,
    asked live. The constructor makes the channel state the first block would.
  - `dhvani_denoiser_graph_node(dn)`: window − 1, or 0 under the denoiser's own bypass.
  - `dhvani_oversampler_graph_node(os, fp, state)`: a stage inside the 2× / 4× chain,
    linear or minimum phase, at the chain's latency (ADR 018 amended).
  - `dhvani_stretcher_graph_node(st)`: the real-time pitch shift, a stretcher at stretch 1
    (ADR 009 amended).
    - It primes the stretcher on its first block, and on the first after a reset.
    - Its latency is the delay primed in: frames in minus frames out, exactly how late
      the output is. Pitch changes from +24 to −24 semitones kept it.
    - After `finish()` it drains the tail and then reports itself finished.
- **`dhvani_stretcher_is_drained()`** (`src/stretch_rt.cyr`): 1 after `finish()` once
  every output frame has been pulled.

### Changed

- **A bypassed node reports latency 0** (ADR 005). The processor copies input 0 through
  it undelayed; rust-old reported its latency anyway, so the other paths were compensated
  for a delay that was not there. Bypassing or un-bypassing a latency node now makes a
  plan stale.
- **`dhvani_plan_latency_frames(plan, id)` asks the node now**, as rust-old does. It used
  to read the same fixed field the plan was compiled from.

### Tests (+111)

- **`tests/graph_nodes.tcyr` (73, new):** every node against its processor run
  directly, bit for bit: the compressor at two block sizes, keyed and unkeyed, the limiter,
  the saturator, the convolution at 200-frame blocks against a 128-frame partition, the
  denoiser, the oversampler with a saturator at 2× and 4× in both phase modes, the pitch
  shift running and draining, and the multiband compressor in its low-delay mode. Then
  each node's latency, impulses through the oversampler and the pitch shift, the stale
  plan after each kind of change, a chain of every node (latency the sum, 0 bytes a
  cycle) and a compensated parallel path.
- **`tests/graph.tcyr` (+31):** the live queries, a negative latency, the finished
  flag, staleness after a moved latency, bypass and un-bypass, a recompile, and 0 bytes
  per `is_stale`.
- **`tests/stretch_rt.tcyr` (+5):** `is_drained`.
- **`tests/bundle.tcyr` (+2).**
- **Mutation check:** 25 mutants, 24 caught. The survivor removed `is_drained`'s check
  of the finished flag. The output limit already implies it (−1 until `finish()`), so the
  check is gone.

### Bench

| row | what | 1st run | 2nd run |
|-----|------|--------:|--------:|
| `graph 4 nodes st 512` | one graph cycle: a source, then compressor, limiter, 2× minimum-phase saturator and denoiser nodes, 512 stereo frames | 1.108 ms | 1.026 ms |
| `direct 4 procs st 512` | the same copy and the same four processors called directly | 1.082 ms | 1.013 ms |

The graph costs 13–26 µs a cycle over the direct calls (1.3–2.4%): the dispatch, each
node's copy of its input, and the output zeroing. Both runs were full-file audit runs at a
load average near 6.

## [2.8.1] — low-latency filter options

The second release of the 2.8.x live-path line: low-latency forms of the resampler, the
oversampler and the multiband crossover, beside their linear-phase forms, which stay the
default. The crossover the roadmap named was minimum phase. Measured, that cannot sum flat,
so a low-delay complementary FIR split, which does, takes its place.

No dependency or toolchain change (cyrius 6.7.18). Every linear-phase path gives the same
bits as 2.8.0.

**79 suites, 4,523 assertions, all green headless** (2.8.0: 78 / 4,372).

### Added

- **The minimum-phase halfband, `dh_rsm_iir_halfband(a, t)`** (`src/resample_hq.cyr`):
  - the polyphase elliptic IIR halfband (Valenzuela & Constantinides), two branches of
    first-order allpass sections;
  - the order and coefficients for a transition and an attenuation come from the Jacobi
    theta series;
  - checked bit for bit against an independent Python prototype, and its response
    evaluated from the sections. GOOD's 120 dB outer stage needs 10 sections, where the
    FIR needs 40 taps a side.
- **`dhvani_oversampler_new_min_phase(factor, channels, max_block, quality)`** (ADR 018
  amended): the same 2× / 4× chain from those halfbands, to the same spec.
  - Its delay is 2 / 4 / 5 base frames at 2× DRAFT / GOOD / BEST, against 27 / 79 / 199,
    and 3 / 5 / 7 at 4×.
  - `dc_delay()` gives it exactly at 0 Hz; `latency_frames()` rounds it. The delay rises
    toward the passband edge (20.7 frames at P, 2× GOOD): the trade.
  - Aliases stay within the spec: the clipped 9 kHz tone's 17.1 kHz alias is −146 dB at 2×
    GOOD (FIR: −155).
  - The chain costs about half the FIR's.
- **The low-latency resampler** (`src/resample_mp.cyr`, ADR 017 amended):
  - `dhvani_resample_multistage_min_phase` (offline, the oracle) and
    `dhvani_resampler_new_min_phase` (streaming), with `is_min_phase()` and `dc_delay()`.
  - **All the band-limiting moves to IIR halfbands**, and the fractional stage runs
    between oversampled rates with a short linear-phase kernel: 8 taps a side at GOOD.
    48 → 44.1 kHz is 48 → 96 → 88.2 → 44.1.
  - **Lookahead:**
    - 5 frames at 48 ↔ 44.1 kHz GOOD, against 79–85;
    - 78 source frames at 768 → 44.1 kHz, against 1,827.
  - **The signal is 2–5 output frames late** at low frequencies.
  - **The spec is the oversampler's:** the passband flat to A dB, and every alias or
    image folding into it A dB down (60 / 100 / 130). The halfbands let through what lands
    in the transition band, between P and (2 − P) of the lower Nyquist. The linear-phase
    plan stops that too.
  - **Measured:**
    - passband tones: GOOD −118 to −125 dB, BEST −145 to −151;
    - aliases into the passband: GOOD −123 to −140 dB, BEST −152 to −165.
  - **The streamed output is the offline output, bit for bit**, at any block sizes,
    primed or not.
  - A non-finite sample entering an IIR stage reads as 0, in both paths.
- **The low-delay crossover, `dhvani_mbcomp_new_low_delay(crossovers, sample_rate,
  channels, taps, delay)`** (`src/multiband.cyr`, ADR 011 amended), with
  `dhvani_mbcomp_is_low_delay()`.
  - The linear-phase split with every lowpass centred at `delay` frames (1 .. (taps − 1)
    / 2) instead of the half-length. Its window rises over `delay` frames and falls over
    the rest.
  - **The bands still sum to a pure delay**, of 256 + `delay` frames (`latency_frames()`),
    to ≤ 1e-9, because they still telescope.
  - **What the delay costs is isolation.** At a 2 kHz crossover with 1,023 taps, the top
    band holds 500 Hz at −137 / −73 / −60 / −46 dB for delays 511 (linear) / 255 / 127 /
    63, a latency of 16 / 10.6 / 8 / 6.6 ms at 48 kHz.
  - At `delay` = (taps − 1) / 2 it is `new_linear_phase()`, bit for bit.

### Changed

- **`dhvani_resampler_finish()` sets stage lengths by one general rule:** each stage's
  natural length, the last cut to the output length. That is the linear plan's lengths
  in general form; the 2.8.0 suite, offline equality included, passes unchanged.

### Tried and dropped

- **A cepstral minimum-phase fractional kernel.** The kernel itself was right: it matched
  numpy to 1.6e-11. But the resampler reached only about −53 / −93 / −122 dB against
  60 / 100 / 130.
  - The log floor that keeps the cepstrum well-conditioned leaves a flat stopband plateau
    up to 32 cycles per sample.
  - A polyphase resampler folds all of it onto DC: the branch gains spread by 2.4e-4.
  - Without the floor, BEST sat on an f64 limit of about −131 dB.
  - BEST was to be stated at 120 dB for that design (a user decision). The IIR plan meets
    130, so it is stated at 130.
- **A minimum-phase FIR multiband crossover** (the roadmap's third item).
  - Made minimum phase band by band, the uncompressed sum notches at the crossovers:
    −17.7 dB with four, −42 dB with seven. Every band gets its own delay.
  - As differences of minimum-phase lowpasses, the top band leaks the lows at −10 dB.
  - The FIR split that sums exactly is the low-delay complementary one, built instead
    (Added, above).

### Tests (+151)

- **`tests/oversample.tcyr` (+36):** the minimum-phase chain's latencies (all six), its
  DC delay, its flat magnitude, its aliases at every quality, the impulse peak, streaming,
  stereo, NaN, reset, 0 bytes, and its stage designs.
- **`tests/resample_hq.tcyr` (+13):** the halfband designer, covering section counts,
  golden coefficients and the evaluated response.
- **`tests/resample_mp.tcyr` (45, new):** the plan shapes, the spec on tones, the DC delay,
  bad samples and lengths.
- **`tests/resample_rt.tcyr` (+28):** the low-latency stream against the offline path bit
  for bit for every shape (lengths 0–20,001, 999–1,009 included), the schedule, the
  latency bound, the exact lookahead and DC delay, 0 bytes, and reset after a NaN.
- **`tests/multiband.tcyr` (+27):** the low-delay crossover's refusals and latency, its
  pure-delay sum with 2, 4 and 8 bands, its isolation at the documented points, the
  half-length case against linear phase bit for bit, the impulse peak, DC, the self-keyed
  sidechain, `set_crossovers`, reset, 0 bytes and host block sizes.
- **`tests/bundle.tcyr` (+2).**
- **Mutation check.**
  - Oversampler and designer: 21 mutants, all caught, 5 of them after new tests (designs
    that still met the spec, and the one latency that rounds up).
  - Resampler: 21 mutants, 20 caught, 6 after new tests. The odd-frame wait of the
    streaming IIR doubling is equivalent under the current plans; it stays as a guard.
  - Crossover: 12 mutants, all caught.
- **A/B:**
  - the linear-phase oversampler against 2.8.0's, 720 random blocks, bit for bit;
  - the linear-phase crossover against 2.8.0's, 24 configurations (1–4 crossovers, mono
    and stereo, 255–1,279 taps, a sidechain), bit for bit;
  - the offline linear resampler is untouched.

### Bench

| row | linear phase | low latency |
|-----|-------------:|------------:|
| one 512-frame stereo block, 44.1 → 48 kHz GOOD | 0.91 ms (`rs rt`) | 0.49 ms (`rs mp`) |
| one 4,096-frame mono block, 768 → 44.1 kHz GOOD | 0.63 ms | 0.44 ms |
| 512 stereo frames, saturator, 2× GOOD | 426 µs (`sat 2x os`) | 210 µs (`sat 2x mp`) |
| the same at 4× | 657 µs | 391 µs |
| 512 stereo frames, 3 bands, 4,095-tap FIR crossover | 1.73 ms (`mbcomp lp4095`) | 1.69 ms (`mbcomp ld4095`) |

The low-latency resampler and oversampler also cost less. IIR sections are cheaper than
long FIRs, and the resampler's fractional kernel shrinks from about 80 taps a side to 8.
The low-delay crossover costs what the linear-phase one does: the same convolutions, only
the delay line is shorter (2,303 frames of latency down to 511 at delay 255).

## [2.8.0] — the streaming resampler

The first release of the 2.8.x live-path line. Until now dhvani resampled only whole
buffers. `DhResampler` (`src/resample_rt.cyr`) converts a fixed source rate to a fixed
target rate live, in blocks of any size, allocating nothing per block. It runs ADR 017's
multi-stage plan, and its output is `dhvani_resample_multistage`'s bit for bit. ADR 017
is amended.

No dependency or toolchain change (cyrius 6.7.18). The offline path's output is unchanged
bit for bit.

**78 suites, 4,372 assertions, all green headless** (2.7.2: 77 / 4,306). `cyrius audit`
passes whole.

### Added

- **`DhResampler`**, with the stretcher's shape:
  - `dhvani_resampler_new(src_rate, target_rate, channels, quality, max_block)`;
  - `push` / `pull`, and `process(in, out)`;
  - `prime`, `finish`, `reset`;
  - `latency_frames` (input lookahead), `delay_frames` (what `prime` adds) and
    `output_frames(n)` (the frames the next n-frame block gives);
  - accessors for the rates, channels, quality, max_block, stage count, frames in and out,
    and whether it is finished.
- **The offline output, bit for bit.** Each stage keeps a FIFO of its input and computes
  an output frame once every input frame it reads has arrived, with the offline stage's
  per-frame loop and summation order. `finish()` gives every stage the length the offline
  path gives it, so the end is computed against silence exactly as offline. Any push and
  pull block sizes give the same bits.
- **A fixed schedule for live use.** Output frame 0 is input frame 0, behind
  `latency_frames()` of lookahead: 85 frames at 48 → 44.1 kHz GOOD, 1,827 at 768 →
  44.1 kHz. `prime()` instead puts `delay_frames()` of silence in front.
  - After N frames in, ceil(N · target / source) frames are then always out, and
    `process()` writes exactly that: 480 frames for every 441 at 44.1 → 48 kHz.
  - The output is the offline output delayed by `delay_frames()`.
  - The silence is emitted rather than computed, so the delay needs no alignment to the
    plan's phase period (44,100 source frames at 44.1 → 44.101 kHz).
- **Memory is fixed in `new()`.** push, pull, process, prime, finish and reset allocate 0
  bytes. A push is taken in part only when unpulled output backs the stages up.
- **One plan for both paths.** `dh_rsm_plan` builds every stage's filter (the halfband
  taps, and the fractional stage's p / q and kernel table) for the offline call and the
  streaming one alike.
  - The offline path now runs it and matched its 2.7.2 form bit for bit over 700 random
    calls.
  - The streaming stages are new per-frame code, so the offline functions stay an
    independent oracle.

### Tests (+66)

- **`tests/resample_rt.tcyr`** (65 assertions):
  - every plan shape streamed and compared with the offline output bit for bit, unprimed
    and primed: one fractional stage each way, halvings and doublings with and without
    one, exact powers of two, the interpolated table, the same rate. The three qualities,
    1–3 channels, lengths 0–20,001 (odd ones included), NaN / −Inf / −0 samples, 1-frame
    pushes and pulls of any size;
  - `process()` keeping its schedule however large `out` is;
  - the latency bound, checked one input frame at a time;
  - max_block pushes taken whole after a pull, and the back-up when nothing is pulled;
  - 0 bytes per call, the argument checks, and `reset()`.
- **`tests/bundle.tcyr`** (+1): the resampler through the dist, 441 frames in, 480 out.
- **Scratch:** 240 random streams at rate pairs up to 64× apart, bit for bit.
- **Mutation check:** 28 mutants.
  - 24 were caught on the first pass.
  - Two were caught by tests added for them:
    - `finish()` taking a halving's length as floor(n / 2): every down-path test length
      had stayed even through every halving;
    - `process()` pulling one frame past its schedule: every test sized `out` to exactly
      the schedule.
  - One was redundant and is gone: chunking pushes by max_block, which the FIFO's room
    already does.
  - One is equivalent and kept as a guard: the FIFO drop's clamp to the frames stored.

### Bench

Three new `bench_dsp.bcyr` rows (`BENCHMARKS.md`, 2.8.0; load average 4–6):

| row | time |
|-----|-----:|
| `rs rt 512 st 48k` (one 512-frame stereo block, 44.1 → 48 kHz GOOD) | 0.91 ms |
| `rs rt 1s st 48k` (86 such blocks) | 79–81 ms |
| `rs rt 768k->44.1k 4096` (one 4,096-frame mono block, GOOD) | 0.63 ms |

- A block costs 8% (44.1 → 48 kHz stereo) and 12% (768 → 44.1 kHz mono) of the time it
  carries.
- A second of audio streamed in blocks costs less than the offline call on the same
  second (98–103 ms), which allocates and fills output-long buffers per stage.

### Docs

- ADR 017 amended (2.8.0): the design, verification and cost above.
- `docs/guides/rt-safety.md` lists `DhResampler`, and points live rate conversion at it
  rather than the offline calls.
- README, `port-audit.md`, `state.md` and the roadmap: 2.8.0 is done, and 2.8.1 is next.

## [2.7.2] — hardening: what the 2.7.1 docs pass found

While writing every function's doc comment in 2.7.1, the agents reported places that broke
the project's own rules: a public call that could abort the process, a bound that let a
NaN through, a bad value that stayed in state. This release checks each report against the
code and the oracle, sweeps each class for every member (the reports named about half), and
fixes them. ADR 005 gains a 2.7.2 section.

Finite, in-range input gives the same bits as 2.7.1 everywhere: for the oscillator and the
LFO that means any frequency below the sample rate. No dependency or toolchain
change (cyrius 6.7.18).

**77 suites, 4,306 assertions, all green headless** (2.7.1: 77 / 4,165). `cyrius audit`
passes whole.

### Fixed

**Public calls that aborted the process** (CLAUDE.md: never let a public entry point reach
`vec_get`'s `exit(1)`).
- Eight result accessors indexed straight into `vec_get`, as the oracle indexes its public
  fields (and panics). An index out of range, negative included, now answers as the other
  accessors already did:
  - NaN: `waveform_min` / `waveform_max` (channel or peak), `zcr_per_channel`,
    `spectrum_magnitude`, `onset_strength`;
  - −1: `beat_position`, `onset_position`;
  - 0 (null): `spectrogram_frame`.
- Six calls walked a buffer's frames field past its storage into `vec_get`: zcr, R128
  loudness, `interleaved_to_planar`, `stereo_to_mono`, `downmix_5_1_to_stereo` and
  `routing_apply`. They now clamp to the storage, as ADR 005's shapes rule has it. R128
  also refuses a negative channel count.

**A wrong result.** `analyze_dynamics` clamped its reads to the storage but divided its
sums by the frames field, so such a buffer's RMS and LUFS came out low. It now divides by
the frames it read, and reports those as its frame count.

**NaN parameters.** A clamp passes a NaN through (as Rust's `f32::clamp` does), and a stored
NaN parameter makes every later output NaN.
- **Setters that clamp refuse a NaN.** The value is kept, and they return
  `DHVANI_ERR_INVALID_PARAMETER` where they returned 0. A caller that ignores the code is
  unaffected. These are:
  - `set_mix` on the biquad, svf, EQ and convolution;
  - the LFO's `set_depth`, the graphic EQ's `set_band`, and CC 74 brightness;
  - the modulated delay's `set_params`, for feedback and mix.
- **Constructors that clamp refuse a NaN with 0:** `delay_new` and `moddelay_new`
  (feedback, mix), `conv_new` (mix) and `gs_new` (attack, release).
- **A biquad or svf design whose coefficients come out non-finite is a pass-through**, as a
  too-low rate already was. A NaN frequency or a NaN or infinite gain gives one. The EQ,
  graphic EQ, de-esser and K-weighting all design through the biquad.
- **`deesserparams_validate` rejects NaN.** The oracle's `freq_hz <= 0.0`,
  `reduction_db < 0.0` and `q <= 0.0` let one through.
- **The modulated delay reads the clamped feedback and mix.** The oracle clamps them onto
  its delay line in `set_params`, but `process` reads the raw params, so a feedback above 1
  ran away. A NaN or infinite rate no longer holds the LFO phase at NaN.
- **The MIDI route keeps its note bounds in 0..127.** A negative bound was stored as given;
  the oracle's `u8` cannot hold one.

**A bad value that stayed in state** (ADR 005's first rule).
- **Convolution.** A non-finite input sample enters the block as 0, and a non-finite IR
  sample is read as 0. The first made the wet output NaN for the IR's whole length, the
  second for good. The output is now the output for 0 there, bit for bit.
- **Gain smoother.** A non-finite target is skipped (current is kept and returned), and
  `reset()` refuses one. One NaN or Inf target left the smoothed gain NaN for good.
- **Oscillator and LFO.** A phase, or the triangle's integrator, that went non-finite
  restarts at 0, where a fresh one starts. One NaN or infinite frequency held it at NaN.

**Oscillator and LFO phases wrap at any frequency** (user decision; this reverses a 2.3.2
parity pin).
- **The oracle** subtracts 1 once when the phase reaches 1. So at or above the sample rate
  the phase grew without bound, and the saw, square and triangle left −1..1: its square at
  1.7× the rate reached 10.4 by the 8th sample. A negative frequency ran the phase down for
  ever. `tests/oscillator.tcyr` had pinned that square since 2.3.2.
- **Now** a phase that leaves [0, 1) either way wraps back as x − floor(x), the new
  `dh_wrap01`. A frequency past the rate aliases as a sampled one does: a sine at the rate
  + 440 Hz plays the 440 Hz sine. A negative frequency runs the phase backwards.
- **Below the sample rate the output is unchanged, bit for bit.** In [1, 2) the wrap is
  the oracle's x − 1.

### Checked, not changed

- **ADSR with an infinite stage time.** Reported as a bad cast. `f64_to` saturates (+Inf
  gives `INT64_MAX`), so the stage never ends, as the oracle's saturating `as u64` makes it.
- **zcr of a 0-channel buffer** is a NaN rate, the oracle's 0 / 0.
- **Graph nodes fix `finished` and latency when they are built**, where the oracle's trait
  methods are asked each time. Nothing changes that yet. It is now a requirement of 2.8.2's
  node forms in the roadmap, since the pitch shift's latency moves with its settings.
- **Helpers the oracle keeps private** (convolution's `process_block`, key's
  `pearson_correlation`, beat's autocorrelation and peak picking) take unchecked indices.
  They are not entry points, and their callers pass valid ones.

### Tests (+141)

Every fix has a regression test that fails without it: delay 13, gain smoother 11, error
10 (`dh_wrap01`), biquad 10, zcr 9, svf 8, LFO 8, oscillator 7, convert 7, waveform 6,
onset 6, MIDI routing 6, de-esser 6, loudness 5, convolution 5, stft 4, and 2–3 each in
voice, routing, EQ, dynamics, beat, analysis and graphic EQ.
- `tests/oscillator.tcyr`'s 2.3.2 pin of rust-old's square at 1.7× the rate is replaced.
  The new `phase_wraps_past_the_sample_rate` keeps its first two oracle samples, pins the
  wrapped phase sequence bit for bit, and bounds the output.
  `frequency_past_the_rate_aliases` checks a sine at the rate + 440 Hz and at −440 Hz
  against 440 Hz.
- `tests/svf.tcyr`'s `in_range` helper used the negated form, which passes a NaN. It now
  calls `dh_in_range`.
- **Mutation check:** 50 mutants, each undoing one guard. 44 were caught on the first
  pass. Of the other 6:
  - four were per-coefficient finiteness checks in the biquad and svf designs, each
    redundant because a NaN frequency or gain spoils several coefficients at once. Each
    design now tests the sum of its coefficients once, and removing that test is caught;
  - one was equivalent: clamping a negative route maximum to 0, which the min ≤ max rule
    already does. The line is gone;
  - one was real: no test ran the modulated delay with a mix above 1. A new assertion
    does.

  Re-runs on the revised code caught all 12 of their mutants. Those were the folded sum
  tests, the delay's raw feedback and mix, and each guard in its final exponent-bit form,
  including a mask off by one bit.
- **The phase wrap:** 13 mutants, all caught. They covered `dh_wrap01`'s three parts, the
  wrap test in each of the oscillator and the LFO (removed, off by one exponent, or the
  oracle's single subtract), and the negative branch of an earlier two-compare form.

### Bench

A/B of the 2.7.2 bundle against 2.7.1 (`BENCHMARKS.md`, 2.7.2):
- **The per-sample and per-block guards cost within noise:** ±1 ns per sample on the
  oscillator, LFO and gain smoother, and under 1% on the modulated delay and convolution
  blocks. The finiteness tests read the exponent bits; an earlier `f64_abs` form cost the
  triangle oscillator 10%.
- **The phase wrap costs nothing measurable.** The oscillator and the LFO match 2.7.1. The
  wrap's one integer test, `(phase >> 52) >= 0x3FF`, replaces the oracle's float compare
  and also catches a negative, NaN or infinite phase. A two-compare form had cost them
  2 ns a sample.
- **A biquad redesign costs 6 ns more (+5%)** for the coefficient-sum test. That is paid per
  `set_params`, not per sample.
- **Four new `hotpath.bcyr` rows** time paths that gained a guard and had no row:
  `osc_sample triangle`, `lfo tick sine`, `gain smoother step` and `biquad set_params`.

## [2.7.1] — the 2.6.3 sweep's untaken refactors, and the docs debt

The second and last release of the 2.7.x debt line. It has two parts:
- **the untaken refactors**, each kept only with a measured win;
- **the docs debt**: every fn the audit's docs check flagged now has a doc comment, so
  `cyrius audit` passes whole for the first time.

The 2.6.3 sweep left seven refactors on the table. Each was tried here as its own change and kept only if it met two conditions:
- **bit-identical output**, against the 2.7.0 module compiled beside it under other names;
- **a bench win in an isolated A/B**: the bundle without the change against the bundle with
  it, four rounds in alternating order.

Six are kept (with the halfband split done in the interpolator too), and one is dropped.
No behaviour change, no dependency or toolchain change (cyrius 6.7.18).

**77 suites, 4,165 assertions, all green headless** (the CI shape; 2.7.0 had 77 /
4,153). Every refactor gives the same bits. The 12 new assertions cover the new fast paths,
which the mutation check showed the suites did not reach (below).
- `cyrius audit` passes whole (exit 0) for the first time: fmt, lint, docs, tests and
  benches.

### Kept

| change | row | before → after |
|--------|-----|----------------|
| **Stretcher:** `dh_str_pump` reads its window and writes its hop without an accessor call per sample (`dh_str_in_at` is gone) | `pitch 1s st +3 st` / `rt stretch 1.25 512` | 181–182 → 178–180 ms / 1.30 → 1.27–1.28 ms |
| **Halfband decimator:** frames whose taps all lie inside the buffer take a loop with no bounds checks | `rs hq 768k->44.1k 1s` | 121–126 → 97–103 ms (−18%) |
| **Halfband interpolator:** the same split | `rs hq 44.1k->768k 1s` | 114–117 → 104–106 ms (−9%) |
| **Denoiser:** the ring and queue positions live in locals for the block, written back around each frame | `denoise stereo 512` | 453–455 → 442–455 µs (−1 to −2%) |
| **Clock follower:** the 24-interval sum is kept as intervals come and go, not re-summed on each tempo read | `clock follow F8 + bpm` (new) | 169 → 39 ns |
| **MPE:** Reset All Controllers on a manager walks the voice pool once, not twice per zone channel | `mpe rac zone of 15` (new) | 3.6 → 0.66 µs |
| **G.711:** the four i16 converters call their codec directly, not through a fn pointer per sample | `g711 alaw i16 rt 4096` (new) | 92 → 86 µs (−7%) |

- **The stretcher hoist** was 2.7.0's open item: the offline vocoder had become 3–5% slower
  when it moved onto the engine. With the hop's FIFO writes hoisted as well, the offline
  vocoder is now 1–4% faster than 2.6.3 (`BENCHMARKS.md`, 2.7.1).
- **Bits:** each change was compared against its 2.7.0 module, compiled beside the new one
  under other names:
  - the stretcher: 788 offline calls, plus the whole-buffer reference in `tests/stretch.tcyr`;
  - the resampler: 650 conversions (1–3 channels, 1–9001 frames, 9 rate pairs, 3 qualities,
    NaN / Inf / −0, and 1 s at 768k → 44.1k BEST);
  - the denoiser: 48 blocks (1–3 channels, windows 512 / 2048, blocks of 0–20000 frames,
    NaN / −Inf, a reset);
  - the clock follower: 200,000 random bytes, with transport, song position, zero, negative
    and huge intervals, and resets;
  - MPE: 60,000 random messages, 6,011 of them Reset All Controllers, with zone changes,
    every voice compared;
  - G.711: every integer from −70000 to 70000, and codes from −4096 to 4095.
- **Mutation check:** 20 mutants of the new code, all caught.
  - The existing suites caught 14.
  - The other 6 survived, and the new tests below kill them:
    - 4 halfband edge conditions that let a frame take the fast path one or two frames
      early or late. They read a slot just outside the input, where the outermost tap's tiny
      weight, times the near-zero memory there, changed nothing the spec tests could see.
    - `reset()` not clearing the follower's sum: no test read the tempo after a reset.
    - Reset All Controllers reaching channels past its zone: no test held a note outside the
      zone while it was sent.

### Tests (+12)

- **`tests/resample_hq.tcyr`, `stages_read_only_their_input`:**
  - Both halfband stages read an input with NaN slots on both sides. The test reads it
    through a vec header that points at the middle, so a wrong fast path reads a NaN.
  - The output must match the bounds-checked loop bit for bit, at every length across the
    edge regions, for two filters, mono and stereo.
- **`tests/midi_sync.tcyr`, `follower_reset_clears_the_tempo`:** after a reset, the tempo
  comes from the new intervals alone (150 BPM exactly after 120).
- **`tests/mpe.tcyr`, `rac_stays_in_its_zone`:** Reset All Controllers on the lower manager
  centres a member note. A note on channel 9, outside the zone, keeps its bend and
  pressure.

### Dropped

- **A single NaN scrub in the multiband FIR split.** It cleaned the input once, into
  lowpass 0, and copied it to the others. The output was the same bits.
  - Against the 2.7.0 bundle it looked 1.5–2.3% faster on `mbcomp lp4095 st 512`.
  - The isolated A/B showed no win: 1.448 / 1.447 / 1.450 / 1.536 ms → 1.530 / 1.441 /
    1.452 / 1.526 ms. The convolution dominates the row.
  - The apparent gain was code layout: rows whose code did not change moved by up to ±5%
    between the two bundles.

### Bench file

- **`tests/bench_dsp.bcyr`** has three new rows, for the paths no row timed:
  - `clock follow F8 + bpm`: one clock byte, then the tempo read;
  - `mpe rac zone of 15`: Reset All Controllers on a 15-member zone, 15 notes held;
  - `g711 alaw i16 rt 4096`: 4096 16-bit samples to A-law and back.

### Docs — every function documented

- **All 463 fns the docs check flagged now have a doc comment:** 333 in `src/` and 130
  test, bench and fuzz helpers. `cyrius audit` passes whole for the first time.
  - The most were in `midi_v2` (51), `midi` (41), `capture` (22) and `graph` (18).
  - Public fns follow the house form, `# name(args) -- what it does`, with units, ranges and
    sentinel returns. Helpers get a plain sentence, and bench rows `# row: ...`.
- **Sources.** Most comments come from the Rust `///` docs in `rust-old/`, checked against
  the Cyrius body. Where the port differs, the comment says what the Cyrius code does:
  - integer codes and sentinels instead of `Result` / `Option`;
  - f64 throughout;
  - the `*_into` forms that do not allocate;
  - -1 for a `None` channel.
- **Comments only.** The diff against the tree before the pass adds 557 comment lines in 82
  files and changes no code line. A script checks this: every inserted line is a `#`
  comment that is not an attribute.
- **Wrong comments corrected (5):**
  - `meter`'s `peak_db`, `rms_db` and `peak_hold_db` said "0.0 if out of range". They
    return -200 dB, the floor.
  - `tests/proptest.tcyr`'s `make_ramp` said its ramp spans [-1, 1]. It runs from -1 to
    1 - 2/n.
- **Every release keeps the audit whole:** a new fn lands with its doc comment
  (`roadmap.md`).

## [2.7.0] — window-sized scratch for the offline phase vocoder

The first release of the 2.7.x debt line (`roadmap.md`). The offline time stretch and pitch
shift kept output-long scratch: two accumulators the length of the output, and for a pitch
shift the whole stretched signal as well. That came to about 3.4 GB for a 10-minute stereo
pitch shift at ×4. They now run the real-time stretcher's engine, whose scratch is one
window per channel. The output is unchanged bit for bit, but for pitch exactly 1 (below).
No dependency or toolchain change (cyrius 6.7.18).

**77 suites, 4,153 assertions, all green headless** (the CI shape; 2.6.3 had 77 /
4,137). New: 16 in `tests/stretch.tcyr` (69 → 85).
- **Checked against 2.6.3:** run on the 2.6.3 sources, the new scratch and pitch-1 groups
  fail (the scratch doubles from 1 s to 2 s: 2.97 → 5.79 MB). The equality group passes
  there, as it must: the 2.6.3 loop is its reference.
- `cyrius audit`: fmt, lint, tests and benches pass. Its docs check still fails on the 463
  older undocumented fns: 2.7.0 adds none, and the fns it removes were documented.

### Changed — `dhvani_time_stretch*` / `dhvani_pitch_shift*` (ADRs 008, 009)

- **The offline calls drive the streaming engine.** They feed the buffer through
  `DhStretcher` one window at a time, pull into the output as it comes, then call
  `finish()` and pull the rest.
  - They moved from `src/stretch.cyr` to the end of `src/stretch_rt.cyr`.
  - `src/stretch.cyr` keeps what both paths share: the vocoder frame, phase locking and
    read-back kernel.
  - Their signatures, ranges and contract are unchanged.
- **Memory**, for 2 s of stereo at 44.1 kHz, window 2048, ×4:

  | call | 2.6.3 | 2.7.0 | of which output |
  |------|------:|------:|----------------:|
  | pitch shift ×4 | 12.85 MB | 2.02 MB | 1.41 MB |
  | time stretch ×4 | 11.44 MB | 6.26 MB | 5.64 MB |

  The scratch is about 0.6 MB at any length, where it was about 11.4 MB here and grew
  with the length.
- **Speed: 3–5% slower offline** (`BENCHMARKS.md`, 2.7.0). On 1 s of stereo the 1.25×
  stretch goes from 146 to 151 ms and +3 semitones from 181 to 187 ms. The real-time rows
  are unchanged.
  - About half is the engine reading each input sample through an accessor call.
    Hoisting that read is a 2.7.1 item, and a trial took the gap to 1.5–2%.
  - The rest is the engine's FIFO copies and accumulator slides.
- **Pitch exactly 1** (0 semitones, or factor 1.0) now returns the stretch's own
  samples.
  - The whole-buffer path ran the sinc read-back there. Its weights at whole crossings
    are sin(πk) / (πk), about 1e-17 rather than 0, so it moved the samples by up to
    1.1e-16.
  - The real-time stretcher already returned the samples themselves, so the two paths
    now agree there too.
- **Rates.** The offline calls still take any rate ≥ 1. They build the engine with
  `dh_str_build`, which is `dhvani_stretcher_new` without its 768 kHz cap on the rate. The
  engine stores the rate but never reads it.
- **Removed (internal):** `dh_pv_stretch`, `dh_pv_channel`, `dh_pv_read_at` and
  `dh_pv_apos`. `tests/stretch.tcyr` keeps the first three, with the frame position, as
  its `ref_*` reference.

### Tests

- **`tests/stretch.tcyr`, three new groups (+16):**
  - **`engine_equals_whole_buffer`:** the 2.6.3 whole-buffer loop, kept as a test-side
    reference (`ref_stretch`, `ref_pitch`), against the offline calls, bit for bit:
    - 135 calls: 1–3 channels, 1 / 255 / 256 / 257 / 2000 frames, factors 0.25–4,
      window 256;
    - 1 s of stereo at the default window, stretched 1.25× and shifted +3 semitones;
    - NaN, +Inf and 1e300 samples;
    - frames short of the storage;
    - rates 1 and 50 MHz.
  - **`pitch_one_reads_the_stretch`:** factor 1 and 0 semitones give the stretch's
    samples, within 1e-15 of the whole-buffer read-back.
  - **`scratch_is_window_sized`:** the bytes past the output are the same for 1 s and
    2 s, for a pitch shift and a stretch, and under 1 MB for stereo at window 2048.
- **`tests/stretch_rt.tcyr`:** its "same bits as offline" groups now show that any push
  and pull blocks give what window-sized blocks give. The header says so.
- **A one-off A/B against the 2.6.3 module,** compiled beside the new one under other
  names, compared 788 calls across the same ranges. They matched bit for bit, and within
  1.1e-16 at pitch exactly 1.
- **Mutation check:** 13 mutants of the offline driver and `dh_str_build`, all caught:
  - skipping `finish()`, or the pull after it;
  - the output length from the pitch instead of the stretch;
  - the stretch and pitch swapped in either entry point, or either left unset;
  - the output offset not advanced;
  - a fixed 256 window;
  - the rate cap dropped from `new()`, or added to `dh_str_build`;
  - a fixed output rate;
  - feeding one frame past the input.

  Not run, because they are equivalent:
  - the feed's block size, since the engine gives the same bits for any blocks;
  - the vec-cap and empty-buffer shortcuts, which return what the path without them
    returns;
  - the no-progress and length guards, which cannot fire.

## [2.6.3] — the 2.6.x close-out: three ADR 005 fixes and a P(-1) sweep

2.6.3 has two parts:
- **The three oracle divergences found while building 2.6.0 and 2.6.1.**
- **A P(-1) sweep of everything since the 2.3.3 sweep:** the 11 modules added in
  2.3.4 – 2.6.2 and the existing files those releases changed, 19 files and about 6.7k
  lines.

The method is the 2.3.3 one. Five parallel audits read the code by module group:
dynamics; time / pitch; SMF / SysEx; sync / MPE; formats / rates. Every claim was then
proven with a probe before it was fixed, and every fix has a regression test that fails
on the 2.6.2 sources. Oracle divergences are recorded in ADR 005, and the other
behaviour changes in their module's ADR (*Amended in 2.6.3*). No dependency or toolchain
change (cyrius 6.7.18).

**77 suites, 4,137 assertions, all green headless** (the CI shape; 2.6.2 had 77 / 4,005).
The 132 new assertions sit in `sweep_2_6_3` / `nan_to_pcm` / `adr005_2_6_3` groups across
15 suites.
- **Checked against 2.6.2:** run on the 2.6.2 sources, every new group fails in the
  way it should. `resample_hq` fails to compile (the stage's new argument), `mpe` and
  `oversample` stop on SIGSEGV, and `midi_sync` stops when the old tick loop runs out of
  memory.
- `cyrius audit`: fmt, lint, tests and benches pass. Its docs check still fails, now on 463 older undocumented fns (464 before: `dhvani_lim_set_sample_rate` gained its doc comment).

### Fixed — ADR 005 (oracle divergences)

- **`dhvani_simd_f32_to_u8` maps a NaN to 128, silence.** Rust's `NaN as u8` is 0,
  full-scale negative for unsigned 8-bit: a click. The `_scalar` oracle form changes with
  it. The signed converters already give 0 (`f64_to(NaN)` is 0 on this toolchain), and
  that is now pinned by a test.
- **`dhvani_resample_sinc` windows its kernel in the right units when downsampling.**
  The Blackman-Harris window was sized in source samples while the kernel argument is
  in output-rate units. At 768 → 44.1 kHz only its flat middle was used.

  | 768 → 44.1 kHz, GOOD | before | after |
  |---|---:|---:|
  | alias of a 30 kHz tone | −31.5 dB | −53.6 dB |
  | alias of a 100 kHz tone | −61 dB | −154 dB |
  | alias of a 26 kHz tone, just above Nyquist | −31.8 dB | −20.6 dB |
  | gain at 21 kHz | −1.2 dB | −3.9 dB |

  At BEST the 30 kHz alias goes from −63 to −140 dB.
  - With the taper working, the short kernel's transition band straddles Nyquist, as it
    always did when upsampling. Upsampling is unchanged bit for bit.
  - `dhvani_resample_multistage` (ADR 017) is the path with a stated spec.
- **Resampled lengths are exact.** `resample_sinc`, `_sinc_scalar` and `resample_linear`
  computed ceil(frames × ratio) in f64. One second of 44.1 → 48 kHz gave 48001 frames,
  and 147 frames gave 161. The length is now ceil(frames × target / source) in integers.
- **The compressor and limiter refuse parameters that latched them.**
  - **The cause:** dhvani's abaco `time_constant` is NaN for an Inf time or a rate below
    1. rust-old's `validate` took +Inf attack and release, and NaN threshold, makeup and
    mix. The NaN stayed in the envelope, so compression was off until `reset()`, and a
    NaN makeup or mix muted the output.
  - **`validate` now requires** attack, release and knee finite and ≥ 0, threshold and
    makeup finite, and mix not NaN.
  - **Rates:** the constructors and `set_sample_rate` refuse a rate outside
    1 .. 768 kHz.
  - **The envelope:** a non-finite one is reset at the end of its block.

### Fixed — P-1 (memory safety, process abort, wrong output on valid input)

- **`dhvani_resample_multistage` overflowed the heap near the vec cap.** The last
  doubling wrote 2n frames, then copied the nout it kept. For 58 s of 5.1 at 44.1 →
  768 kHz, 2n × 6 passed the cap, `dh_vec_zeros` gave an empty vec, and the stage wrote
  past it. The last stage now writes exactly nout frames, and every stage checks its
  allocation.
- **`DhOversampler`:**
  - **Allocation:** `new()` stored through a failed allocation when `max_block` was near
    2^26 (SIGSEGV). It now checks every allocation and returns 0.
  - **The top buffer:** a processor that swapped its vec made the next `up()` write past
    that vec's end. `up()` now re-attaches its own storage, channels and rate, and
    `down()` refuses a swapped buffer.
- **SMF:**
  - `from_clip` wrote a zero-length note's off before its on, so the note stuck to the
    next off on that key (a drum hit held for a second).
  - The writer emitted 5-byte VLQs for gaps of 2^28 ticks or more, a file its own reader
    refused.
  - `from_clip` dropped a note past `DH_SMF_MAX_TICK` without a word.
- **The real-time stretcher's `finish()` after a tempo change with buffered input.** It
  mis-mapped the end by (s_new − s_old) × the backlog:
  - stretch 1 → 2 after 8000 buffered frames ended in 7,680 frames of padding;
  - 2 → 1 cut the input's last 2,000 frames.

  It now maps through the frame where the new settings start (ADR 009).
- **The MIDI clock follower:**
  - **One clock ahead.** `apply()` placed a running slave at the next clock's position
    (1000 samples at 120 BPM / 48 kHz). It now uses the last clock's, and running starts
    at the first clock after start / continue (MIDI 1.0).
  - **Pauses in the tempo.** The interval across a stop / continue entered the tempo
    mean: a 10 s pause read 5.7 BPM and moved the slave 2 million samples. Transport
    messages now break the chain.
- **`dhvani_midisync_clock_ticks_into` never returned** for a clock rate below 1 or a
  sub-sample tick (it allocated until memory ran out). Both now give no ticks.

### Fixed — P-2 (hostile or edge input)

- **SMF CPU denial of service.** `to_clip` and `from_clip` were O(n²):

  | input | before | after |
  |---|---:|---:|
  | 20,000 note-ons never closed (a 60 KB file), `to_clip` | about 8 s | 5 ms |
  | 4,000 tempo changes under 4,000 notes, `to_clip` | 224 ms | 2.4 ms |
  | 10,000 notes, `from_clip` | 2.7 s | 11.5 ms |

  The fixes are per-key open-note lists, binary-searched tempo prefix sums (bit-identical
  to the walk), and one sort in `from_clip`.
- **Rate guards:** `smf_tick_to_frame` / `_frame_to_tick` took a sample rate of 0
  (`frame_to_tick` gave 2^63 − 1), and `to_clip` the same.
- **`dhvani_mtc_qf_into` hung** for a start past about 7.7e13 samples, where its
  arithmetic overflowed. MTC sample positions are now bounded at 2^45 (1.45 years at
  768 kHz), and `count_to_samples` refuses an overflowing count.
- **A NaN stayed in the oversampler's stage histories** for 9 later blocks at 2× and 10
  at 4×. It is now cleared at the block end (ADR 005's rule).
- **`dhvani_oversampler_new` with 2^62 channels** divided by zero (SIGFPE).
- **Samples near f64::MAX silenced the phase vocoder for good.** NaN phases spread
  through the phase locking to every later frame, offline and real time. Non-finite
  phases are now cleared.
- **One f64::MAX sample pulled the denoiser to its floor for about 3 s** (17–19.5 dB
  down). Overflowed frames now skip the noise tracker.
- **`dhvani_stft` built its window before checking for a frame.** That was 32 MB for a
  10-sample buffer at a 2^22 window; it now allocates 192 bytes.
- **`dhvani_mpe_rx_voice_frequency` (and `_semitones`, `_pitch`) crashed on a null
  voice,** which is what `voice_manager_voice` gives for `DH_MPE_RX_FULL`. They now
  return 0.
- **The clock follower ignored ticks at negative sample times.**

### Fixed — P-3 (contracts, docs)

- **SysEx:** `dhvani_ump_sysex_dropped` counted an overflowed message twice when a new
  start abandoned it. `sysex_rx_len`'s doc now covers an aborted fragment.
- **SMF:**
  - **Reader / builder agreement:** the reader now refuses meta types ≥ 0x80 (SMF 1.0),
    as the builder did.
  - **Caps:** the builder keeps an event slot per track for the end of track the writer
    adds, so a capped file re-reads; `add_track` stops at 65535.
  - **Duration:** `from_clip` writes the clip's duration as the end of track.
- **MTC:** `dhvani_mtc_from_samples` returns −1 on bad arguments (0 is the timecode
  00:00:00:00); `mtc_follow_position_samples` returns −1 for a rate below 1.
- **Multiband:**
  - **Frames:** a negative frames field returned a raw error code; it is now 0 frames.
  - **Docs:** ADR 007's "chunking never changes the output" now says it holds for
    finite, non-overflowing input.
- **The stretcher's `process()`** dropped input past `max_block`; it now chunks.
- **`dhvani_oversampler_down`** accepted a second call for one `up()`.
- **ADR 005's header** called its 2.3.4 section unreleased.

### Changed — refactor and optimization (bit-identical)

- **SMF:**
  - **Tempo lookups:** `tempo_at`, `tick_to_seconds` and `frame_to_tick` binary-search
    prefix sums. They are checked against a copy of the 2.6.2 walk on 40 random tempo
    maps × 200 lookups.
  - **`write()`** sizes each track once.
  - **The tempo map** is marked dirty only by a tempo meta, so `from_clip`'s lookups no
    longer rebuild it per event.
- **The compressor skips the `exp` below its knee.** The gain is exactly +0 dB there,
  and `db_to_amplitude(+0)` is exactly 1.0.
- **`dhvani_resample_multistage`** drops its final trim copy.
- **The MTC follower** loses its dead piece mask and unread arrival sample.

### Changed — behaviour callers can see

- `dhvani_simd_f32_to_u8(NaN)` is 128.
- The sinc resamplers' downsampling response and every resampler's output length (as
  above).
- `dhvani_comp_new` / `dhvani_lim_new` return 0 for a rate outside 1 .. 768 kHz. Their
  `set_sample_rate` returns `DHVANI_ERR_INVALID_SAMPLE_RATE` there, and `validate` refuses
  the values above.
- **SMF:**
  - `smf_tick_to_frame` / `_frame_to_tick` return `DH_SMF_ERR_ARG`, and `smf_to_clip`
    returns 0, for a rate below 1;
  - `smf_write` returns 0 for a 2^28-tick gap;
  - `smf_from_clip` returns 0 for an event that does not fit;
  - the reader refuses meta types ≥ 0x80;
  - `smf_add_track` refuses a 65536th track.
- **The clock follower:** `clockfollow_is_running` is 1 from the first clock after a
  start / continue, and `clockfollow_apply` places a running slave at the last clock.
- `dhvani_mtc_from_samples` returns −1 on bad arguments.
- `dhvani_stretcher_process` chunks past `max_block`.
- `dhvani_oversampler_down` is once per `up()`.

### Tests

- **Regression groups** (`sweep_2_6_3`, plus `nan_to_pcm` in simd and `adr005_2_6_3` in
  resample) in compressor, limiter, multiband, denoise, stretch, stretch_rt, stft, smf,
  sysex, midi_sync, mpe, resample, resample_hq, oversample and simd. Each one pins a
  finding above.
- **Two existing tests changed with the behaviour they pinned:**
  - compressor's NaN-envelope precondition now expects the block-end reset;
  - denoise's all-overflow stream now expects no noise estimate.
- **One test was corrected:** midi_sync's generator → follower position now expects the
  master's position at the last clock. It had encoded the one-clock offset.

### Verified

- **Bench A/B, 2.6.2 against 2.6.3:** four interleaved runs per side, two with each side first, in `BENCHMARKS.md`.
  - **Faster:**
    - `comp stereo 512` 1.65× (the skipped `exp`);
    - multiband 1.19–1.30×, since every band runs the compressor;
    - `smf write 10k events` 1.33×.
  - **Unchanged:** rows that 2.6.3 did not touch are within ±3%.
  - **Slower: the FFT-heavy rows**, by 2–8%:
    - denoise, onsets, tempo, stretch, and `fft spectrum 1024`.
    - That includes the FFT row, whose code is identical in both bundles. This is code
      layout in the larger bundle, not the changes. The denoiser is at the bottom of the
      band, and its own change is one branch a frame.
  - **Slower: `mtc qf 512`**, 2–6%: two new bound checks on a 150 ns call.
- `dist/dhvani.cyr` regenerated (19,616 lines).

### Not taken (candidates the audits listed)

- **Phase vocoder memory.** The offline vocoder's span-long accumulators could use the
  real-time path's window-sized ones. That is a large memory saving, about 1.8 GB for a
  10-minute ×4 pitch shift. It is left for a release of its own, with a bench.
- **Smaller wins, unmeasured or marginal:**
  - direct G.711 i16 loops;
  - a single NaN scrub in the multiband FIR split;
  - denoiser locals;
  - a single-pass MPE Reset All Controllers;
  - a running clock-follower sum;
  - the stretcher's per-sample accessor hoist.

## [2.6.2] — Oversampled DSP: streaming 2× / 4× oversampler, tanh saturator

Nonlinear stages can run at 2× or 4× the rate, so their harmonics are filtered out instead
of folding back as aliases (ADR 018). This completes the planned 2.6.x items. No
dependency or toolchain change (cyrius 6.7.18).

**77 suites, 4,005 assertions, all green headless** (the CI shape; 2.6.1 had 76 /
3,911). New: `tests/oversample.tcyr` (92) and +2 bundle.
- `cyrius audit`: fmt, lint, tests and benches pass. Its docs check still fails, on the 464
  older undocumented fns; 2.6.2 adds none.

### Added — `src/oversample.cyr` (ADR 018)

- **`DhOversampler`:** `dhvani_oversampler_new(factor, channels, max_block, quality)`,
  factor 2 or 4. It is a real-time processor: state carries across blocks and nothing is
  allocated after `new()`.
  - `up(buf)` gives the block at factor × the rate, in a buffer the oversampler owns.
  - `down(buf)` writes it back, filtered and decimated, and refuses a block or top buffer
    whose frame count no longer matches.
  - `process(buf, fp, state)` runs up, `fp(state, top)` and down, in chunks of
    max_block, so any length goes.
  - `fp` has the signature of `dhvani_lim_process`, so the limiter and the saturator plug
    in directly.
  - Also `latency_frames`, `factor`, `max_block` and `reset`.
- **The filters** are 2.6.1's Kaiser halfbands, to the same spec per quality: 60 / 100 /
  130 dB, flat to 0.80 / 0.90 / 0.95 of the base Nyquist.
  - **4×** cascades a short inner pair (8 non-zero taps a side at GOOD) inside the 2× pair
    (40).
  - **Latency** is a whole number of base frames: 79 at 2× GOOD, 87 at 4× (4× adds a
    2-sample top-rate delay to make it whole). With nothing in the middle, the chain is
    a pure delay of exactly that, within the spec.
- **`DhSaturator`:** `dhvani_saturator_new(drive)`, y = tanh(drive · x) with drive in
  (0, 100]. A non-finite sample comes out as 0. Also `_process`, `_drive` and
  `_set_drive`.
- **In the bundle:** `[lib].modules` lists 65 modules, with `src/oversample.cyr` after
  `src/resample_hq.cyr`. `tests/bundle.tcyr` runs a 4× oversampled saturator and checks
  its latency.

### Tests

- **`tests/oversample.tcyr`** (92 assertions, 7 groups):
  - **Aliasing,** measured on a full-scale 9 kHz tone at 44.1 kHz (GOOD):
    - clipped at 0.5, the 3rd harmonic's alias at 17.1 kHz goes from −17.2 dB (1×) to
      −155 dB (2×) and −192 dB (4×);
    - the 9th harmonic's at 7.2 kHz stays at −37.2 dB at 2×, because 81 kHz is past the
      2× Nyquist, and goes to −156 dB at 4×;
    - a tanh at drive 8 goes from −7.9 dB to −139 dB at 2×.
  - **The limiter at 4×** holds a full-scale tone to its −6 dB ceiling.
  - **Latency and identity:** an impulse peaks exactly `latency_frames()` later at each
    factor and quality. The identity chain is the input delayed by that, within the spec,
    up to the passband edge.
  - **Streaming:**
    - random block sizes, a block past max_block, and empty blocks between blocks all
      give the same bits as one block;
    - reset gives a new oversampler's state;
    - stereo is bit for bit each channel alone;
    - a frame count claiming more than the storage is walked only to the storage.
  - **up / down:**
    - 4× the frames and the rate, and a vec of exactly the block;
    - the refusals: wrong channels, past max_block, rate 0, frame-count mismatches;
    - up + down by hand equals process;
    - 2× up keeps every input sample on the even outputs.
  - **Saturator:** the drive range and NaN, `set_drive`, tanh values, non-finite to 0,
    and the bound.
  - **No allocation:** 0 bytes for 50 × (process + up / down) of 256 stereo frames at
    4×.
  - **Mutation check:** 32 mutants, all caught. 28 fail assertions. The other 4 crash the test
    process (segfault or divide-by-zero), because they remove the guards whose job is to
    prevent exactly that crash: the factor check, the channel check, the frames-to-storage
    hold, and the max_block check in `up`.
- **`tests/bench_dsp.bcyr`, three rows:** 
  - `sat 1x stereo 512`: 12.3–13.5 µs;
  - `sat 2x os stereo 512`: 397–421 µs, about 4% of a core at 48 kHz;
  - `sat 4x os stereo 512`: 617–653 µs.

  The halfband filters are the cost, about 80 multiply-adds a sample a channel at 2× GOOD.

## [2.6.1] — High sample rates: multi-stage resampling, 44.1 – 768 kHz checks

Resampling for large ratios, to a stated and tested spec (ADR 017), and checks that the
rate-dependent core holds at up to 768 kHz. No dependency or toolchain change (cyrius
6.7.18).

**76 suites, 3,911 assertions, all green headless** (the CI shape; 2.6.0 had 74 /
3,809). New: `tests/resample_hq.tcyr` (84), `tests/high_rate.tcyr` (17) and +1
bundle.
- `cyrius audit`: fmt, lint, tests and benches pass. Its docs check still fails, on the 464
  older undocumented fns; 2.6.1 adds none.

### Added — `src/resample_hq.cyr` (ADR 017)

- **`dhvani_resample_multistage(buf, target_rate, quality)`.** It has
  `dhvani_resample_sinc`'s contract: the same refusals, a clone at the same rate,
  silence for no frames, and output frame j at source time j / target.
  - **The plan:** halfband stages, each halving or doubling the rate, plus at most one
    fractional stage with its ratio in (1/2, 2).
    - Down: the halvings first, so the fractional stage runs at the lowest rates.
    - Up: the fractional stage first, then the doublings.
    - 768 → 44.1 kHz is four halvings to 48 kHz, then 48 → 44.1.
    - `dhvani_resample_hq_stages(src, target)` reports the halfband count.
  - **The spec per quality** (`dhvani_resample_hq_stopband_db` / `_passband`): aliases,
    images and passband error at least 60 / 100 / 130 dB down (DRAFT / GOOD / BEST),
    flat to 0.80 / 0.90 / 0.95 of the lower Nyquist.
  - **The filters:** every stage is a Kaiser-windowed linear-phase FIR designed 20 dB
    beyond the spec, since passband ripple adds across stages.
  - **The fractional stage:** a polyphase sinc with exact integer phase tracking. Its
    table holds every phase exactly when the reduced ratio has ≤ 2048 phases, which
    covers every pair of standard rates; otherwise it interpolates at 2048 points per
    sample.
  - **Linear and time-invariant:** the edges are zero-padded, with no per-frame
    normalization.
  - **Exact by construction:**
    - power-of-two doublings keep every source sample bit for bit;
    - the output length is ceil(frames · target / source) in integers: 48000 frames for
      one second of 44.1 → 48 kHz, where the oracle path's f64 length gives 48001.
- **In the bundle:** `[lib].modules` lists 64 modules, with `src/resample_hq.cyr` after
  `src/resample.cyr`. `tests/bundle.tcyr` resamples 768 → 44.1 kHz.

### Tests

- **`tests/resample_hq.tcyr`** (84 assertions, 6 groups). A passband tone must come
  out as the same tone at the new rate, so the rms of (output − ideal sine) is the whole
  error; a stopband tone must come out A dB down.
  - **Plan:** stage counts at the boundaries (exactly 2×, just under 2× and 1/2, 1 Hz →
    768 kHz), refusals, and the spec values.
  - **spec_down / spec_up:** 768 ↔ 44.1 kHz at all three qualities, with passband tones
    up to the band edge and stopband tones from just above Nyquist to 370 kHz.
  - **spec_other:**
    - 48 ↔ 44.1 kHz;
    - 44.1 → 44.101 kHz, the interpolated table, at GOOD and BEST;
    - 44.1 ↔ 8 kHz, with 11.025 kHz between stages;
    - exact ×8 and ÷8 at 96 ↔ 768 kHz;
    - 705.6 → 22.05 kHz, five halvings.
  - **Contract:** clone, silence, the refusals, integer output lengths, the last
    upsampled frames being computed rather than padding, and the vec length.
  - **Exact:**
    - doublings keep every source sample;
    - DC gain within 10⁻⁶;
    - stereo bit for bit as each channel alone;
    - linearity within 10⁻¹²;
    - time invariance: an impulse shifted one phase period gives the same output
      shifted, bit for bit;
    - the impulse peak at the right output frame.
  - **Mutation check:** 34 mutants: 33 are caught.
    - **Two needed new tests:**
      - a dropped outermost tap, caught by the impulse-symmetry check;
      - a removed Kaiser |x| > 1 guard, whose NaN table entries are read only near the
        start of a 44.1 → 44.101 kHz output, caught by the all-finite check.
    - **One is equivalent:** the halving stage's `lo >= 0` against `lo > 0`, where `lo` is
      always odd.
- **`tests/high_rate.tcyr`** (17):
  - EBU R128 loudness of a −20 dBFS 997 Hz sine within 0.01 LU across 44.1, 48, 96, 192,
    384, 705.6 and 768 kHz;
  - at 768 kHz, a 38 Hz Q 0.5 high-pass (−6.02 dB at the corner) and a 1 kHz low-pass
    (−3.01 dB at the corner, −40 dB a decade up), with the SVF agreeing with the biquad;
  - the 768 kHz buffer bound.
- **`tests/bench_dsp.bcyr`, four rows:** 
  - `rs hq 768k->44.1k 1s`: 1 s mono, multistage GOOD, 125–132 ms;
  - `rs sinc 768k->44.1k 1s`: the same through the single-stage sinc path, 2.49–2.94 s,
    about 20× slower;
  - `rs hq 1s st 48k`: 1 s stereo 44.1 → 48 kHz, multistage GOOD, 98–121 ms (the
    existing `resample 1s st 48k` sinc row: 162–267 ms);
  - `rs hq 44.1k->768k 1s`: 118–120 ms.

### Found in passing (not changed)

- **`dhvani_resample_sinc` (the oracle's resampler)** sizes its window in source samples
  while its kernel argument is in output-rate units when downsampling. At 768 → 44.1 kHz
  the window is nearly flat, giving about 31 dB of alias rejection at GOOD.
- **Its output length** is computed in f64 (48001 frames for one second of 44.1 →
  48 kHz).

Both are rust-old's behaviour, so changing either is an ADR 005 divergence, to be made as
its own change. `dhvani_resample_multistage` is the path for large ratios.

## [2.6.0] — G.711 A-law / µ-law and i8 conversions

The telephone codecs and signed 8-bit PCM (ADR 016), from ITU-T Recommendation G.711. This
is the first item of the 2.6.x formats line. No dependency or toolchain change (cyrius
6.7.18).

**74 suites, 3,809 assertions, all green headless** (the CI shape; 2.5.3 had 73 /
3,715). New: `tests/g711.tcyr` (93) and +1 bundle.
- `cyrius audit`: fmt, lint, tests and benches pass. Its docs check still fails, on the 464
  older undocumented fns; 2.6.0 adds none.

### Added — `src/g711.cyr`, i8 in `src/convert.cyr` (ADR 016)

- **G.711 codecs** on the 16-bit linear scale, as ITU-T G.191 uses (A-law table units × 8,
  µ-law × 4):
  - `dhvani_g711_alaw_encode(x)` / `_alaw_decode(code)`;
  - `dhvani_g711_ulaw_encode(x)` / `_ulaw_decode(code)`.

  Codes are the transmitted octets, with the even-bit (A-law) or all-bit (µ-law)
  inversion. Decoded values are the quantized values: A-law ±8 … ±32256, µ-law 0 …
  ±32124. Inputs saturate to the i16 range.
- **Inputs on a decision value** (G.711 leaves these to the equipment) are coded as in
  G.191: a negative x mirrors to −x − 1, and each interval holds its lower decision
  value. µ-law past 8159 units is overload.
- **Buffer forms** (vec in, vec out, min(len), nothing allocated):
  - `dhvani_convert_i16_to_alaw` / `_alaw_to_i16` / `_i16_to_ulaw` / `_ulaw_to_i16`;
  - `dhvani_convert_f32_to_alaw` / `_alaw_to_f32` / `_f32_to_ulaw` / `_ulaw_to_f32`.

  Float goes through the i16 rule (clamp, × 32767, truncate), so f32 → G.711 equals
  f32 → i16 → G.711. A NaN encodes as silence. Decoding is scaled by 1/32768.
- **i8:** `dhvani_convert_i8_to_f32` reads the low 8 bits as signed and divides by 128.
  `dhvani_convert_f32_to_i8` clamps, multiplies by 127 and truncates; a NaN gives 0.
  This is the i16 rule at 8 bits.
- **Format codes:** `DH_FMT_I8` (6), `DH_FMT_ALAW` (7) and `DH_FMT_ULAW` (8), each 1 byte,
  named `i8`, `alaw` and `ulaw`.
- **In the bundle:** `[lib].modules` lists 63 modules, with `src/g711.cyr` after
  `src/convert.cyr`. `tests/bundle.tcyr` round-trips a µ-law value.

### Tests

- **`tests/g711.tcyr`** (93 assertions, 7 groups):
  - **The oracle.** The tables come from a model written from G.711 Tables 1a and 2a,
    as lists of segments with their decision values, steps and quantized values, not
    from bit operations.
  - **Recommendation:**
    - §3.2: µ-law `0x02` decodes to −7519 units;
    - the Table 5 / 6 milliwatt sequences decode to 0 dBm0 within the 0.03 dB allowed,
      given the §5 load capacities, re-encode to themselves, and are antisymmetric;
    - the ends of both tables.
  - **Decode:** all 256 octets of each law against the table, and low-8-bit masking.
  - **Encode:** all 65,536 inputs of each law against the table; the decision-value
    edges on both signs; overload and saturation.
  - **Round trip:**
    - every octet re-encodes to itself (µ-law −0 to +0);
    - the largest error is 512, half the top step, for both laws inside the range, and
      644 at µ-law's −32768 overload;
    - decoded A-law is monotonic.
  - **Buffers:**
    - the i16 forms match the scalar codecs;
    - f32 → G.711 equals f32 → i16 → G.711 over −1.2..1.2;
    - NaN, ±inf and −0.0;
    - exact decode scaling;
    - min(len), with canary slots past a short destination for all 10 converters.
  - **i8:** signed and raw-byte input, the low 8 bits only, the clamp / truncate / NaN
    rules, and the format codes.
  - **No allocation:** every converter over 4096 samples allocates 0 bytes.
  - **Mutation check:** 41 mutants: 35 are caught. The 6 survivors are equivalent and are
    documented in ADR 016:
    - saturating to 32766, or clamping float −1 to −32768 (the same interval);
    - entering the A-law segment loop at 16 (same code);
    - the two NaN guards (this toolchain's `f64_to(NaN)` is already 0; the guards keep
      the contract explicit).

    A redundant µ-law `& 0xFF` that a seventh mutant exposed was removed.
- **`tests/bench_dsp.bcyr`, two rows:**
  - `g711 alaw rt 4096`: 131.6–133.8 µs minimum (about 32 ns a sample, encode plus decode);
  - `g711 ulaw rt 4096`: 135.5–136.2 µs minimum.

### Found in passing (not changed)

- **`dhvani_simd_f32_to_u8` maps a NaN to 0**, which for unsigned 8-bit is full-scale
  negative (silence is 128). rust-old does the same (`NaN as u8` is 0), so it is oracle
  parity. Changing it is an ADR 005 divergence, to be made as its own change.

## [2.5.3] — MPE: zones, per-note expression into voices, channel allocation

MIDI Polyphonic Expression (ADR 015), from the MPE specification (MMA RP-053):
- a receiver that configures zones from the MCM and feeds each note's pitch bend,
  pressure and timbre into the voice manager;
- a sender-side member-channel allocator with byte writers.

This completes the 2.5.x MIDI line. No dependency or toolchain change (cyrius 6.7.18).

**73 suites, 3,715 assertions, all green headless** (the CI shape; 2.5.2 had 72 /
3,365). New: `tests/mpe.tcyr` (349) and +1 bundle.
- `cyrius audit`: fmt, lint, tests and benches pass. Its docs check still fails, on the 464
  older undocumented fns; 2.5.3 adds none.

### Added — `src/mpe.cyr` (ADR 015)

- **The receiver:** `dhvani_mpe_rx_new(vm)` binds a `DhVoiceManager` (or 0, to track
  state only). Messages go in as `rx_short(status, d1, d2)`, or as a `DhMidiEvent` with
  `rx_event`.
  - **Zones:** the MCM (RPN 6 on channel 1 or 16) or `rx_set_zone`.
    - The newest zone takes the channels it overlaps, even if that turns the other zone
      off.
    - An MCM sets the manager's pitch-bend range to 2 semitones and the members' to 48.
    - A channel that changes zone or role has its notes released and its controls reset.
  - **Pitch-bend range (RPN 0):** semitones plus cents. On a member channel it applies to
    the whole zone.
  - **Per-channel state:** the last pitch bend, pressure, CC74 and range are kept for
    every channel, so a new note starts from its channel's values.
    - On a member channel, expression reaches the notes held there; a released note
      keeps its last values.
    - On a manager or conventional channel, expression reaches every sounding note there.
  - **Pitch:** `rx_voice_semitones` / `_pitch` / `_frequency` add the manager's bend to
    each member note's own bend.
  - **Results:** a note-on returns its voice slot. Otherwise the result is
    `DH_MPE_RX_DONE`, or `DH_MPE_RX_PASS` (the caller's to route), or `DH_MPE_RX_IGNORED`
    (the spec says to drop it on a member channel). Reset All Controllers is handled on
    manager and conventional channels.
  - **Readers:** `rx_zone_members`, `rx_zone_of`, `rx_is_manager`, `rx_is_member`,
    `rx_manager_of`, `rx_bend` / `_bend_raw`, `rx_bend_range`, `rx_pressure`,
    `rx_timbre`.
- **The sender:** `dhvani_mpe_tx_new(zone, members)`.
  - `tx_note_on(note)` returns a member channel by the spec's §3.2 rule: fewest notes,
    then the channel this note number last used, then the oldest note-off.
  - `tx_note_off(note)` returns the channel the note was on.
- **Writers** (raw bytes):
  - `dhvani_mpe_mcm_write`;
  - `dhvani_mpe_bend_range_write` (RPN 0, with its LSB);
  - `dhvani_mpe_bend_write`, `dhvani_mpe_pressure_write`, `dhvani_mpe_timbre_write`;
  - `dhvani_mpe_note_on_write` (bend, CC74, pressure, then the note, as §3.3.1 orders
    them);
  - `dhvani_mpe_note_off_write`.
- **Bend scaling:** `dhvani_mpe_bend_norm` maps 14-bit values to −1..+1, reaching both
  ends, and `dhvani_mpe_bend_from_semitones` is its exact inverse.
- **Allocation.** None after `new()`.
- **In the bundle:** `[lib].modules` lists 62 modules, with `src/mpe.cyr` after
  `src/voice.cyr`. `tests/bundle.tcyr` bends a member note into a voice.

### Tests

- **`tests/mpe.tcyr`** (349 assertions, 9 groups). Expectations are worked from the spec's rules:
  - **Bend scaling:** exact ends and steps, rounding, clamping, range 0 and NaN; all
    16,384 values round-trip at two ranges.
  - **Zones:** the spec's MCM examples; both zones; every overlap case (shrink, turn
    off, a manager taken); 0 members; MCMs on the wrong channel or with 16 members;
    NRPN and null-RPN deselection; repeated data entry; `rx_reset`.
  - **Bend range:** RPN 0 on a member reaching the whole zone and only that zone; cents;
    a new MSB clearing the cents; the manager and conventional channels; an MCM
    restoring 2 / 48; other RPNs ignored or passed.
  - **Expression:** the §3.3.1 note setup; per-note independence; manager bend added per
    note (46 semitones → A#7); released notes frozen on members but following the
    manager; a new note starting from the channel's latest values; velocity-0 note-off;
    manager-channel notes; ignored and passed messages; Reset All Controllers; zone
    changes releasing and resetting exactly the channels that move; conventional
    channels; a full pool; no voice manager; the upper zone; malformed messages.
  - **Events:** every `DhMidiEvent` kind, and out-of-range fields.
  - **Readers:** out-of-range channels.
  - **Allocator:** zone order, sharing, oldest note-off, note-number reuse (and its
    limit), duplicate notes, the upper zone; 4,000 random note-ons and note-offs
    against an independent model of the §3.2 rules.
  - **Writers:** exact bytes, including the spec's `E2 2B 41` … `92 3C 38` sequence;
    refusals that write nothing; a sender → receiver loop recovering each note's
    channel, bend and pressure.
  - **No allocation:** 0 bytes for 5,000 notes through the allocator, writers and
    receiver.
  - **Mutation check:** Sixty-one mutants are each caught. Two survived the first pass and
    are caught by assertions added for them: a member-channel CC74 reaching released notes,
    and the bend LSB / MSB swapped in `rx_event`. The 61 cover:
    - the bend scale and its rounding, clamping and range-0 guard;
    - zone membership bounds, both shrink rules, release and reset on a move (by role
      or zone), the 2 / 48 ranges, and a channel leaving MPE;
    - RPN 0 reaching the zone (and only its members), and an MSB clearing the cents;
    - which voices hear a member, manager or conventional message;
    - a note's initial bend, pressure and timbre, and the velocity-0 note-off;
    - the bend byte order, and the manager bend;
    - the MCM channel and count checks, NRPN deselection, and CC38 on another RPN;
    - Reset All Controllers' scope, and CC74 surviving it;
    - ignore-versus-pass on members, data-byte and status checks;
    - the pressure scale and the timbre default;
    - every allocator rule and the note-off choice;
    - writer bytes and order, data-byte bounds, and the RPN 0 LSB controller.
- **`tests/bench_dsp.bcyr`, two rows:**
  - `mpe rx 64 expr msgs`: 8.30–8.42 µs minimum, about 130 ns a message;
  - `mpe 15-note chord rt`: 13.10–13.26 µs minimum.

## [2.5.2] — SysEx framing: MIDI 1.0 and UMP SysEx7 / SysEx8

System Exclusive on both transports (ADR 014): a bounded MIDI 1.0 receiver and writer,
plus UMP SysEx7 / SysEx8 encoders with one fixed-slot assembler for both. No dependency or
toolchain change (cyrius 6.7.18).

**72 suites, 3,365 assertions, all green headless** (the CI shape; 2.5.1 had 71 /
3,268). New: `tests/sysex.tcyr` (96) and +1 bundle.
- `cyrius audit`: fmt, lint, tests and benches pass. Its docs check still fails, on the 464
  older undocumented fns; 2.5.2 adds none.

### Added — `src/sysex.cyr` (ADR 014)

- **MIDI 1.0:** `dhvani_sysex_rx_new(max_len)` / `rx_byte(b)`.
  - A message runs from F0 to F7. Realtime bytes pass through without joining it or
    ending it.
  - Another status ends it early (`DH_SYSEX_ERR_ABORTED`), as does an F0 inside one.
  - Past the limit it is `DH_SYSEX_ERR_OVERFLOW`, reported once, with the rest swallowed.
  - The payload is read with `rx_len` / `rx_at` / `rx_data`.
  - `dhvani_sysex_write` frames a 7-bit payload. `sysex_id` / `_id_len` read the
    manufacturer ID (1 byte, or the extended 00 xx yy).
- **UMP encoders:**
  - `dhvani_ump_sysex7_encode_into(group, data, n, out)`: 6 bytes a packet, 7-bit, 2 words
    a packet;
  - `dhvani_ump_sysex8_encode_into(group, stream, data, n, out)`: 13 bytes a packet, 8-bit,
    the byte count including the stream ID, 4 words a packet;
  - `ump_sysex7_packets` / `ump_sysex8_packets`.
- **A UMP assembler:** `dhvani_ump_sysex_rx_new(max_len, slots)`, fed with
  `rx_packet(w0, w1, w2, w3)` or `rx_words(words, i)`.
  - It keeps one message in progress per (kind, group, stream), so groups, streams and
    kinds may interleave.
  - A completed message is read with `msg_len` / `msg_at` / `msg_data` / `msg_kind` /
    `msg_group` / `msg_stream`.
  - Errors: `DH_SYSEX_ERR_SEQUENCE` (continue / end with nothing started),
    `DH_SYSEX_ERR_NO_SLOT`, `DH_SYSEX_ERR_OVERFLOW` and `DH_SYSEX_ERR_PACKET` (bad type,
    status, byte count, or 7-bit data). `dropped()` counts abandoned and overflowed
    messages.
- **Allocation.** None per byte or packet: every buffer is sized at `new()`.
- **In the bundle:** `[lib].modules` lists 61 modules, `src/sysex.cyr` after
  `src/midi_v2.cyr` (it reuses the `DH_UMP_DATA64` / `DH_UMP_DATA128` type codes).
  `tests/bundle.tcyr` encodes and reassembles a message.

### Tests

- **`tests/sysex.tcyr`** (96 assertions, 7 groups). The packet words are worked out by
  hand from the UMP layouts:
  - **The 1.0 receiver:**
    - a plain message;
    - realtime bytes inside;
    - an abort by a channel status;
    - an F0 inside a message;
    - an empty message;
    - stray bytes;
    - overflow, reported once, and an exact fit;
    - 0 bytes for a 1000-byte message.
  - **Write and IDs:** framing, refusal, the writer feeding the receiver, and 1- and
    3-byte manufacturer IDs.
  - **SysEx7 and SysEx8 packets:** exact words for multi-packet and empty payloads, 8-bit
    SysEx8 data, the packet counts and argument checks.
  - **Round trips:** 400 random messages (0–60 bytes, both kinds, random groups and
    streams), each recovered whole, once, at its last packet.
  - **Interleaving:** two SysEx7 groups, two SysEx8 streams, and SysEx7 against SysEx8 on
    one group.
  - **Errors:**
    - sequence, packet (byte counts, 7-bit data, status, message type, mixed data set);
    - abandon-on-restart;
    - no slot, reset, overflow (multi-packet and complete);
    - truncated words;
    - 0 bytes for a 4000-byte SysEx8 message.
  - **Mutation check.** Fourteen mutants are each caught:
    - realtime bytes put in the payload;
    - no abort on a status, or a silent abort on F0;
    - an off-by-one overflow;
    - a single packet marked start;
    - a fixed SysEx7 byte count;
    - a SysEx8 count without the stream ID;
    - a key ignoring the kind, or the stream;
    - no overflow check;
    - a continue that starts a message;
    - no 7-bit check;
    - an unchecked writer;
    - a finished slot never freed.
- **`tests/bench_dsp.bcyr`, two rows:**
  - `sysex 1.0 rx 1 KB`: 9.4–9.6 µs;
  - `ump sysex8 1 KB rt` (encode + reassemble): 22.0–22.6 µs.

## [2.5.1] — MIDI clock, Song Position Pointer and MIDI Time Code

MIDI sync on the AudioClock's timeline (ADR 013): generating clock, SPP and MTC to match
it, and following them back into it. No dependency or toolchain change (cyrius 6.7.18).

**71 suites, 3,268 assertions, all green headless** (the CI shape; 2.5.0 had 70 /
3,172). New: `tests/midi_sync.tcyr` (94) and +2 bundle.
- `cyrius audit`: fmt, lint, tests and benches pass. Its docs check still fails, on the 464
  older undocumented fns; 2.5.1 adds none.

### Added — `src/midi_sync.cyr` (ADR 013)

- **MIDI clock.** `dhvani_midisync_clock_ticks_into(clock, frames, out)` lists the F8 ticks
  inside the clock's next `frames` samples as offsets.
  - Tick k is on the first sample whose beat position, by the clock's own formula,
    reaches k / 24.
  - It is stateless, so any block split gives the same ticks.
  - It reads the clock and does not move it.
- **Song Position Pointer:** `spp_from_clock` (sixteenths, floored, held to 0 – 16383),
  `spp_write` (F2 lsb msb), `spp_decode`, `spp_to_samples`.
- **A clock follower** (`dhvani_clockfollow_*`) takes each received byte with its arrival
  sample.
  - F8 / FA / FB / FC, and F2 with a realtime byte allowed between its data bytes.
  - It reports the tempo (the mean of the last 24 tick intervals), the song position and
    the running state.
  - `apply` moves an AudioClock to them.
- **MTC timecodes** (`dhvani_mtc_*`): packed h:m:s:f at 24, 25, 29.97 drop-frame and 30
  fps.
  - Frame counts convert to labels and back, with the drop-frame rule.
  - `mtc_valid` refuses dropped labels and out-of-range fields.
  - Frames convert to samples in exact integer arithmetic (29.97 = 30000/1001).
- **Quarter frames:** `mtc_qf_byte`, and `mtc_qf_into(start, frames, rate, sr, offsets,
  bytes)`, where QF q is on the first sample at or after q quarter frames. A follower
  (`mtc_follow_qf`) assembles in-order cycles and reports the timecode and the sender's
  position.
- **Full frame:** `mtc_full_frame_write` / `_read` (F0 7F dev 01 01 hr mn sc fr F7).
- **Allocation.** None per call: the `*_into` forms refill the caller's vecs, and the
  followers keep fixed state.
- **In the bundle:** `[lib].modules` lists 60 modules, `src/midi_sync.cyr` after
  `src/smf.cyr`. `tests/bundle.tcyr` generates ticks and a drop-frame timecode.

### Tests

- **`tests/midi_sync.tcyr`** (94 assertions, 6 groups):
  - **Clock ticks:**
    - 120 BPM at 48 kHz gives tick k at 1000 k;
    - at 133 BPM and 44.1 kHz, every tick is the first sample whose AudioClock beat
      position reaches k / 24;
    - blocks of 1 and 4096 give the same ticks;
    - 0 bytes per call.
  - **SPP:** values, bytes (1000 = F2 68 07) and samples.
  - **The follower:**
    - exact 120 → 150 BPM;
    - stop and continue;
    - a song position with an F8 inside it, and one cancelled by another status;
    - jitter within 0.5%;
    - generator → follower → a second clock.
  - **Timecodes:**
    - hand-checked drop-frame anchors;
    - 20 minutes of drop-frame frames that count back exactly;
    - the validity rules;
    - at every rate, a frame's first sample in the frame and the sample before it not.
  - **Quarter frames:**
    - the spec's nibbles for 01:37:52:29;
    - generator → follower recovering every cycle sample for sample at all four rates
      (a drop-frame minute boundary included);
    - any block split giving the same stream;
    - out-of-order and lost pieces giving no timecode.
  - **Full frame:** a round trip at every rate, and the refusals.
  - **Mutation check.** Eleven of twelve mutants are each caught:
    - ticks floored;
    - SPP bytes swapped;
    - the follower's window not wrapping;
    - counting while stopped;
    - a realtime byte cancelling an SPP;
    - the drop-frame 18 off;
    - no dropped-label check;
    - no rate bits in piece 7;
    - no piece-order check (caught by a lost-pieces test added for it);
    - no rate in the full frame;
    - samples floored.

    The twelfth, which takes pieces 4–7 from their own frame, is equivalent: a cycle's two
    frames share minutes and hours at every rate, so no input separates it (ADR 013).
- **`tests/bench_dsp.bcyr`, two rows:** `midi clock ticks 512` (71 ns) and `mtc qf 512
  (29.97df)` (155 ns).

## [2.5.0] — Standard MIDI Files

A Standard MIDI File reader and writer, a tempo map and clip conversion (ADR 012). This
opens the 2.5.x "MIDI advanced" line. No dependency or toolchain change (cyrius 6.7.18).

**70 suites, 3,172 assertions, all green headless** (the CI shape; 2.4.3 had 69 /
3,034). New: `tests/smf.tcyr` (137) and +1 bundle.
- `cyrius audit`: fmt, lint, tests and benches pass. Its docs check still fails, on the 464
  older undocumented fns; 2.5.0 adds none.

### Added — `src/smf.cyr` (ADR 012)

- **The reader:** `dhvani_smf_parse(str)` / `dhvani_smf_parse_bytes(p, n)` return a parsed
  file or 0, and `dhvani_smf_check` / `_check_bytes` give the reason as a `DH_SMF_ERR_*`
  code (`dhvani_smf_error_name`).
  - **Bounds.** Every byte, VLQ and chunk length is checked before it is read, and a track
    is read only inside its chunk.
  - **Strict** about the header and division, running status (cancelled by meta and
    sysex), forbidden status bytes, data bytes ≥ 0x80, and the known metas' spec lengths.
    A tempo of 0 is refused.
  - **Tolerant** of long headers, unknown chunks, trailing bytes and a missing end of
    track.
  - **Caps:** 2^22 events and 2^40 ticks.
  - **Copies:** the parsed file owns copies of its payloads.
- **Reading the result:**
  - the file: format, division, ppq, SMPTE fps and ticks per frame, track count;
  - each event: tick, kind (`DH_SMF_EV_CHANNEL` / `_META` / `_SYSEX` / `_ESCAPE`), status,
    channel, data bytes, meta type, payload.
- **The builder and the writer:** `dhvani_smf_new(format, ppq)`, `_new_smpte`,
  `add_track`, `add_channel`, `add_meta`, `add_tempo`, `add_sysex` (each validated as the
  reader validates), and `dhvani_smf_write(smf)` returning a `Str`.
  - The writer uses running status, repeating the status after a meta or sysex.
  - It ends each track with one end of track.
  - It sizes the output exactly and allocates it once.
- **The tempo map:** every tempo meta of every track, from 120 BPM.
  - `tempo_at`, `tick_to_seconds`, `tick_to_frame(tick, rate)` and its inverse
    `frame_to_tick`.
  - SMPTE divisions count fps × ticks-per-frame ticks per second (29 = 30000/1001).
- **Clips:**
  - `dhvani_smf_to_clip(smf, rate, name)` gives the notes (overlaps paired first in, first
    out; open notes end with their track) and control changes of every track as a
    `DhMidiClip`.
  - `dhvani_smf_from_clip(clip, rate, ppq, us_per_quarter)` writes a clip as a format-0
    file, with note-offs before note-ons at a shared tick.
- **In the bundle:** `[lib].modules` lists 59 modules, `src/smf.cyr` after `src/midi.cyr`.
  `tests/bundle.tcyr` writes a clip and reads it back.

### Tests

- **`tests/smf.tcyr`** (137 assertions, 7 groups). The references are the specification
  and hand-assembled byte vectors:
  - **Known files read field by field:** running status, a note-on at velocity 0, a
    header with extra bytes, an unknown chunk, sysex, text, program change, pitch bend,
    SMPTE.
  - **Every strict prefix** of two valid files is refused as truncated.
  - **Every error code has a case.** A message, meta or sysex cut by its own chunk end is
    refused even with valid bytes after the chunk.
  - **The writer:**
    - a file built through the builder writes the expected bytes, and `write(parse(x))
      == x`;
    - a parsed file's re-write is a fixed point;
    - the status byte is repeated after a meta and after a sysex;
    - a caller's later end of track is kept.
  - **Random mutants:** 3,000 of them never crash; check and parse agree on each, and each
    one that parses re-writes to a fixed point.
  - **The tempo map:**
    - frames across a 120 → 240 BPM change;
    - frame → tick inverting tick → frame;
    - an SMPTE division;
    - a tempo added later is picked up.
  - **Clips:**
    - known files to clips;
    - first-in-first-out pairing of overlapping notes;
    - open notes ending with their track;
    - a clip → SMF → bytes → SMF → clip round trip, back-to-back notes on one key
      included.
  - **Mutation check.** Fourteen mutants are each caught:
    - a 5-byte VLQ;
    - no meta bound, no chunk bound, no data-byte bound;
    - running status kept after a meta;
    - no data-byte check;
    - a 2-byte program change;
    - no stop at end of track;
    - a writer without running status;
    - a writer keeping it after a meta;
    - tempo metas ignored;
    - last-in-first-out note pairing;
    - note-offs after the note-ons;
    - unsorted insertion.
- **`tests/bench_dsp.bcyr`, two rows:** `smf parse 10k events` and `smf write 10k events`
  (about 0.8 ms each).

## [2.4.3] — multiband extras: linear-phase crossover, sidechain, solo / mute, graph node

The multiband compressor gets the four extras ADR 007 left open (ADR 011), which closes
the 2.4.x "Advanced DSP" line. The 2.3.4 IIR path does not move a bit. No dependency or
toolchain change (cyrius 6.7.18).

**69 suites, 3,034 assertions, all green headless** (the CI shape; 2.4.2 had 69 /
2,979). The new ones are the 55 in `tests/multiband.tcyr`.
- `cyrius audit`: fmt, lint, tests and benches pass. Its docs check still fails, on 464
  older undocumented fns, down from 471.

### Added — the multiband extras (`src/multiband.cyr`, ADR 011)

- **`dhvani_mbcomp_new_linear_phase(crossovers, sample_rate, channels, taps)`**: a
  linear-phase crossover.
  - **Design.** One windowed-sinc lowpass per crossover (`taps` odd, 63–65535, DC gain 1)
    on the partitioned convolver. The bands are the differences of the lowpasses (the top
    band is the delayed input minus the last), so they telescope.
  - **Uncompressed it is a pure delay.** `dhvani_mbcomp_latency_frames()` = 256 +
    (taps − 1) / 2, which is 2,303 frames (48 ms at 48 kHz) for 4095 taps. The IIR
    crossover reports 0.
  - `dhvani_mbcomp_is_linear_phase()`.
- **A sidechain.**
  - `dhvani_mbcomp_enable_sidechain()` is a setup call that builds a twin splitter.
  - `dhvani_mbcomp_process_sidechain(buf, key)` gives each band's detector the key's same
    band. Keyed by itself, it equals `process()` bit for bit.
  - The key needs the instance's channel count and at least the buffer's frames, or it is
    refused with the buffer untouched.
  - In `src/compressor.cyr`, **`dhvani_comp_process_keyed(buf, key)`** is the compressor
    with its detector on another buffer. `dhvani_comp_process` is now that loop keyed by
    its own buffer, and its guard test (bit-identical to the 2.3.2 loop) passes.
- **Band solo and mute:** `set_band_solo`, `set_band_mute`, `band_is_solo`,
  `band_is_muted`.
  - Mute wins over solo, and no audible band is silence.
  - A muted band's compressor keeps running.
  - The setters allocate nothing.
- **A graph node: `dhvani_mbcomp_graph_node()`.**
  - Input 0 is the signal, and input 1 is the key once the sidechain is enabled (connect
    the signal first).
  - The node supports bypass, and its latency is the compressor's.
- **The module is now built on a splitter object** (IIR or FIR), shared by the main path
  and the key path.
  - The IIR path is bit-identical to 2.4.2. It was checked against the 2.4.2 module side
    by side over 1–7 crossovers, mono and stereo, blocks of 1–777 frames,
    `set_crossovers`, `set_sample_rate` and `reset`.
  - The module now draws on resample, convolution and graph.
- **Documentation.** The seven undocumented compressor accessors now have doc comments.

### Tests

- **`tests/multiband.tcyr`** (154 assertions, was 99; four new groups):
  - **`solo_and_mute`:**
    - the three single-band solos sum to the full output (≤ 1e-12);
    - solo + mute on one band, or every band muted, is silence;
    - a 60 Hz tone soloed in band 0 holds its level, and soloed in band 2 it is under
      −40 dB;
    - a muted band still compresses; the setters allocate 0 bytes.
  - **`sidechain`:**
    - refused before `enable_sidechain`;
    - keyed by itself it equals `process` bit for bit, IIR and FIR;
    - a loud 6 kHz key ducks a quiet 6 kHz tone past 10 dB, while a silent key or a loud
      60 Hz key leaves it within 0.2%;
    - shape errors are refused untouched; 0 bytes per call.
  - **`linear_phase`:**
    - argument rules and the latency formula;
    - a pure delay uncompressed (≤ 1e-9, 2–8 bands, 511–4095 taps);
    - a soloed band's impulse response symmetric about the latency (≤ 1e-12);
    - band 0 passing DC at gain 1;
    - band-local compression;
    - host blocks of 1–1000 frames giving the same bits;
    - 0 bytes on the first `process` and on `process` / `set_crossovers` / `reset`;
    - reset equal to a fresh instance.
  - **`graph_node`:**
    - three graph cycles match direct processing bit for bit;
    - plan bypass copies the input;
    - a keyed node with a linear-phase compressor matches `process_sidechain` bit for bit;
    - the node's port count and latency.
  - **Mutation check.** Twelve mutants are each caught:
    - mute ignored, solo ignored, no silence when nothing is audible;
    - the self-keyed compressor used even when a key is given;
    - the key bands shifted;
    - the FIR delay one sample off;
    - the top band not subtracted;
    - no DC normalization of the lowpasses;
    - no convolver pre-allocation;
    - the node ignoring its key;
    - the node not copying its input;
    - a wrong band difference.
- **`tests/bench_dsp.bcyr`, two rows:** `mbcomp lp4095 st 512` and `mbcomp keyed st 512`
  (`BENCHMARKS.md`).

## [2.4.2] — streaming noise suppression

A live noise suppressor (ADR 010). It tracks the noise floor per bin with minimum
statistics and applies a decision-directed Wiener gain, in place, at a fixed N − 1 latency,
allocating nothing per block. No dependency or toolchain change (cyrius 6.7.18).

**69 suites, 2,979 assertions, all green headless** (the CI shape; 2.4.1 had 68 /
2,922). New: `tests/denoise.tcyr` (56) and +1 bundle.
- `cyrius audit`: fmt, lint, tests and benches pass. Its docs check still fails, on the 471
  older undocumented fns; 2.4.2 adds none.

### Added — the noise suppressor (`src/denoise.cyr`, ADR 010)

- **`dhvani_denoiser_new(channels, sample_rate, window_size)`** takes a power-of-two window
  of 128–16384 (default 1024, 21 ms at 48 kHz). The reduction starts at 20 dB.
- **`process(buf)`**:
  - works in place on blocks of any size; output sample j is input sample
    j − (`latency_frames()` = N − 1), cleaned;
  - gives the same bits for any block split;
  - refuses a wrong channel count untouched; bypassed, it leaves the buffer and its state
    alone.
- **Settings and readouts:**
  - `set_reduction_db(0..80)`; 0 dB is an exact delay;
  - `noise_db(bin)` and `gain_db(bin)`, NaN out of range;
  - `num_bins`, `reset`, `set_bypass` / `is_bypassed`, `channels`, `window_size`.
- **How it works:**
  - **STFT:** a sine window for analysis and synthesis, hop N/2. Their product is Hann,
    which sums to 1, so the reconstruction is exact.
  - **Noise floor:** per bin, the channel-mean power, smoothed (α 0.85). Its minimum over
    the last 96 frames (8 × 12 sub-windows), × 2.0, is the estimate.
  - **Gain:** Wiener on the decision-directed a priori SNR (α 0.98, floor −30 dB),
    clamped to [−reduction, 0 dB], shared by all channels.
- **The bias factor 2.0 (+3.01 dB) is calibrated.**
  - Over 20 s of white noise at levels 1 to 0.001 and windows 512–2048, the raw minimum
    sat 2.99–3.06 dB under the true power.
  - With the factor, the estimate is within −0.05 to +0.02 dB.
- **Limits** (ADR 010):
  - a tone held longer than the ~1 s search window counts as noise;
  - past about 30 dB the setting stops biting on stationary noise (40 dB set gives
    29.6 dB), the decision-directed residual.
- **Bad input:**
  - a NaN or ±Inf sample is taken as 0;
  - a frame power over 1e30 is held there, so the floor cannot reach Inf;
  - a non-finite accumulator or output sample becomes 0.
- **In the bundle:** `[lib].modules` lists 58 modules, `src/denoise.cyr` after
  `src/stretch_rt.cyr`. `tests/bundle.tcyr` runs one.

### Tests

- **`tests/denoise.tcyr`** (56 assertions, 12 groups). There is no oracle; the references
  are analytic or statistical:
  - **Identity:** 0 dB reduction is an exact delay (≤ 1e-12, windows 256–4096, mono and
    stereo), and an impulse lands exactly N − 1 later.
  - **Unbiased floor:** the noise estimate sits within 0.5 dB of the true white-noise power
    at levels 1 and 0.001 and windows 512–2048.
  - **The reduction:** noise alone comes out at the setting (10 and 20 dB, ±1.5 dB) and
    past 28 dB at 40.
  - **Tone bursts** keep their level within 1 dB, and the gaps come down 20 dB.
  - **Level steps:** after a +12 dB step the estimate still shows the old floor at 0.5 s and
    is on the new one at 1.5 s. After −12 dB it is within 4 dB at 0.3 s.
  - **Real time:** any block split gives the same bits, and 0 bytes per call.
  - **Stereo:** equal channels each come out as the mono output, and a silent channel
    stays 0.
  - **The rest:** NaN, Inf and max-magnitude input; settings validation and bypass; reset
    bit for bit against a fresh suppressor.
  - **Mutation check.** Eleven mutants are each caught:
    - no bias factor;
    - a Hann window in place of the sine window;
    - a queue one sample short;
    - no sub-window ring;
    - power from channel 0 only;
    - no decision-directed term;
    - no gain floor;
    - no input sanitize;
    - no accumulator sanitize;
    - an allocation per frame;
    - sub-windows that never close.
- **`tests/bench_dsp.bcyr`, two rows:**
  - `denoise stereo 512`: 0.48 ms per block;
  - `denoise 1s stereo`: 41.0 ms per second of audio, about 4% of one core.

## [2.4.1] — real-time time stretch and pitch shift

The 2.4.0 phase vocoder, streamed (ADR 009). A push / pull processor allocates nothing
after `new()`, takes tempo and pitch changes between calls, and with fixed settings
reproduces the offline output bit for bit. The pitch read-back is now table-driven, which
makes the offline pitch shift about 3× faster. No dependency or toolchain change (cyrius
6.7.18).

**68 suites, 2,922 assertions, all green headless** (the CI shape; 2.4.0 had 67 /
2,845). New: `tests/stretch_rt.tcyr` (76) and +1 bundle.
- `cyrius audit`: fmt, lint, tests and benches pass. Its docs check still fails, on 471
  undocumented fns, down from 491. The 2.4.1 code documents every fn it adds.

### Added — the real-time stretcher (`src/stretch_rt.cyr`, ADR 009)

- **`dhvani_stretcher_new(channels, sample_rate, window_size, max_block)`** allocates
  everything up front:
  - the input FIFO, the stretched-sample FIFO and the overlap-add accumulator;
  - per-channel phase rows;
  - the vocoder scratch, warmed by one FFT so the twiddle table exists before the first
    real call;
  - the read-back kernel table.
- **Streaming:**
  - `push(buf)` and `pull(buf)` take and give blocks of any size and return frame counts.
    A full FIFO takes part of a push; pull, then push the rest.
  - `process(buf)` is push and pull in place, the effect form, for stretch 1.
  - `prime()` pushes `latency_frames()` of silence, after which `process()` always returns
    full blocks.
  - `finish()` ends the input. Pull then drains to round(input × stretch) frames, then
    returns 0. `reset()` returns to the stream start.
- **Settings:**
  - `set_stretch(ratio)`, `set_pitch(factor)` and `set_pitch_semitones(st)` each take
    0.25–4 (±24 semitones), and their product must also stay in 0.25–4.
  - A change takes effect from the next vocoder frame and output frame. The positions
    carry on, so there is no jump.
- **`latency_frames()`** is the input lookahead: ceil((reach + N/2) / (stretch × pitch) +
  0.5) + N/2.
  - 2,049 frames at pitch 1 with the default 2048 window, which is 46 ms at 44.1 kHz.
  - Output frame 0 lines up with input frame 0, so there is no start delay to discard.
- **Accessors:** `stretch`, `pitch`, `channels`, `window_size`, `frames_in`, `frames_out`,
  `is_finished`.
- **Bad input**, as offline:
  - a non-finite pushed sample is taken as 0;
  - a wrong channel count is refused untouched;
  - a push, or a settings change, after `finish()` is refused.
- **In the bundle:** `[lib].modules` lists 57 modules, `src/stretch_rt.cyr` after
  `src/stretch.cyr`. `tests/bundle.tcyr` primes one and processes a block.

### Changed — the offline vocoder shares its frame code and reads back from a table

- **Shared frame code.** `src/stretch.cyr` factors out:
  - `dh_pv_synth`: one frame on one channel's phase rows (FFT, identity phase locking,
    inverse FFT, synthesis window);
  - `dh_pv_read_one`: one read-back frame between absolute tap bounds.

  The offline and streaming paths call the same code.
- **Offline time stretch is bit-identical to 2.4.0**, for 6 ratios × 2 buffer shapes,
  checked against the 2.4.0 sources side by side.
- **The read-back kernel is a table:** the same Blackman-Harris windowed sinc, 1,024
  entries per zero crossing, 128 KB, built once per process. A weight is a linear
  interpolation, two loads instead of four trig calls.
  - It is under 4e-7 of the peak weight from the direct value, and exact at whole
    crossings, so pitch shift by 0 semitones still rebuilds the input.
  - Offline pitch-shift output moves by at most 4.9e-7 on ±0.5 noise against 2.4.0.
  - `pitch 1s st +3 st` drops from 483–596 ms to 182 ms.

### Tests

- **`tests/stretch_rt.tcyr`** (76 assertions, 13 groups). The reference is the offline
  vocoder:
  - **Bit for bit against offline.** The stream equals `dhvani_time_stretch_win` at
    ratios 0.25–4 and `dhvani_pitch_shift_ratio_win` at factors 0.25–4.
    - Pushes are 1–20000 frames and pulls 1–4096.
    - Windows are 256, 512, 1024 and 2048, mono and stereo.
  - **The real-time contract.**
    - After `prime()`, every `process()` of 64–1000 frames returns full blocks at pitches
      0.25–4.
    - At pitch 1 the output is the input delayed by `latency_frames()` (≤ 1e-9).
  - **The latency bound.** The lookahead actually seen never exceeds the report, and the
    report is within one analysis hop of it (pitch 0.25, 0.5, 1, 2).
  - **Settings changed mid-stream.** A 440 Hz sine goes from stretch 1 to 1.5, then +12
    semitones:
    - every sample is finite;
    - the level is within 1.5% in each steady stretch;
    - 440 Hz holds at 1.5×, and the tone reads 880 Hz after the shift;
    - the length follows the settings.
  - **Allocation.** 0 bytes across `process`, `push` / `pull`, every setter, `finish`,
    `reset` and `prime`.
  - **The rest:** non-finite input, channel mismatch, setter validation (the product
    rule), finish-and-drain (1,001 frames at 1.5× give exactly 1,502),
    backpressure, and reset bit for bit against a fresh stretcher.
  - **Mutation check.** Twelve mutants are each caught:
    - keeping the centring pad;
    - a constant window normalization;
    - no re-segmenting of the vocoder position;
    - no re-segmenting of the read-back position;
    - a latency without the read-back taps;
    - no input sanitize;
    - a too-tight FIFO discard;
    - a floored or ignored output limit;
    - the first-frame flag never cleared;
    - no copy path at pitch 1;
    - an allocation in the vocoder step.
- **`tests/bench_dsp.bcyr`, two rows:**
  - `rt pitch +3 st 512` (`process()`): 1.53 ms per 512-frame stereo block, about 13% of
    one core in real time;
  - `rt stretch 1.25 512` (push 512, pull): 1.03 ms.
  - The 22 bench functions now carry doc comments.

## [2.4.0] — time stretch and pitch shift; the AVX2 gate checks the OS

This opens the 2.4.x "Advanced DSP" line. It adds an offline phase vocoder (ADR 008), and
the 256-bit SIMD gate now applies the OS check the stdlib skips, which closes the last
open item of the 2.3.3 sweep. The roadmap is reorganized into release lines. No dependency
or toolchain change (cyrius 6.7.18, the 2.3.4 tags).

**67 suites, 2,845 assertions, all green headless.** That is the CI shape, with
`/dev/snd` masked; 2.3.4 had 66 suites and 2,761 assertions. The additions are 66 in the
new `tests/stretch.tcyr`, 16 in simd and 2 in the bundle test.

### Fixed — a SIGILL on CPUs whose OS has not enabled AVX

- **The bug.** The stdlib's `simd_has_avx2()` reads only CPUID.7.0:EBX bit 5 (cyrius
  issue `2026-11-19-simd-has-avx2-skips-the-os-check.md`), so it misses two cases.
  - **The OS has not enabled the ymm state.** That is no OSXSAVE, or XCR0 without bits
    1–2. The CPU reports AVX2 and the first 256-bit kernel raises SIGILL.
  - **The CPU's maximum basic leaf is under 7.** CPUID.7 then returns another leaf's data,
    so bit 5 reads as AVX2 on a CPU without it.
- **The fix.** dhvani's gate (`dh_simd_wide_len`) now opens the 256-bit path only when the
  stdlib bit and **`dhvani_simd_avx2_usable()`** both say yes.
  - `dhvani_simd_avx2_usable()` applies Intel SDM vol. 1 §14.7.1: max leaf ≥ 7, OSXSAVE,
    AVX, XCR0 & 6 == 6, then the AVX2 bit.
  - Four CPUID/XGETBV probes are compiled in on x86 only. XGETBV runs only after OSXSAVE
    is confirmed, since it would itself fault without it.
  - The rule is the pure function `dh_simd_avx2_rule`, so CI can test it on any CPU.
  - Drop the local check when the stdlib ships the fix (`roadmap.md`, 2.x.x).
- **Verified under qemu-x86_64**, with the probe and with the whole `tests/simd.tcyr`
  suite built and run:

  | CPU model | before | after |
  |---|---|---|
  | `-cpu max,-xsave` | SIGILL (exit 132) | gate shut; the suite passes |
  | `-cpu Haswell,level=4,-avx2` | gate open on a CPU without AVX2 | gate shut; the suite passes |
  | `-cpu max`, `Nehalem`, native | unchanged | unchanged (open, shut, open) |

- **`tests/simd.tcyr`, `avx2_gate_applies_the_sdm_check`** (+16 assertions):
  - 11 register vectors through the rule, each qemu case included;
  - on the CPU running the suite: the probe is never more permissive than the stdlib bit,
    and the gate cached exactly that answer.
  - **Mutation check:**
    - dropping the max-leaf check, the OSXSAVE check, or the full XCR0 mask each fails
      the suite;
    - wiring the gate back to the stdlib bit alone makes the qemu `-xsave` run SIGILL
      again, and two checks fail under the Haswell model.

### Added — time stretch and pitch shift (`src/stretch.cyr`, ADR 008)

- **`dhvani_time_stretch(buf, ratio)`** gives `round(frames × ratio)` frames at the same
  pitch, for ratios 0.25–4. **`dhvani_time_stretch_win(buf, ratio, window_size)`** takes a
  power-of-two window from 256 to 65536 (the default is 2048).
- **`dhvani_pitch_shift(buf, semitones)`** (±24) and **`dhvani_pitch_shift_ratio(buf,
  factor)`** (0.25–4), plus `_win`, multiply every frequency and keep the length.
- **How it works:**
  - **Framing.** A phase vocoder with periodic-Hann frames and the synthesis hop fixed at
    N/4. The analysis positions are rounded from m · Hs / ratio, which makes the length
    and the average ratio exact.
  - **Phase propagation.** Identity phase locking (Laroche & Dolson): each peak advances
    at its measured frequency, and the bins of its region keep their offsets from it.
  - **Normalization.** The overlap-add is divided by the summed squared window.
  - **Pitch.** Pitch shift is a stretch by p, then a windowed-sinc read-back at p samples
    per output sample, low-passed at 1/p when shifting up.
- **Why the locking is there from the start.** The plain vocoder carries the first frame's
  cross-bin phase pattern into every later frame. That frame straddles the buffer start,
  so the overlapping frames stop adding up:
  - a stationary sine came out at 0.87 of its level at 2× and 0.16–0.34 at 4×;
  - at 0.25× the frequency was 7% off.

  With locking, the worst case across 110 Hz–5 kHz and all seven ratios is a 3e-6
  frequency error and 0.9943 of the level.
- **Contract:**
  - It returns a new buffer, or 0 on bad arguments (NaN ratios included), and never
    modifies the input.
  - Channels are processed independently; a silent channel stays exactly 0.
  - A non-finite input sample reads as 0, and no output sample is non-finite.
  - It is offline: it allocates the output and O(window + output) scratch per call. The
    real-time form is 2.4.1.
- **`tests/stretch.tcyr`** (66 assertions, 9 groups). The references are analytic:
  - argument and length rules;
  - ratio 1 and pitch 0 rebuild the input (≤ 1e-9, windows 512–4096);
  - frequency (≤ 1e-4) and level (≤ 1.5%) for 4 tones × 7 ratios, plus 3 other windows;
  - two tones keep their amplitudes and carry over 99% of the energy;
  - pitch moves of ±12, +7, −5, ±24 and +0.5 semitones;
  - 8 kHz shifted +24 semitones is removed, not aliased (under −34 dB);
  - channel independence and non-finite input.
  - **Mutation check.** Eight mutants are each caught:
    - no phase locking;
    - peak phases not propagated;
    - bins not offset from their peak;
    - no input sanitize;
    - no anti-alias filter on the way up;
    - normalizing by the wrong window sum;
    - no spectrum mirroring;
    - a floored length.
- **In the bundle:** `[lib].modules` lists 56 modules, `src/stretch.cyr` after
  `noise_reduction`. `tests/bundle.tcyr` runs both entry points.
- **`tests/bench_dsp.bcyr`, two rows** (one second of stereo at 44.1 kHz, the mean of two
  runs):
  - `stretch 1s st 1.25x`: 137 ms;
  - `pitch 1s st +3 st`: 454 ms. The windowed-sinc read-back dominates: four trig calls
    per tap. The table-driven kernel that 2.4.1's real-time form needs will remove that.

### Fixed — the fmt and lint gates

- **`cyrius audit`'s fmt and lint checks had been failing since 2.3.3**, on test files
  untouched since then.
  - **fmt.** Five files wanted 2-space continuation lines at the top level:
    `dsp_reference`, `g2p`, `integration_advanced`, `meter` and `ops`.
  - **lint.** Eleven lines were over 120 characters, in `convert`, `dsp`, `integration`,
    `integration_advanced` and `proptest`.
- **The fix is layout only.**
  - The fmt change is 14 lines of whitespace (`git diff -w` is empty).
  - The long lines are wrapped. Two of them hoist a sub-expression into a local.
  - Every one of the nine suites passes with the same assertion count as before.
- CI runs `cyrius test` only, so CI was never red. The 2.3.4 entry wrongly said the audit
  passed, and is corrected.
- **Audit now:** fmt, lint, tests and benches pass. The audit still exits 1, on its docs
  check alone.
  - That check counts every public fn without a doc comment, tests included.
  - The debt predates this line: 522 undocumented fns at the 2.3.4 commit by
    `cyrdoc --check`, 491 now.
  - 2.4.0 adds none. It documents every fn in the 2.3.4 / 2.4.0 files (multiband,
    stretch and the simd gate, with their tests) and the 14 `_scalar` SIMD oracles.

### Changed — the roadmap

- **`docs/development/roadmap.md` lists only what is left**, by release line:
  - 2.4.x Advanced DSP: time and pitch, real-time time and pitch, noise suppression,
    multiband extras;
  - 2.5.x MIDI advanced: SMF, sync, SysEx, MPE;
  - 2.6.x formats and sample rates: G.711 and i8, high rates, oversampling;
  - 2.x.x items waiting on something outside dhvani: bhava, the stdlib AVX2 fix, SIMD
    compare verbs, f32 lanes, JACK, CoreAudio / WASAPI / WASM, and consumer ports;
  - a "Not planned" list.
- The shipped milestones (M0–M6, the 2.0.0 criteria, the 2.3.3 sweep list) moved out of
  the roadmap. The CHANGELOG has them.

## [2.3.4] — multiband compressor, streamed onset flux, MIDI min-center-max

The first item of the post-2.0.0 "Advanced DSP" backlog: a multiband compressor (ADR 007).
Also onset and tempo detection on a per-frame flux, MIDI 1.0 → 2.0 up-scaling on the spec's
min-center-max rule (ADR 005), and ADR 006 on the math base. No dependency or toolchain
change: every dep was already on its newest tag (checked against each remote on
2026-11-20), and cyrius stays 6.7.18.

**66 suites, 2,761 assertions, all green headless** (the CI shape, `/dev/snd` masked; 2.3.3
had 65 / 2,612). `cyrius audit`: lint, tests and benches pass.
- **Correction, made in 2.4.0.** This entry first said the whole audit passed. Its fmt and
  lint checks failed, on test files unchanged since 2.3.3.
- The run was piped through `tail`, which masked audit's exit code, so the failures went
  unread.
- 2.4.0 fixes those files.

### Added — multiband compressor (`src/multiband.cyr`, ADR 007)

- **`dhvani_mbcomp_new(crossovers, sample_rate, channels)`**: 2 to 8 bands. The crossovers
  are a vec of ascending Hz, each inside [1 Hz, 0.499 × rate]. Returns 0 on bad input.
- **Signal path:**
  - Linkwitz-Riley 4th-order crossovers: two cascaded Butterworth biquads per side, split
    as a tree.
  - Allpass compensation on the lower bands, then one `DhCompressor` per band, then the
    sum.
  - With no band compressing, the output is the input through the crossovers' allpasses:
    flat magnitude, no latency.
- **Control:**
  - `set_band_params(band, params)`, validated and copied like `dhvani_comp_set_params`;
  - `set_band_bypass` and `band_is_bypassed`;
  - `band_gain_reduction_db` (NaN for a bad band);
  - `set_crossovers` (same count; redesigns in place and keeps state);
  - `set_sample_rate` (re-checks the crossovers against the new Nyquist);
  - `reset`, `set_bypass` / `is_bypassed`;
  - `num_bands`, `channels`, `sample_rate`, `crossover(i)`.
- **Real time:** `process` walks the host block in 256-frame chunks through scratch made
  in `new()`, so it allocates nothing for any block size. The chunking does not change a
  bit of the output. The setters allocate nothing either.
- **Bad input:**
  - A NaN or ±Inf sample enters the crossover as 0, so no filter state is poisoned, and
    the output is always finite.
  - A buffer whose channel count differs from the instance's is refused with
    `DHVANI_ERR_INVALID_CHANNELS` and left untouched.
- **In the bundle:** `[lib].modules` now lists 55 modules, `src/multiband.cyr` after the
  de-esser. `tests/bundle.tcyr` builds and runs one.
- **`tests/multiband.tcyr`** (99 assertions, 14 groups). The reference is analytic, since
  there is no oracle:
  - uncompressed output against the allpass chain, ≤ 1e-9, for 2/3/4/8 bands, 1 to 3
    channels and 44.1/48/96 kHz;
  - a sine's level within 1e-6 at 50 Hz–12 kHz, crossovers included;
  - compression stays inside its band (60 Hz vs 6 kHz, both ways);
  - host blocks of 1–1000 frames give the same bits;
  - 0 bytes per call;
  - non-finite and max-magnitude input; channel mismatch, `frames` bounds, bypass;
  - setter validation (refusals change nothing; params are copied);
  - `set_crossovers` / `set_sample_rate` / `reset` equal a fresh instance bit for bit.
  - **Mutation check.** Eight mutants are each caught: no compensation allpasses, LR2
    instead of LR4, compensation at the wrong crossover, no input sanitize, chunk frames
    not set, the top band dropped from the sum, `set_sample_rate` skipping the
    compressors, `set_crossovers` skipping the allpasses.
- **`tests/bench_dsp.bcyr`, three rows** (the mean of two runs, `BENCHMARKS.md`):
  `comp stereo 512` (41.9 µs), `mbcomp 3b st 512` (216 µs, 5.2× one compressor) and
  `mbcomp 3b 1s stereo` (23.2 ms per second of audio, 2.3% of a core).

### Verified — the jalwa consumer

- jalwa (the media player) builds against the Cyrius bundle. It pins dhvani 2.2.4's
  `dist/dhvani.cyr`, with cyrius 6.6.3 and abaco 2.4.6.
  - It calls 17 dhvani functions: graphic EQ and its settings, buffer construction,
    RMS/peak, and `dhvani_analysis_suggest_gain`.
  - It also calls one accessor, `DhGraphicEqSettings_set_enabled`.
- Against 2.3.4:
  - All 17 signatures and the `DhGraphicEqSettings` layout are unchanged since 2.2.4.
  - jalwa's own `tests/dsp.tcyr` passes against the 2.3.4 bundle (42/42) on cyrius 6.7.18
    with abaco 2.8.0. It was run from a scratch harness; jalwa's tree was not changed.
- 2.3.3 copies the graphic EQ's settings into the EQ. jalwa is unaffected: it re-sends its
  settings through `dhvani_geq_set_settings` before each use.
- jalwa moves to 2.3.4 by bumping its own pins: cyrius 6.7.18, abaco 2.8.0, dhvani 2.3.4.

### Changed

- **MIDI 1.0 → 2.0 up-scaling is the MIDI 2.0 spec's min-center-max rule** (ADR 005,
  user decision 2026-11-19). This diverges from the oracle.
  - **Why.** The oracle used plain bit replication, which moves every centre value.
    Pitch bend 8192 went to `0x80020008`, not `PITCH_BEND_CENTER`, so a MIDI 1.0 bend at
    rest became a slight detune. Velocity 64 went to `0x8102` and CC 64 to `0x81020408`.
  - **Now.** `dhvani_miditx_velocity_7_to_16`, `dhvani_miditx_cc_7_to_32` and
    `dhvani_miditx_pitch_bend_14_to_32` share `dh_miditx_scale_up`, the spec's reference
    algorithm:
    - 0, the centre and the maximum land exactly on the 2.0 minimum, centre and maximum
      (8192 → `0x80000000`, 127 → `0xFFFF` / `0xFFFFFFFF`);
    - at or below the centre a value is a plain shift; above it, the low source bits
      repeat downward.
  - **What every caller sees.** Every up-scaled value except 0 and the maximum changes;
    the note-on and CC struct conversions use the same scalers. Down-scaling is unchanged,
    and every value still round-trips exactly.
  - **Out-of-range input.** A 7-bit input of 128–255 now saturates to 127, and a 14-bit
    input above 16383 to 16383. The oracle let them wrap.
- **Onset detection and tempo detection no longer build the whole spectrogram.**
  - **The change.**
    - The new `dhvani_spectral_flux_from_buffer(buf, window_size, hop_size)` computes the
      flux one STFT frame at a time, keeping two magnitude frames.
    - `dhvani_detect_onsets` and `dhvani_beat_onset_strength_envelope` (so
      `dhvani_detect_tempo`) now use it.
  - **Memory.**
    - Was O(window_size × frames), now O(window_size + frames).
    - For 10 s at 2048/512, the spectrogram held 858 frames of 1,024 bins: 7,114,872
      bytes. The stream allocates 72,544 bytes, measured as an `alloc_used()` delta.
    - A 3-minute track held about 127 MB, which the bump allocator never gives back.
  - **Output.** It is `dhvani_spectral_flux(dhvani_stft(...))`, bit for bit, for every
    window, hop and frame-count edge tested. It refuses exactly what `dhvani_stft` refuses.
  - **Unchanged.** `dhvani_spectral_flux(sg)` keeps its signature and output, for callers
    that already hold a spectrogram.
  - **Speed.** Measured interleaved against 2.3.3 (`BENCHMARKS.md`), it is slightly faster,
    with no per-frame vecs: `detect_onsets` 17.23 → 16.97 ms and `detect_tempo`
    17.28 → 16.98 ms for 1 s of stereo.
- **The STFT frame is one shared step.** `dh_stft_frame` windows, transforms and writes
  one frame's magnitudes into a caller-owned row.
  - `dhvani_stft` and the streamed flux both call it.
  - `dh_stft_args_ok` and `dh_stft_frame_count` hold the validation and frame count the
    two paths share.
  - The spectrogram path's output is unchanged.

### Added

- **`tests/onset.tcyr`, two new groups** (42 assertions, was 20):
  - `flux_from_buffer_matches_spectrogram` covers the bit-for-bit match against the
    spectrogram path (stereo, odd hop, hop 1, hop past the window, silence), the
    frame-count edges and every refusal.
  - `flux_memory_is_per_frame` puts an `alloc_used()` bound on the stream and checks the
    spectrogram path's size for contrast.
- **`tests/beat.tcyr`, `envelope_streams_the_flux`.**
- **Mutation check.** Two mutants of the stream are each caught:
  - dropping the frame swap;
  - stepping frames by one sample instead of the hop.
- **`tests/bench_dsp.bcyr`: `onsets 1s 2048/512` and `tempo 1s` rows.**
- **`tests/translate.tcyr`, min-center-max coverage** (333 assertions, was 310):
  - `upscale_is_min_center_max` pins the centres, the extremes, the note-on and CC struct
    paths, and hand-computed vectors either side of the centre. The vectors are checked
    against a separate implementation of the spec algorithm.
  - `upscale_monotone_over_the_whole_domain` checks every 7- and 14-bit value: strictly
    increasing, inside the result width, and an exact round trip.
  - `scalers_mask_to_rust_type_width` now expects saturation, not the oracle's wrap.
  - The oracle's 12 tests pass unchanged.
  - **Mutation check.** Three mutants are each caught: a single repeat instead of the
    loop, no 7-bit saturation, and CC back on bit replication.
- **ADR 006** (`docs/decisions/006-math-base-abaco.md`) records the Wave B decision that
  abaco is dhvani's math base. This closes the last open 2.0.0 criterion that was
  dhvani's own to close.
  - dhvani calls eight abaco helpers and one hisab function (`hvec3_new`).
  - hisab stays as the siblings' dependency, not as a second math base.

### Upstream

- **Filed in cyrius:** `docs/development/issues/2026-11-19-simd-has-avx2-skips-the-os-check.md`.
  - `simd_has_avx2()` and `simd_has_fma()` skip the OSXSAVE/XCR0 check and the
    maximum-leaf check.
  - Under `qemu-x86_64 -cpu max,-xsave` the gate says yes and the next `f64v256_*`
    raises SIGILL. dhvani's 256-bit path inherits this until the stdlib is fixed.

## [2.3.3] — P(-1) sweep: audit, hardening, refactor, optimization

A full audit of `src/` (58 files, 10.3k lines) in seven module groups, each read against
`rust-old` and its tests. Every P-1/P-2 claim was proven with a probe before it was
fixed, and every fix has a regression test that fails on the 2.3.2 sources. Every
behaviour change that diverges from the oracle is recorded in
**`docs/decisions/005-hardening-divergences.md`**. No dependency or toolchain change
(cyrius 6.7.18, the 2.3.2 tags).

### Fixed — regressions in 2.3.2's new code

- **The biquad stereo fast path ran `vec_len(samples) / 2` frames, not `frames`.**
  - Rust's `samples.len()` is safe there, because its buffers keep that invariant. The
    de-esser's sidechain vec only ever grew, so it does not.
  - After a large block, every smaller stereo block also filtered the stale tail of the
    earlier one, so the detector state drifted. 58 of 512 samples differed when the same
    signal was split differently into blocks.
  - The fast path now runs `min(frames, len / ch)` frames. The de-esser truncates its
    sidechain to the block.
- **`dhvani_resample_sinc`'s new default path walked raw pointers sized from
  `new_frames * ch` with no size check.**
  - A 0 Hz source rate makes the ratio infinite. `f64_to` then saturated `new_frames`,
    the product wrapped, and the stores ran off the heap (SIGSEGV). A huge target rate
    did the same.
  - The old loop had aborted cleanly. Both paths now refuse such shapes and return 0
    (`dh_resample_rates_ok`).

### Fixed — P-1 (memory safety, process abort, unbounded leak, wrong output on valid input)

- **Capture overran its buffer.** `dhvani_capture_read` / `_read_fmt` sized the PCM
  buffer from the caller's arguments, not from the device's negotiated format. A 32-bit
  device read with the 16-bit `capture_read` let the kernel write 4 KB past the heap
  buffer. This is the capture-side twin of 2.2.3's playback fix.
  - The buffer is now sized from `vani_format_get`, a mismatch is refused, and only the
    frames actually read are decoded.
- **Device I/O never prepared the stream.** `dhvani_playback_open_fmt` /
  `dhvani_capture_open_fmt` configured the device (HW_PARAMS, which leaves it in SETUP)
  and called START with no PREPARE. vani's write-recovery table maps SETUP to failure.
  - Playback now runs configure → prepare. The first write starts the stream.
  - Capture runs configure → prepare → start, and each step is checked.
- **Real-time paths that allocated on every call** (a leak under the free-less allocator):

  | path | leaked | now |
  |---|---:|---:|
  | `dhvani_recorder_read` (the RT capture loop) | 32,696 B per block | 0 |
  | `dhvani_playback_write`, `dhvani_capture_read` | 4,112 B per call | 0 in steady state |
  | `dhvani_noise_reducer_process` | 262–392 KB per call | 0 |
  | biquad `set_params` / `set_sample_rate` (so EQ `set_band`, de-esser, graphic EQ) | 40 B per change | 0 |
  | graphic EQ `set_band` / `load_preset`, de-esser `set_params` | 800 B / 296 B per call | 0 |
  | meter `peak_load` / `bank_load` / `read_all` | 152 B per poll | 0 via the new readers |
  | graph plan swap | every node buffer, about 16.7 KB per swap for 4 nodes | 0 |
  | MIDI clip queries, route `filter_event`, translators | 32–152 B per call | 0 via `_into` |
  | `dhvani_pan_set_pan` | 16 B per call | 0 |
  | convolution channel-count switch | 428 KB+ per switch | 0 (storage only grows) |

- **`moddelay.set_params` with a longer base + depth aborted the next `process`.** The
  ring was never resized, so a negative index reached `vec_get`. The ring now grows,
  keeping its history, and reads are clamped to it.
- **Graph topological order differed from rust-old's.** On a graph with several sinks,
  `process()` returned a different sink's buffer, and `is_finished` checked a different
  node.
  - The ready queue now replicates Rust's exactly, including the `partition_point` insert.
  - Checked against rust-old on 400 random DAGs.
- **`dh_vec_zeros` grew by push-doubling and kept every outgrown copy.** It cost about 2× the bytes for
  every buffer the library made: 100,000 zeros took 2.1 MB instead of 0.8 MB. It is now
  one exact allocation, as is `dhvani_buffer_clone` (via the new `dh_vec_copy`). STFT,
  tempo and R128 memory halves as a result.

### Fixed — P-2 (hostile or edge input, missing guards)

- **Process aborts on bad input, now refused or passed through:**
  - negative band, meter, channel and node indices;
  - negative or zero hop sizes;
  - a short `chromagram_from_array`;
  - a buffer with more channels than a filter's state;
  - a 0-channel reverb buffer;
  - a shorter `out` vec in dither;
  - negative node ids;
  - edges to missing nodes;
  - FFT windows past 2^24 (`DH_MAX_FFT`);
  - a `dh_next_pow2` that looped forever past 2^62.
- **Wild accesses (SIGSEGV), now guarded:**
  - every sibling bridge handed an error handle (environment, mechanical, sampler, voice,
    g2p, acoustics);
  - `dhvani_playback_write(0, …)`;
  - player/recorder constructors with a refused ring or 0 channels (SIGFPE);
  - a null plan or swap handle;
  - `dhvani_simd_biquad_stereo` with short `coeffs` or `state` vecs.
- **NaN accepted by `validate()`** where rust-old's `contains` rejected it. Every check now
  goes through the new `dh_in_range`.
- **NaN-blind folds** in waveform min/max and dynamics true peak (the 2.2.3 sweep had
  missed them). `[0.9, NaN, 0.1]` read a max of 0.1, and `true_peak` could come out below
  `peak`.
- **One NaN or Inf sample latched forever** in biquad/svf state, delay and reverb rings,
  the compressor/limiter detector and the meter's RMS/LUFS sums. Each one silenced the
  effect until `reset()`. It no longer persists (ADR 005).
- **Shapes and formats:**
  - the PCM player and recorder move whole frames only, where a 6-channel push could
    misalign every later sample;
  - bit depths other than 16/24/32 are refused, where they used to be treated as 32;
  - `playback_write` checks the device's channel count;
  - negative buffer shapes are refused;
  - `silence()` refuses a `channels * frames` overflow;
  - `dhvani_meter_level_new` takes an INTEGER sample rate, like every other constructor.
    Given `48000` it had built a zero-length window and pinned LUFS at -200.
- **Sample rates:** a biquad or svf at a sample rate under 3 designs pass-through
  coefficients, not NaN.

### Fixed — P-3 (parity with rust-old, contracts)

- **Restored to the oracle's behaviour:**
  - the Hard/Soft velocity curves saturate at 255 like `as u8` (Hard(200) was 314);
  - same-frame automation breakpoints keep the oracle's order and search;
  - phase wraps use Rust's `x % 1.0` (`dh_fmod1`) instead of a single conditional
    subtract;
  - routing skips a `-0.0` crosspoint;
  - spectrum peak and chroma dominant class break ties toward the LAST maximum, as Rust's
    `max_by` does;
  - a graphic EQ rebuild zeroes the filter state;
  - PCM decode divides by 2^(bits-1), 32768 for 16-bit, as rust-old's `i16_to_f32` does
    (it was 32767);
  - `render_environment` / `render_impact` fail instead of returning a 1 Hz silence
    buffer;
  - negative delay times become 0 samples.
- **Parameter handles are copied into instance-owned storage** (compressor, limiter,
  envelope, gain smoother, delay, reverb, de-esser, graphic EQ, EQ bands, graph node
  table). A caller mutating its handle can no longer bypass `validate` or half-apply a
  change.
- **Consistent error returns:** the handle-returning bridges return 0 on failure. Before,
  they returned a mix of negative garjan / goonj codes and `DHVANI_ERR_DSP`.
- **Oracle bugs fixed, recorded in ADR 005:**
  - a MIDI 2.0 note-on whose velocity scales to 0 becomes velocity 1, not a note-off;
  - `MidiClip::merge` extends to the latest note end;
  - `merge(c, c)` works;
  - `acoustics_convolve_multiband` convolves the trailing `frames % 512`, which the
    oracle left raw;
  - the default capture/playback device is the first that opens, in (card, device)
    order, not the first `/dev/snd` readdir entry.
- **Smaller fixes:**
  - the reverb flushes subnormals on its ring stores;
  - `record.cyr` stores fixed 64 Ki-sample chunks, so a push never copies the take (a
    stereo take used to stall for hundreds of ms at the 268 MB grow);
  - `capture` validate refuses negatives;
  - `dhvani_plan_total_latency` is computed at compile time.

### Changed — optimization

All bit-identical to the code they replace, proven by tests against kept references or
golden checksums:

- **FFT:** twiddle tables cached per size, raw storage walk. 6.2× at 1024 points. The
  old code is kept as `dhvani_fft_in_place_scalar`.
- **R128 / LRA:** the O(n²) insertion sort became `vec_sort_by`. 1.2 s → 2 ms on 30 min
  of blocks.
- **Graph:** a cycle is O(N+E) through dense slots, with raw zeroing. 32 nodes go from
  209 to 48 µs, 200 nodes from 298 to 33 µs.
- **Meter:** a running sum replaces the per-meter LUFS buffer (150 KB at 48 kHz). 3.1×.
- **Other walked loops**, with coefficients and fields hoisted per block:
  - filters and dynamics: svf (2.4×), the biquad generic loop, delay (3.6×), moddelay,
    compressor, limiter;
  - effects: reverb (flat rings, compare-and-wrap), EQ, de-esser, convolution,
    noise reduction;
  - buffer and format work: pan (6.9×), waveform, crossfade (trig once per frame), fades,
    the i32 / f64 converters, PCM pack/unpack, `pool_release`, dynamics, STFT;
  - the mono resampler (no gather copy).
- **Spectral flux** is shared by onset and beat detection, which had duplicated it.
- **MIDI clip queries** binary-search their start and stop at the first note past the
  window. A `max_note_duration` on the clip keeps that sound.

### Added

- **Allocation-free forms:**
  - MIDI: `dhvani_midi_clip_{notes_at,note_ons_at,note_offs_at,events_in_range}_into`,
    `dhvani_midiroute_filter_event_into`, `dhvani_miditx_*_into`, and `_init`
    re-initialisers for every event type;
  - meter: `dhvani_meter_peak_left/right`, `bank_left/right`, `peak_load_into`,
    `bank_load_into`, `bank_read_all_into`;
  - I/O: `dhvani_capture_read_into`, `dhvani_recorder_read_into`,
    `dhvani_player_push_from` (resume a partial push by frame), `dhvani_*_render_into`
    for the synthesis, sampler, voice, environment and mechanical bridges;
  - `dhvani_acoustics_convolution_from_multiband`, a reusable convolver for per-block use.
- **Convolution:** `dhvani_conv_latency_frames` and `dhvani_conv_render` (the
  latency-compensated offline form).
- **Helpers:**
  - `dhvani_biquad_design_into`;
  - `dh_in_range`, `dh_fmod1` and `dh_min_ignore_nan` (error / simd);
  - `dh_vec_copy`;
  - `dhvani_resample_sinc_scalar`, rust-old's `not(simd)` loop kept as the oracle;
  - `dhvani_device_candidates`;
  - `DH_MAX_FFT`.
- **Tests:** `tests/bench_dsp.bcyr`, benchmarks for the per-block DSP paths, which A/B
  against 2.3.2.

### Verified

- `cyrius distlib` → `cyrius test` with `/dev/snd` hidden, the way CI runs: **65 suites,
  2,612 assertions, 0 failed** (2.3.2: 1,759).
- **Convolution streaming:**
  - With aligned calls, the output hashes identically to 2.3.2's output read one block
    later.
  - `tests/convolution.tcyr` checks:
    - the exact one-block latency;
    - full processing of 256-frame calls;
    - bit-identical output across four ways of splitting a stereo signal;
    - agreement within 1e-9 with a direct time-domain convolution;
    - `render`'s alignment.
  - Mutation-checked: an undelayed dry path fails 2 groups. Convolving before retiring
    the emitted overlap (the oracle's order under the new timing) fails 5.
- Every new regression group fails on the 2.3.2 sources, each in the way it should. That
  includes the resample SIGSEGV, the dither and moddelay aborts and the allocation counts.
  It was checked by running the new tests against a snapshot of the tagged tree, and each
  repair group's own pre-fix runs.
- `cyrius fmt --check` and `cyrius lint` are clean on every source file, and on every test
  file this release touched. Five untouched test files (`convert`, `dsp`, `integration`,
  `integration_advanced`, `proptest`) still carry their earlier lint warnings.
- No name added to `src/` collides with the 19 bundles in `lib/`. One internal function
  was removed (`dh_midi_event_alloc`, no callers).
- `dist/dhvani.cyr` regenerated: 12,689 lines. distlib still names `is_err` on
  x86_64-windows only (see 2.2.7).
- **Benchmarks:** 2.3.2 against 2.3.3, interleaved twice, in `BENCHMARKS.md`.
  - pan 7.0×, noise reduction 6.2×, convolution 5.5×, FFT 4.2×, reverb 2.7×, waveform
    2.7×, delay 2.6×, svf 2.3×, dynamics 1.6×, limiter / R128 / compressor 1.3–1.4×.
  - The 2.3.2 kernels and per-sample paths are within ±3 %.

### Changed — API (behaviour visible to callers)

- **Convolution reverb `process` streams with one block of latency** (ADR 005; user
  decision).
  - Before, the oracle's zero-latency timing wrote a block only into the call that
    completed it. So a host block that was not a multiple of 512 returned some frames
    dry: with 256-frame calls, every other call was dry.
  - Now output frame t is `dry * x[t - B] + mix * wet[t - B]`, with B = `block_size`
    (512 by default). The first block after construction, `reset()` or a channel-count
    change is silence.
  - Every frame is processed for any host block size, and the output is bit-identical
    however the input is split into calls.
  - For aligned calls the output is 2.3.2's, bit for bit, one block later.
  - Report `dhvani_conv_latency_frames(self)` to latency compensation. Use
    `dhvani_conv_render(self, buf)` for an aligned offline result.
  - `dhvani_acoustics_convolve_multiband` now runs `render`, which convolves every frame
    of any length.

- `dhvani_meter_level_new(channels, sample_rate)` takes an integer rate.
- `dhvani_swap_handle_swap` returns an error code.
- `dhvani_recorder_read` returns the recorder's reused buffer, valid until the next read.
- **Error returns that changed:**
  - `dhvani_env_render_environment` / `_render_impact`, `dhvani_mech_render_engine` and
    `dhvani_acoustics_export_ir_wav` return 0 on failure;
  - `dhvani_playback_write` returns 0 for an empty buffer and -1 on a mismatch.
- **Analysis on silence and ties** (parity with rust-old):
  - silence's `dominant_frequency` is now `(n - 1) · fr` (about 22 kHz at 1024 / 44.1 kHz),
    not 0;
  - silence's chroma `dominant_name` is "B", not "C";
  - ties go to the later bin.
- **The default device** on a machine whose card 0 is HDMI-only (this development box is
  one) is now card 0's HDMI output. Before, it was whatever `/dev/snd` listed first. Pass
  an explicit device to pick the analog card.

### Known

- **`simd_has_avx2()`** (stdlib `lib/simd.cyr`) reads CPUID.7.EBX[5] only. It does not
  check OSXSAVE/XCR0 or the maximum CPUID leaf. A hypervisor that hides YMM state but
  reports AVX2 would SIGILL in dhvani's 256-bit path on rows of 64 or more. This is an
  upstream stdlib fix.
- **Two hardware paths are verified only by reasoning:** capture short reads, and the
  PREPARE/START sequence.
  - The fix follows vani's own contract: `vani_configure` does HW_PARAMS only, and its
    write-recovery table maps SETUP to failure.
  - A silent 10 ms write on this box could not run in either version, because PipeWire
    holds every PCM device (the open fails), so it says nothing either way.
- **Deferred:**
  - streaming onset/beat flux instead of materializing the spectrogram;
  - the R128 block loop's `vec_get` walk;
  - min-center-max MIDI 2.0 upscaling (ADR 005, *Not changed*).

## [2.3.2] — SIMD kernels restored, and the newest dependency tags with nothing held back

Toolchain `cyrius` stays **6.7.18** (still the newest). Two changes:

- **The SIMD arms are back.** `src/simd.cyr`'s 14 kernels run on Cyrius's packed verbs.
  The oracle's two callers that ran their `not(simd)` code are back on its default path.
- **Every dependency is on its newest tag.** abaco's 2.3.1 hold lifts, because naad renamed
  the clashing name. The goonj / yukti `DH_SIZE` heap overrun is closed upstream.

### Added — SIMD acceleration (the roadmap's "SIMD re-acceleration")

The oracle accelerated these kernels with `std::arch` (SSE2/AVX2, NEON) and kept scalar
fallbacks beside them. Through 2.3.1 the port had only the fallbacks: Cyrius had no vector
facility. It now has flat-array packed verbs, `f64v_*` (2 f64 lanes: SSE2 / NEON / cx loops)
and `f64v256_*` (4 lanes, AVX2), which abaco and goonj already use.

- **Two forms per kernel, as in the oracle.** `dhvani_simd_<k>` is the accelerated kernel.
  `dhvani_simd_<k>_scalar` is the fallback (`rust-old` `<k>_scalar`), kept as its parity
  oracle. The scalar bodies are the 2.3.1 kernels unchanged.
- **Packed:** `add_buffers` and `apply_gain` (256-bit from 64 elements on an AVX2 CPU,
  chosen by CPUID through the stdlib's `simd_has_avx2`, else 128-bit), `sum_of_squares` and
  `weighted_sum` (128-bit dot), and `biquad_stereo` (an interleaved L/R frame is one 2-lane
  vector).
- **Walked:** `peak_abs`, `clamp`, `noise_gate` and the six PCM conversions. There is no
  packed min/max, compare or convert verb, so these stay scalar, but over the vec's element
  storage instead of a `vec_get`/`vec_set` call (two bounds checks) per element. `peak_abs`
  and the clamps test inline, in `dh_max_ignore_nan`'s and `f64_clamp`'s order, so the bits
  are the same.
- **No tail overrun.** The packed verbs step 2 or 4 lanes with no scalar tail: an odd `n`
  writes one element past `dst` (abaco shipped that heap overrun through 2.4.8). Every call
  goes through the new `dh_simd_row_add` / `_scale` / `_dot` / `_sum` helpers. They run the
  256-bit prefix, then the 128-bit middle, then the odd element in scalar code.
- **`dhvani_biquad_process` takes the oracle's stereo fast path again**
  (`rust-old/src/dsp/biquad.rs:233`). A 2-channel buffer with `|mix - 1| < f32::EPSILON`
  runs through `dh_simd_biquad_stereo_raw`, which reads the filter's own `DhBiquadCoeffs`
  and two `DhBiquadState`s in place, so no vec is built. As in the oracle, the output is
  pure wet, where the dry/wet loop would add `input * (1 - mix)`.
- **`dhvani_resample_sinc` takes the oracle's default path again** (`simd` is a default
  feature in `rust-old/Cargo.toml`). Each output frame's kernel weights are computed once
  and shared by every channel, and each channel's taps are gathered into one row for the
  packed weighted sum. Through 2.3.1 the port ran the `not(simd)` loop under this name: it
  recomputed the windowed sinc for every channel and treated `|weight sum| <= 1e-10` as
  silence. That loop is kept as **`dhvani_resample_sinc_scalar`**. The default path's
  threshold is the oracle's 1e-6.
- `cyrius.cyml` declares the stdlib **`simd`** leaf. goonj already pulled it in, but dhvani
  now calls it itself. **A consumer of `dist/dhvani.cyr` needs `simd` in its own stdlib
  list.** The packed verbs are compiler builtins and need nothing.

**Parity.**

- Every element-wise kernel is **bit-identical** to its `_scalar` form, on both lane widths.
  This includes the stereo biquad, which keeps mul then add and never fuses.
- The two reductions add in lane order (two partial sums, then their total), as the oracle's
  SSE2 arm did. They therefore differ from the left-to-right scalar sum in the last bits;
  the oracle tolerates 1e-3 / 1e-2. They use only the 128-bit kernel, so the answer does not
  depend on whether the CPU has AVX2.

**Throughput** (512-sample block, x86_64 with AVX2, against 2.3.1's kernels on the same deps;
`BENCHMARKS.md`):

| kernel | speedup | kernel | speedup |
|---|---:|---|---:|
| `apply_gain` | 61× | `i16_to_f32` | 5.0× |
| `add_buffers` | 58× | `clamp` | 4.4× |
| `sum_of_squares` | 14.7× | `biquad_stereo` (256 frames) | 4.3× |
| `weighted_sum` | 12.7× | stereo `biquad_process` (256 frames) | 3.8× |
| `peak_abs` | 5.7× | `f32_to_i16` | 2.8× |
| | | `noise_gate` | 2.6× |

Per second of stereo audio: gain 54×, peak 5.9×, biquad lowpass 3.85×, and EBU R128 1.82×
(its K-weighting runs the stereo fast path). The compressor, limiter, dynamics, FFT and
per-sample paths do not touch the kernels and are flat. Against the Rust oracle,
`apply_gain` went from 178× slower to 3.4×, and the stereo biquad from 34× to 5.4×
(`docs/benchmarks-rust-v-cyrius.md`).

### Dependencies

| dep | was | now |
|---|---|---|
| abaco | 2.7.0 | **2.8.0** (the 2.3.1 hold lifts; see below) |
| hisab | 3.4.1 | **3.5.0** |
| goonj | 2.3.1 | **2.3.2** |
| naad | 2.3.3 | **2.3.5** |
| shravan | 2.9.3 | **2.12.6** |
| svara | 3.6.3 | **3.14.0** |
| nidhi | 2.2.1 | **2.3.0** |
| ghurni | 2.7.2 | **2.8.0** |
| garjan | 2.6.3 | **2.8.0** |
| prani | 2.1.1 | **2.3.3** |
| varna | 2.5.2 | **2.6.0** |
| shabdakosh | 3.1.1 | **3.2.0** |
| shabda | 3.1.1 | **3.2.0** |
| sakshi, sankoch, patra, yukti, vani | 2.5.10, 2.8.9, 1.16.6, 2.3.18, 1.2.10 | unchanged (already newest, and equal to the 6.7.18 snapshot) |

The newest tags' manifests agree with each other. The one exception is nidhi 2.3.0, which
pins shravan 2.12.4; the resolver keeps the root's 2.12.6 and notes it. `abaco 2026.3.18` is
the pre-port Rust CalVer tag and has no `cyrius.cyml`.

### Fixed upstream — two collisions close, and the 2.3.1 hold lifts

- **`DH_SIZE` heap overrun (open since 2.2.7).** goonj and yukti both defined `DH_SIZE`, and
  yukti's 24 won in every dhvani unit, so goonj's `generate_dhvani_ir` (reached by
  `dhvani_acoustics_generate_ir`) reserved 24 bytes and wrote 88. goonj 2.3.2 renamed its
  family `DHVANI_IR_*`, and the constructor now reserves 88.
- **abaco 2.8.0.** naad 2.3.4 renamed its `power_spectrum(x)` to `naad_power_spectrum`, so
  abaco's `power_spectrum(re, im, out, n)` no longer collides, and shravan 2.9.4 renamed its
  `_fft_pow2`. abaco 2.8.0's new FFT names (`fft`, `ifft`, `rfft`, `irfft`, `stft_frame`,
  `magnitude_spectrum`, `bin_frequency`, `fft_twiddles`) collide with nothing. dhvani calls
  none of them.
- **Duplicate-symbol warnings: 11 → 1.** Besides `DH_SIZE`, garjan 2.8.0 dropped its nine
  `DcBlocker_*` accessors (prani's remain). Only `detect_format` (sankoch · shravan) is
  left, as before.

### Audit

- **Resolved from an empty `lib/`** in a scratch copy. Exactly the 13 bumped bundles
  changed and no file entered or left the footprint. `cyrius.lock` was regenerated: 77 files,
  19 commit pins (one per dep plus bayan), `cyrius deps --verify` 77/77, identical to the
  clean resolve.
- **Removed names.** 158 top-level names and enum members left a bundle: shabda 43,
  shravan 31, hisab 29, nidhi 18, shabdakosh 17, goonj 13, svara 3, garjan 2, naad 1,
  prani 1.
  - Five of them are still defined by another bundle, because each was one side of a
    collision. Four are the ones closed above: `DH_SIZE` (yukti keeps it), `DcBlocker`
    (prani), `_fft_pow2` and `power_spectrum` (abaco). The fifth is `LogLevel`, an enum
    *type* name goonj shared with sakshi (members `LOG_*` against `SK_*`), which never
    warned. goonj 2.3.2 dropped its copy.
  - The other 153 are gone from the unit. dhvani's `src/`, `tests/` and `scripts/` name none
    of them, and every remaining mention in any bundle is a comment, so nothing can rebind
    to a builtin.
- **Changed bodies among the 76 upstream functions dhvani calls:** prani
  `crvoice_vocalize{,_with_intent}`, goonj `generate_dhvani_ir` (the `DH_SIZE` fix), ghurni
  `ghurni_engine_synthesize`, hisab `hvec3_new` (now through `hisab_alloc`), `shabda_convert`,
  and svara's glottal source, tract, phoneme and sequence renderers. See *Upstream* below.

### Upstream — output that changes under dhvani's feature layers

dhvani's own DSP is unaffected. abaco 2.8.0 reports no change for the eight helpers dhvani
calls (its differential moved only `stddev` NaN bits), and naad 2.3.4 / 2.3.5 are
byte-identical on valid input. garjan 2.7.0 / 2.8.0 reproduce all 21 audio hashes, and hisab
3.5.0 changes only degenerate-input answers, with goonj reporting dhvani's rt60 and
occlusion hashes unchanged. The wrapped engines change on purpose:

- **voice_synth (svara 3.6.3 → 3.14.0)**, the largest:
  - 3.9.0: spectral tilt is Klatt TL in dB at 3 kHz (a tilt above 0 had muted ~33 dB).
  - 3.10.0: each vowel's tilt is applied in `svara_phoneme_synthesize` / `svara_sequence_render`.
  - 3.11.0: the Rosenberg pulse gains its closing phase and a ×7.13 gain (+17 dB, darker).
  - 3.12.0: formant retargets keep resonator state, which changes diphthongs.
  - 3.13.0: event tone is voiced.
- **creature (prani 2.1.1 → 2.3.3)**:
  - 2.1.2 re-solves its gain for svara's new pulse.
  - 2.3.2 removes the sample-rate dependence of render level.
  - 2.3.3 renders formants at their specified width (283 of 404 renders move, −3.0 to +8.4 dB).
  - Renders can now fail with negative codes (alloc refusal, pitch at Nyquist).
    `dhvani_creature_render_*` already maps a negative `PRANI_ERR_*` to its null sentinel.
    prani's constructors, which a consumer calls directly, can now return negative codes
    too.
- **mechanical (ghurni 2.8.0)**: phase is integrated, so audio differs wherever a speed or
  rate changes and is byte-identical at a speed held from the first sample. A misfire now
  silences the whole firing.
- **sampler (nidhi 2.2.2)**:
  - filtered voices are tracked from the first frame;
  - pitch is scaled by `sample_rate / engine_rate`;
  - polyphony and round-robin are fixed, and the chorus and reverb slots get their own
    parameters.
- **g2p (shabda 3.1.1 → 3.2.0, shabdakosh 3.2.0, varna 2.6.0)**:
  - 3.1.2: IY is /iː/.
  - 3.1.3: new English letter-to-sound and stress rules, per-language syllabification,
    letter-name acronyms, the heteronym fix and a 400 ms default SSML break.
  - 3.2.0: dictionary words take CMUdict stress.
  - varna 2.6.0 drops and respells some non-English phonemes.
- **acoustics (goonj 2.3.2)**: the `DH_SIZE` fix above. Its grid solvers moved to f32, but
  dhvani does not call them.

dhvani's ports of the oracle's feature-layer tests check shape and sanity (non-empty,
finite, in range), not golden samples, so all of them still pass.

### Changed — tests

- **`tests/g2p.tcyr`: the two heteronym tests assert the rule, not the oracle's numbers.** The
  oracle asserts `select_variant(read, ["the", "book"]) == 0` and `(..., ["want", "to"]) == 1`.
  Those indices held only while shabda assumed every rule's default pronunciation comes first.
  shabdakosh lists `read` as [/riːd/, /rɛd/], so through shabda 3.1.2 "I will read" said
  /rɛd/. shabda 3.1.3 fixed seven such rules, and `read`'s default is now index 1, so both
  asserts failed on the bump. They now compare against the rule's own `default_variant` /
  `context_variant`, which is what the oracle means, plus one new assert that the two
  differ, so the check cannot pass vacuously.
- **`tests/simd.tcyr`: 36 → 59 assertions.**
  - The oracle's five SIMD-vs-scalar tests (`simd_scalar_parity`, `i24_parity`,
    `u8_parity`, `biquad_stereo_parity`, `various_buffer_sizes`) were dropped through 2.3.1,
    when they compared the scalar path with itself. They are ported now, with the oracle's
    tolerances.
  - New: a sweep of every kernel at sizes 0–20, 63–67, 511–513 and 1025, with NaN / ±Inf /
    −0.0 inputs. It checks for exact `_scalar` bits and for no write past `vec_len` (six
    canary slots inside capacity), on the widest path and forced onto 128-bit lanes.
  - New: an `alloc_used()` check that one call of every kernel allocates 0 bytes.
- **`tests/biquad.tcyr`** `stereo_fast_path`: two blocks bit-identical to a twin filter's
  per-channel `process_sample`, 0 bytes allocated, and `mix = 0.5` still on the dry/wet loop.
- **`tests/resample.tcyr`** `default_path_matches_scalar_path`: the two paths agree within
  1e-12, up and down (down scales the kernel), at all three qualities, mono and stereo.
- Mutation-checked: an odd-tail overrun, a swapped biquad coefficient and a channel-swapped
  resampler gather each fail their groups. The biquad mutant also proves the fast path is
  the one running, since at full wet the dry/wet loop gives the same bits.
- **Bench fixtures.** `tests/hotpath.bcyr` and `tests/bench_compare.bcyr` passed
  `f64_from(44100)` where `dhvani_osc_new` / `_biquad_new` / `_svf_new` take an integer
  rate. The bit pattern is a ~4.7e18 Hz rate: the oscillator sat at phase ≈ 0 (13.5 ns at
  2.3.1 against 50 ns for a real sine), and the "1 kHz lowpass" was a near-passthrough.
  Fixed, and `hotpath` gains eight rows for the kernels it did not cover.

### Docs

- Updated: `docs/guides/simd.md` (rewritten), ADR 002, `performance.md`,
  `architecture/overview.md`, `threat-model.md`, `migration.md`, `port-audit.md`,
  `dependency-watch.md`, `state.md`, the README and the roadmap.
- In the roadmap, "SIMD re-acceleration" is done. The 2.0.0 criteria are ticked where they
  shipped (two remain open and say why), the 2.0.0 tag is marked done, and the stale
  "Moving the cyrius pin to 6.6.6" section is gone.
- Two stale claims are corrected: README and `migration.md` still listed `g2p` as blocked
  (it shipped in 2.2.0), and `performance.md` said the oracle never vectorized the biquad
  (its stereo SSE2 arm did).
- `CLAUDE.md` gains the no-tail rule for packed verbs.

### Verified

- `cyrius deps` → `cyrius distlib` → `cyrius test` with `/dev/snd` hidden, the way CI runs:
  **65 suites, 1,759 assertions, 0 failed** (2.3.1: 1,726), with `tests/hw/device.tcyr`
  taking its SKIP. With the sound card visible that suite is 11/11. The one failure the
  dependency bump alone produced was the g2p heteronym pair above.
- `cyrius lint` (0 warnings) and `cyrius fmt --check` clean on every changed source and
  test file.
- `dist/dhvani.cyr` regenerated (10,191 lines). distlib still names `is_err` on
  x86_64-windows only (see 2.2.7).
- Benchmarks: three trees interleaved twice (2.3.1 / the bump alone / 2.3.2). The bump alone
  is within ±3.8 % on every row, the run-to-run spread. Tables in `BENCHMARKS.md`.

## [2.3.1] — cyrius 6.7.18 and the newest dependency tags, with abaco held at 2.7.0

Toolchain `cyrius` 6.7.9 → **6.7.18**, and every dependency on its newest tag except abaco.
No dhvani source file changed.

### Dependencies

| dep | was | now |
|---|---|---|
| abaco | 2.5.0 | **2.7.0** (newest is 2.8.0; see below) |
| sakshi | 2.5.8 | **2.5.10** |
| hisab | 3.4.0 | **3.4.1** |
| goonj | 2.1.0 | **2.3.1** |
| naad | 2.3.0 | **2.3.3** |
| sankoch | 2.8.3 | **2.8.9** |
| shravan | 2.9.0 | **2.9.3** |
| svara | 3.6.0 | **3.6.3** |
| nidhi | 2.2.0 | **2.2.1** |
| ghurni | 2.7.0 | **2.7.2** |
| garjan | 2.6.0 | **2.6.3** |
| prani | 2.1.0 | **2.1.1** |
| varna | 2.5.0 | **2.5.2** |
| shabdakosh | 3.1.0 | **3.1.1** |
| shabda | 3.1.0 | **3.1.1** |
| patra | 1.16.0 | **1.16.6** |
| yukti | 2.3.16 | **2.3.18** |
| vani | 1.2.10 | 1.2.10 (already newest) |

The newest tags' manifests all agree with each other, and the five deps that also ship in
the stdlib snapshot are at the versions 6.7.18 carries. Every bundle in `lib/` is
byte-identical to its tag's `dist/<x>.cyr`, and those five to the snapshot's copy.

### Why abaco is held at 2.7.0

abaco 2.8.0 adds an FFT, including `power_spectrum(re, im, out, n)`. naad 2.3.3 defines
`power_spectrum(x)`. They share one namespace, and cycc refuses a duplicate fn whose arity
disagrees:

```
error:lib/naad.cyr:604:1: duplicate fn 'power_spectrum' disagrees about arity: this one takes 1, the one in lib/abaco.cyr takes 4
```

So the two newest tags cannot be built together. It is the only such collision. dhvani calls
neither function, and 2.7.0 is the newest abaco that compiles with the rest of the stack.
abaco is the ecosystem's math library and keeps the name, so the tag moves once naad gives it up. Filed with naad as
`docs/development/issues/2026-11-08-power-spectrum-clashes-with-abaco-2-8-0.md`.

### Removed — four stale files in `lib/`

`lib/thread.cyr`, `thread_agnos.cyr`, `thread_macos.cyr` and `thread_win.cyr` had left the
resolver's footprint. `cyrius deps` keeps such a tracked file but no longer refreshes it, so
all four still held the 6.6.10 snapshot from 2.2.5. They shadowed the toolchain's copy of the
`lib/thread.cyr` that sankoch includes. A resolve from an empty `lib/` does not vendor them
and compiles without them. `lib/` and `cyrius.lock` are now identical to that clean resolve.

### Changed — lock, lib and dist

- `cyrius.lock` rebuilt from empty: 77 files, `cyrius deps --verify` 77/77, and 19 commit
  pins. The 19th is bayan 1.11.1, which shravan 2.9.x declares. It is the same file the
  snapshot ships, and declaring it in `cyrius.cyml` would only add a warning.
- `lib/simd.cyr` is new, required by goonj. It shares no name with dhvani's `src/simd.cyr`.
- `dist/dhvani.cyr` regenerated (version header only). distlib still names `is_err` on
  x86_64-windows only (see 2.2.7).

### Audit

- **Removed names.** 111 top-level names and enum members left the bundles. dhvani names
  none of them, and none is left undefined for another bundle.
- **Changed bodies among the names dhvani calls.** `vec_get` / `vec_set` / `vec_push` change
  only their abort path. The naad, goonj, garjan, ghurni and svara changes are the refactors
  and hardening described under *Upstream* below.
- **6.7.10 – 6.7.18 language changes** fall on generics, closures, traits, typed pointers
  and enum separators. With strings and comments stripped, dhvani's source has no generics,
  closures, traits, typed pointers or slices, and the compiler accepts its enums.
- **Duplicate symbols.** 11 warnings, none new, and the two `silk_*` ones are gone. The goonj /
  yukti `DH_SIZE` collision is still open (2.2.7, *Known*): goonj 2.3.1 has 88, yukti 2.3.18
  has 24. Measured here: goonj's constructor reserves 24 bytes in a dhvani unit and 88 on its
  own. Filed in both repos under `docs/development/issues/2026-11-08-dh-size-collides-*.md`.

### Upstream — what the dependencies report

naad 2.3.3, goonj 2.3.1, garjan 2.6.3, ghurni 2.7.2, nidhi 2.2.1 and prani 2.1.1 each report
rendered output on valid input unchanged from the versions they replace, svara 3.6.3 likewise
apart from two hostile inputs. naad's own fixes do change `tuning_freq_to_midi` on exact ties,
which now round away from zero as Rust does; dhvani does not call it.

### Verified

- `cyrius deps` → `cyrius build` → `cyrius test` with `/dev/snd` hidden, the way CI runs:
  **65 suites, 1,726 assertions, 0 failed**, with `tests/hw/device.tcyr` taking its SKIP.
  With the sound card visible that suite is 11/11. The seven suites that link
  `dist/dhvani.cyr` pass against the regenerated bundle.
- Benchmarks against 2.3.0 on 6.7.9, interleaved: flat, every path within ±2.4 %. Tables in
  `BENCHMARKS.md`.

## [2.3.0] — cyrius 6.7.9 and its dependency batch

Toolchain `cyrius` 6.6.20 → **6.7.9**, with every dependency moved to the release pinned to
6.7.9. No dhvani source file changed.

### Dependencies

| dep | was | now | pinned by |
|---|---|---|---|
| abaco | 2.4.13 | **2.5.0** | its 6.7.9 tag |
| sakshi | 2.5.7 | **2.5.8** | 6.7.9 stdlib snapshot |
| hisab | 3.3.7 | **3.4.0** | its 6.7.9 tag |
| goonj | 2.0.6 | **2.1.0** | its 6.7.9 tag |
| naad | 2.2.5 | **2.3.0** | its 6.7.9 tag |
| sankoch | 2.8.1 | **2.8.3** | 6.7.9 stdlib snapshot |
| shravan | 2.8.2 | **2.9.0** | its 6.7.9 tag |
| svara | 3.5.6 | **3.6.0** | its 6.7.9 tag |
| nidhi | 2.1.3 | **2.2.0** | its 6.7.9 tag |
| ghurni | 2.6.2 | **2.7.0** | its 6.7.9 tag |
| garjan | 2.5.3 | **2.6.0** | its 6.7.9 tag |
| prani | 2.0.14 | **2.1.0** | its 6.7.9 tag |
| varna | 2.4.3 | **2.5.0** | its 6.7.9 tag |
| shabdakosh | 3.0.8 | **3.1.0** | its 6.7.9 tag |
| shabda | 3.0.6 | **3.1.0** | its 6.7.9 tag |
| patra | 1.15.2 | **1.16.0** | 6.7.9 stdlib snapshot |
| yukti | 2.3.15 | **2.3.16** | 6.7.9 stdlib snapshot |
| vani | 1.2.9 | **1.2.10** | 6.7.9 stdlib snapshot |

Thirteen deps have a tag whose own `cyrius.cyml` pins 6.7.9 and that the batch uses. The
other five also ship in the toolchain's stdlib snapshot, so their tags are set to the
versions 6.7.9's snapshot carries, which are also what the batch's manifests pin. sakshi
2.5.9 / 2.5.10 and yukti 2.3.17 / 2.3.18 pin 6.7.9 too, but neither the snapshot nor any
dep in the batch uses them. Every bundle in `lib/` is byte-identical to its tag's
`dist/<x>.cyr`, and the five to the snapshot's copy.

**Correction to the 2.2.7 note.** It said `cyrius deps` keeps the snapshot's copy for all
five. That holds for sakshi, patra and yukti. sankoch and vani are vendored from the tag, and
a mismatch prints a shadowed-stdlib warning, which is what 2.2.6's vani 1.2.5 and sankoch
2.7.15 did. Keeping all five tags equal to the snapshot is still the rule.

### Audit

- **Removed names.** 51 top-level names and enum members left the bundles, 30 of them from
  hisab, whose 3.4.0 retires 27 public names for `Result`-returning replacements. dhvani
  names none of the 51, and no other bundle still references one without a remaining
  definition.
- **Changed bodies among the names dhvani calls.** On dhvani's targets, three differ. hisab's
  `hvec3_new` now returns 0 on a refused allocation. `fncall1` .. `fncall3` change on the CX
  target only. `_vec_die` changes in a comment only, as does `alloc` in its agnos variant.
- **6.7.x language changes.** `!` became a real operator at 6.7.3 (before that a lone `!`
  was silently dropped, so one in the source would flip meaning), `dyn` and others became
  reserved words, and `*T` / slice reads changed width rules. With strings and comments
  stripped, `src/`, `tests/` and `docs/examples/` have no lone `!`, no `~`, no `>>>`, no
  reserved word as a name, no typed pointers or slices, and no unary minus before an
  operator.
- **Duplicate symbols.** The same 13 warnings as on 6.6.20, none new. The goonj / yukti
  `DH_SIZE` collision is unchanged (2.2.7, *Known*): goonj 2.1.0 still has 88, yukti 2.3.16
  still 24, and it is still open.

### Changed — upstream answers that reach dhvani

- abaco 2.5.0 reports no symbol, result or error code changed, with `tan` now the stdlib's.
- svara 3.6.0 fixes `svara_prosody_f0_at`, which read a contour value of exactly 0.0 as 1.0.
- naad 2.3.0 and nidhi 2.2.0 report byte-identical audio against their previous tags;
  goonj 2.1.0 reports no result moved.

### Changed — lock, lib and dist

- `cyrius.lock` rebuilt from empty: 18 pins, `cyrius deps --verify` 80/80.
- `lib/` re-vendored from the 6.7.9 snapshot.
- `dist/dhvani.cyr` regenerated (version header only). There is still no
  `dist/dhvani.deps`, and distlib still names `is_err` on x86_64-windows only (see 2.2.7).

### Verified

- `cyrius deps` → `cyrius build` → `cyrius test` with `/dev/snd` hidden, the way CI runs:
  **65 suites, 1,726 assertions, 0 failed**, with `tests/hw/device.tcyr` taking its SKIP.
  With the sound card visible that suite is 11/11. The seven suites that link
  `dist/dhvani.cyr` pass against the regenerated bundle.
- Benchmarks against 2.2.7 on 6.6.20, interleaved: flat, every path within ±2.3 %. Tables in
  `BENCHMARKS.md`.

## [2.2.7] — cyrius 6.6.20 and its dependency batch; compressor and limiter time constants

Toolchain `cyrius` 6.6.10 → **6.6.20**, with every dependency moved to the release pinned
to 6.6.20 — hisab included, which leaves the 2.x line.

### Dependencies

| dep | was | now | pinned by |
|---|---|---|---|
| abaco | 2.4.6 | **2.4.13** | its 6.6.20 tag |
| sakshi | 2.5.2 | **2.5.7** | 6.6.20 stdlib snapshot (fold) |
| hisab | 2.11.2 | **3.3.7** | its 6.6.20 tag |
| goonj | 2.0.5 | **2.0.6** | its 6.6.20 tag |
| naad | 2.2.4 | **2.2.5** | its 6.6.20 tag |
| sankoch | 2.7.15 | **2.8.1** | 6.6.20 stdlib snapshot (fold) |
| shravan | 2.8.1 | **2.8.2** | its 6.6.20 tag |
| svara | 3.5.5 | **3.5.6** | its 6.6.20 tag |
| nidhi | 2.1.2 | **2.1.3** | its 6.6.20 tag |
| ghurni | 2.6.1 | **2.6.2** | its 6.6.20 tag |
| garjan | 2.5.2 | **2.5.3** | its 6.6.20 tag |
| prani | 2.0.13 | **2.0.14** | its 6.6.20 tag |
| varna | 2.4.2 | **2.4.3** | its 6.6.20 tag |
| shabdakosh | 3.0.7 | **3.0.8** | its 6.6.20 tag |
| shabda | 3.0.5 | **3.0.6** | its 6.6.20 tag |
| patra | 1.14.2 | **1.15.2** | 6.6.20 stdlib snapshot (fold) |
| yukti | 2.3.11 | **2.3.15** | 6.6.20 stdlib snapshot (fold) |
| vani | 1.2.5 | **1.2.9** | 6.6.20 stdlib snapshot (fold) |

Thirteen deps have a tag whose own `cyrius.cyml` pins exactly 6.6.20 — the batch. The
other five have no 6.6.20 tag because they are stdlib folds: the toolchain snapshot carries
them, and `cyrius deps` keeps the snapshot's copy over a same-named dep. Their tags are set
to the versions 6.6.20's snapshot ships (cyrius CHANGELOG [6.6.19] lists the same commits),
which are also what the batch siblings' manifests pin (garjan, ghurni, prani and hisab pin
sakshi 2.5.7; nidhi and shravan pin sankoch 2.8.1). Through 2.2.6 three of these tags
lagged what `lib/` actually held; now the manifest says what is vendored. Every bundle in
`lib/` is byte-identical to its tag's `dist/<x>.cyr`, and the five folds to the snapshot's.

**hisab 2.11.2 → 3.3.7.** 2.2.5 held hisab at 2.11.2 because naad 2.2.4 used the 2.x
int-returning FFT. naad 2.2.5, goonj 2.0.6, svara 3.5.6 and the rest of the batch all pin
hisab 3.3.7, so the reason is gone. dhvani itself names one hisab symbol, `hvec3_new`, and
its body is unchanged.

**Symbol audit** (the flat-namespace rebind check): 71 top-level names left the bundles.
None is named in `src/`, `tests/` or `docs/examples/` except three that moved into cycc
builtins at 6.6.13 — `f64_le`, `f64_ge`, `f64_trunc`, called across ~25 dhvani files. A
throwaway probe ran the builtins against the retired `lib/math.cyr` bodies on 16 boundary
values (±0, ±0.5, ±3.75, ±inf, ±NaN, the smallest subnormal, both sides of 2^52, the
largest finite): 528 comparisons, **0 differences**, and a mutated reference is caught (35).
(`f64_tan` left hisab for ganita; dhvani mentions it only in a comment in `src/error.cyr` —
its filters call their own `dhvani_tan`.)

### Fixed — compressor and limiter ran a one-sample envelope at any attack/release time

abaco's `time_constant(time_ms, sample_rate)` takes both arguments as f64 bit patterns
(rust-old's abaco takes `sample_rate: u32` and converts it). The compressor and limiter
store the rate as an integer and passed it raw, so 48000 read as a subnormal (~2.4e-319),
the sample count floored to 1, and every attack and release coefficient was `exp(-1)` =
0.368 — whatever `attack_ms` / `release_ms` said. abaco 2.4.9 answers NaN for that input
rather than a plausible coefficient (its upgrade note names these two call sites), so this
bump surfaced it: on the new abaco `compressor.tcyr` failed "above threshold compressed"
and "makeup gain boosts", and `limiter.tcyr` failed "gain reduction applied". Both call
sites now pass `f64_from(sr)`.

The 14 ported tests cannot tell a collapsed envelope from a real one — they passed through
2.2.6. Two regression tests pin the one-pole step in closed form:
`attack_time_constant_uses_sample_rate` (10 ms attack at 48 kHz, 48 frames at 0 dB from
-120 dB → `-120·e^-0.1`) and `release_time_constant_uses_sample_rate` (100 ms release at
48 kHz, 480 silent frames after a 0 dB frame → `-120·(1 − e^-0.1)`). Mutations: the raw
integer back makes both fail (NaN) along with the three above; `f64_from(1)` in its place,
which reproduces 2.2.6's numbers, makes **only** these two fail.

For a consumer: compressor and limiter envelopes now move at the configured speed, as
rust-old's do. Transients get less gain reduction in their first milliseconds than 2.2.6
gave them, and limiter release is audible as a release rather than instant.

### Changed — upstream answers that reach dhvani (each toward rust-old)

- **dB constants.** abaco's `DB_SCALE` (20/ln 10) and `DB_EXP` (ln 10/20) each moved one
  ulp, and both are now the correctly rounded f64 (checked against a 60-digit reference).
  dB results move by an ulp or two.
- **`amplitude_to_db(NaN)` is NaN** (was -inf), which is what rust-old's abaco returns
  (`amplitude <= 0.0` is false for NaN). `dynamics.cyr`'s per-channel peak / RMS / true-peak
  dB of a NaN-poisoned buffer now read NaN instead of reporting silence. The compressor,
  limiter and `analysis` silence check feed it a NaN-ignoring peak, so they do not move.
- **`time_constant`** refuses a sample rate below 1 or non-finite, and a negative or
  non-finite time, with NaN — reachable only through the defect fixed above.
- **`f64_round_half_away`** is exact at 0.49999999999999994 and leaves values ≥ 2^52 alone;
  no dhvani call site reaches either input.

### Changed — lock and lib

- `cyrius.lock` rebuilt from an empty lock. `cyrius deps` — and `--relock` — keep a dep's
  old commit pin next to the new one, so the in-place resolve left 36 pins for 18 deps. The
  rebuilt lock has 18; its file-hash lines are identical to the in-place resolve's, and
  `cyrius deps --verify` passes 80/80.
- `lib/` re-vendored from the 6.6.20 snapshot. `lib/poison.cyr` is new (6.6.18's
  allocator-poisoning seam for `cyrius fuzz --poison`) and unreachable from dhvani.
- `dist/dhvani.cyr` regenerated (version header + the two fixes above). **`dist/dhvani.deps`
  is gone**: 6.6.18's distlib derives a sidecar only from compile-verify, seeded by the
  `lib/` includes the bundled modules keep — dhvani's keep none, and abaco 2.4.13 now opens
  with its own `# Requires` stdlib block, so every leaf the bundle needs arrives through a
  named dep and the verify leaves nothing to list (`sidecar: removed … (no stdlib leaves
  remain)`). The old sidecar's 19 leaves were mostly the `[deps] stdlib` union, `assert` and
  `bench` included, which that release stopped publishing. The seven suites that link
  `dist/dhvani.cyr` (bundle, bundle_synth, bundle_g2p, integration, integration_advanced,
  dsp_reference, proptest — 428 assertions) pass against the regenerated bundle.
- distlib now names one symbol it cannot resolve: `is_err` on **x86_64-windows only**.
  shravan calls the stdlib `is_err`, which the Linux, macOS and agnos syscall layers define
  and `syscalls_windows.cyr` does not. dhvani does not build for Windows (device I/O is
  ALSA); 6.6.18 is simply the first distlib that prints such names.

### Fixed — `tests/hw/device.tcyr` failed CI on 6.6.20 (its SKIP exited before the summary)

The first CI run of this release failed one suite of 65:
`FAIL: tests/hw/device.tcyr (exit 0, but no assert summary on stdout)`. On a box with no
PCM endpoints the test printed its named SKIP and left with `syscall(60, 0)`, before
`assert_summary()`. Cyrius 6.6.11 grades a `.tcyr` that calls `assert_summary(` on its
stdout as well as its exit code: the last `N passed, M failed` line must exist with N ≥ 1 and
M = 0. So the early exit went from PASS to FAIL. Locally it passed, because a box with a
sound card never takes the skip path. That is also why the "Verified" run below said 65/65.

The SKIP is now per group, as in cyrius's own capability-gated tests, and every path reaches
`assert_summary()`:
- `device_list_shape` (every host): enumeration returns a list, empty or not.
- `device_accessors` (every host): `dhvani_device_card` / `_index` / `_direction` /
  `_is_playback` / `_is_capture` read the right fields of a synthetic yukti descriptor (index
  is `AI_DEVICE`, not the subdevice).
- `device_list` (capability-gated): with endpoints, the same n > 0 and per-endpoint
  invariants as before. Without them, a named SKIP, plus the no-endpoint contract only that
  box can check: `dhvani_playback_open_default` and `dhvani_capture_open_default` return the
  null handle.

Reproduced and verified headless by hiding `/dev/snd` in a user+mount namespace
(`unshare -r -m sh -c 'mount -t tmpfs none /dev/snd && cyrius test tests/hw/device.tcyr'`).
Before the fix this printed the same FAIL as CI. Now it gives **10/10 with the SKIP**, and
11/11 with the sound card visible. `CLAUDE.md`'s hardware-test rule now says to never skip by
exiting early, and to run that command before pushing.

### Known — not fixed here

- **`DH_SIZE` collides between goonj and yukti.** goonj's `DhvaniLayout` sets it to 88,
  yukti's `DeviceHealthField` to 24, and yukti comes later in the include order, so every
  dhvani unit compiles `DH_SIZE = 24`. goonj's `generate_dhvani_ir`, which
  `dhvani_acoustics_generate_ir` calls, then allocates 24 bytes and writes the rt60 array
  at offsets 24..88 — a 64-byte heap overrun. goonj 2.0.5 and yukti 2.3.11 carried the same
  pair, so this release neither introduces nor changes it. The fix is a rename upstream;
  tracked in `docs/development/dependency-watch.md`.

### Verified

- `cyrius deps` → `cyrius build` → `cyrius test` (the CI sequence) on 6.6.20, on a box
  with audio hardware: **65 suites, 0 failed** (+2 assertions: the time-constant regression
  tests above). On the new deps before the time-constant fix it was 63/65, the two failures
  being `compressor` and `limiter`. That box takes the hardware path in
  `tests/hw/device.tcyr`, so it could not see the headless failure fixed above. CI (no
  `/dev/snd`) is the run that did: 64/65 before that fix.
- A 2.2.6 checkout on its own pin (6.6.10) printed a shadowed-stdlib warning
  (`vani 1.2.5 (pinned: 1.2.7), sankoch 2.7.15 (pinned: 2.8.0)`); 2.2.7 prints none.
- Benchmarks, same box, a clean 2.2.6 checkout on 6.6.10 against 2.2.7, interleaved: no
  path regressed. `osc_sample` 17.4 → 14.0 ns (−20 %), compressor stereo 1 s 5.40 →
  5.18 ms, limiter 3.58 → 3.47 ms; the rest within ±2–3 %. Tables in `BENCHMARKS.md`.

## [2.2.6] — no committed `path` deps: a local resolve reads the same tags as CI

Toolchain `cyrius` stays **6.6.10**. Every dependency tag is unchanged.

### Fixed — 17 `path = "../<x>"` lines made a local resolve differ from CI

2.2.5 removed hisab's `path` line; the other 17 `[deps.*]` blocks (abaco, sakshi, goonj,
naad, sankoch, shravan, svara, nidhi, ghurni, garjan, prani, varna, shabdakosh, shabda,
patra, yukti, vani) still carried `path = "../<x>"` beside their `tag`. `path` beats
`tag`, so on a machine with sibling checkouts `cyrius deps` read those working trees while
CI read the tags. Comparing each checkout's module against `git show <tag>:<module>`, five
were already past their pin: sakshi (pin 2.5.2, checkout 2.5.5), sankoch (2.7.15 vs
2.8.0), patra (1.14.2 vs 1.15.1), yukti (2.3.11 vs 2.3.14) and vani (1.2.5 vs 1.2.7). The
other twelve matched only until their siblings moved.

All 17 lines are removed, and the manifest note that called `path` "for local dev" now says
a `path` line is never committed. `cyrius.lock` is byte-identical when re-resolved from tags
in a clean copy with an empty dep cache, so the unit CI builds is the one already locked.

### Changed

- `dist/dhvani.cyr` regenerated (version header only); `dist/dhvani.deps` unchanged.
- `docs/development/dependency-watch.md` and `docs/development/state.md` no longer describe
  the deps as `git` + `path` + `tag`.

## [2.2.5] — a local resolve vendors the pinned hisab again; cyrius 6.6.10

Toolchain `cyrius` 6.6.3 → **6.6.10**. Every dependency tag is unchanged; hisab stays at
**2.11.2**.

### Fixed — `path = "../hisab"` vendored hisab 3.x in place of the 2.11.2 pin

`[deps.hisab]` carried `path = "../hisab"`, and `path` wins over `tag`. The hisab
checkout is on the 3.x line (3.2.1), where `num_fft` / `num_ifft` return a `: stack`
Result instead of an int. A local `cyrius deps` therefore put hisab 3.2.1 into `lib/`, and
naad 2.2.4 (written against the 2.x int-returning FFT) stopped compiling:

```
error:lib/naad.cyr:10506/10508/10528:12: a : stack enum returns two values — bind both
sidecar NOT written
```

CI resolves from the tag and never saw it, so the local unit and the CI unit were different
programs. The `path` line is removed, with a comment in `cyrius.cyml` saying why. hisab is
not migrated: naad moving to hisab 3.x is separate work. Verified by resolving with the
remaining sibling paths made absolute: `lib/hisab.cyr` is byte-identical to hisab's
`2.11.2:dist/hisab.cyr` and `cyrius distlib` writes the sidecar. With the path line put
back (`cyrius deps --relock`, since the lock now refuses the 3.x content), `lib/hisab.cyr` is
3.2.1 and `cyrius distlib` fails as above.

### Changed

- `lib/` re-vendored from the 6.6.10 stdlib snapshot and `cyrius.lock` re-locked (tag mode,
  18 deps commit-pinned). Every `[deps.*]` tag is unchanged. Three of those names are also
  stdlib folds, and `cyrius deps` keeps the snapshot's copy over a same-named dep
  (`refusing to overwrite stdlib leaf`), so they move with the toolchain: `lib/sakshi.cyr`
  2.5.5, `lib/patra.cyr` 1.15.1, `lib/yukti.cyr` 2.3.14 (pins 2.5.2 / 1.14.2 / 2.3.11). The
  other 15 bundles are byte-identical to their tags. `lib/alloc_cx.cyr` and `lib/random.cyr`
  are new snapshot files.
- `dist/dhvani.cyr` regenerated (header only). `dist/dhvani.deps` is 19 leaves: 6.6.10's
  `distlib` drops `freelist` / `chrono` / `fs` / `process` and compile-verifies `http` / `net`
  back in.

## [2.2.4] — cyrius 6.6.3, the current sound stack, and device glue on the value form

Toolchain `cyrius` 6.5.41 → **6.6.3**, with every dependency moved to its current release
except hisab.

### Dependencies

| dep | was | now |
|---|---|---|
| abaco | 2.4.5 | **2.4.6** |
| garjan | 2.5.1 | **2.5.2** |
| ghurni | 2.6.0 | **2.6.1** |
| goonj | 2.0.4 | **2.0.5** |
| hisab | 2.11.2 | 2.11.2 (unchanged) |
| naad | 2.2.2 | **2.2.4** |
| nidhi | 2.1.1 | **2.1.2** |
| patra | 1.13.11 | **1.14.2** |
| prani | 2.0.12 | **2.0.13** |
| sakshi | 2.4.12 | **2.5.2** |
| sankoch | 2.7.10 | **2.7.15** |
| shabda | 3.0.4 | **3.0.5** |
| shabdakosh | 3.0.6 | **3.0.7** |
| shravan | 2.8.0 | **2.8.1** |
| svara | 3.5.4 | **3.5.5** |
| vani | 1.2.2 | **1.2.5** |
| varna | 2.4.1 | **2.4.2** |
| yukti | 2.3.8 | **2.3.11** |

**hisab stays at 2.11.2.** naad 2.2.4 and svara 3.5.5 both pin hisab 2.22.1, but both were
rebuilt from their released tags against 2.11.2 and pass — naad 40/40, svara 22/22 — so
dhvani, which holds the stack's versions, keeps 2.11.2.

### Fixed — device glue on the value form

`src/playback.cyr` called vani's device API the pre-6.6.0 way —
`var ores = vani_open_playback(...)`, `is_ok(ores)`, then `payload(ores)`. That was correct
against vani 1.2.2's boxed Results, but vani 1.2.5 returns the value form and `payload()` was
retired at cyrius 6.6.0. Nine test files stopped compiling (`bundle`, `bundle_synth`,
`bundle_g2p`, `integration`, `integration_advanced`, `playback`, `proptest`, `dsp_reference`,
`hw/device`) — all through this one module; `src/main.cyr` never includes it, which is why
the build itself stayed green. The six call sites (`vani_open_playback`, `vani_open_capture`,
`vani_play`, `vani_record`, and `vani_configure` twice) now bind both halves, the same way
vani's own `src/playback.cyr` and `src/capture.cyr` do. `dist/dhvani.cyr` regenerated.

### Changed — the lock now describes what CI builds

dhvani carries 18 `path = "../<sibling>"` overrides. A path override silently wins over
the dep's `tag`, so a local `cyrius deps` reads each sibling's *worktree* — while CI, which
has no siblings, clones the tags. That divergence was live: hisab's worktree is ahead of any
tag, so a local resolve compiled dhvani against unreleased hisab code. `lib/` and
`cyrius.lock` are regenerated here from the tags alone — all 18 deps commit-pinned, where the
previous lock had none.

## [2.2.3] — P-1 hardening sweep + vendored deps promoted to real `[deps]`

### Fixed — P-1

- **S24 device buffers were sized with the packed width, so the kernel read/wrote
  33% past the allocation.** ALSA's `SND_PCM_FORMAT_S24_LE` carries 24 significant
  bits in a **32-bit** word (`vani_bytes_per_sample` returns 4), but every
  vani-facing path sized its buffer with `dh_pcm_bytes(24)` — which is **3**, the
  *packed* layout that matches `rust-old`'s `f32_to_i24_packed`. A 24-bit capture
  therefore allocated `frames*channels*3` and handed it to the kernel, which wrote
  `frames*channels*4`. Introduced `dh_pcm_store_bytes` (the ALSA storage width)
  and split the two concepts: the pure bridge keeps the packed width (Rust parity,
  and `tests/playback.tcyr` pins it), while `dhvani_capture_read_fmt`, the RT
  player and the RT recorder all use the storage width. `dh_pack_le` /
  `dh_unpack_le` gained explicit-width `_w` variants; the unpack masks to
  `bit_depth` bits before the sign fold, so S24's sign padding no longer reads as
  a huge positive sample.
- **`dhvani_playback_write` always emitted S16 regardless of the device's
  negotiated depth.** It called `dhvani_playback_to_s16le` (2 bytes/sample) but
  passed `frames` straight to the kernel, which reads
  `frames*channels*<negotiated width>` — so a device opened via
  `dhvani_playback_open_fmt(..., 24)` or `32` read past the buffer. It now reads
  the depth back off the handle (`vani_format_get` → `vani_format_bit_depth`).
- **Convolution reverb leaked 130,240 bytes per `process` call.** `process_block`
  allocated two `fft_size` accumulators per channel per block. `rust-old` does the
  same and lets scope drop them — but under a **free-less bump allocator** there is
  no drop, so a stereo 44.1 kHz render leaked ~2.8 MB/s until the process died.
  The accumulators are now struct-owned and zeroed in place. The figure is measured,
  not estimated: `tests/convolution.tcyr` asserts `alloc_used()` is unchanged across
  a steady-state call, and reverting the fix makes it report exactly 130240.
- **Convolution aborted the process when a block spanned two `process` calls.**
  `write_pos` carries across calls, so `block_start = frame + to_copy - block_size`
  goes negative and reached `vec_get`, which calls `_vec_die()` → `exit(1)`. Those
  output frames belong to the previous call's buffer and are now skipped —
  reproducing what the oracle does in release mode, where the same `usize`
  expression wraps and fails its `src_idx < len` check.
- **The graph processor allocated a fresh input-gather vec per node per audio
  cycle.** `rust-old` carries an `input_scratch: Vec<AudioBuffer>` field on
  `GraphProcessor` and clears it per node; the port dropped the field. Restored, so
  the RT graph path is 0 bytes/cycle in steady state (asserted in `tests/graph.tcyr`).

- **`dhvani_conv_set_ir` with a longer IR aborted the process.** The per-channel
  frequency delay line is sized to the partition count, and
  `dhvani_conv_ensure_channels` — the only place that sizes it — early-returns
  when the channel count is unchanged. So: process once with a short IR, set a
  longer one, process again, and `process_block` indexed `ch_fdl` past its end
  (`vec_get` → `_vec_die` → `exit(1)`). `set_ir` now invalidates the channel cache
  so the next `process` rebuilds the FDL. Regression-tested; the test aborts with
  `vec: index out of bounds` without the fix.
- **NaN in a sample buffer silently under-reported every running peak.** Cyrius's
  `f64_max` is **asymmetric** on NaN — `f64_max(x, NaN)` → NaN, but
  `f64_max(NaN, x)` → x — so a naive fold first poisons the accumulator and then
  **resets** it to the sample after the NaN. `rust-old` uses `f32::max` /
  `.fold(0.0f32, f32::max)`, which *ignore* NaN. Measured: a buffer of
  `[0.8, NaN, 0.2]` reported a peak of **0.2 instead of 0.8**, so
  `dhvani_dsp_normalize` would over-amplify 4×. The threat model explicitly treats
  incoming samples as untrusted and expects NaN, so this was reachable from a
  public entry point. Added `dh_max_ignore_nan` and applied it to all six
  running-max folds: `simd` (`peak_abs`), `limiter`, `compressor`, `deesser`
  (sidechain peak), `analysis` (spectrum max), `chroma`.

### Fixed — P-2 / P-3

- **`dhvani_vsynth_render_vocal_tract` checked neither svara handle** before using
  them as struct bases (raw `load64`/`store64`, with no vec bounds check behind
  them). Both producers return negative error codes — `svara_glottal_new` →
  `SVARA_ERR_INVALID_PITCH`, `svara_tract_new` → a mapped naad error — so an
  unchecked handle forwarded by a consumer was a wild access. Rust took `&mut`
  references here, which made an error value unrepresentable; the flattened i64
  port has to state the guard. Every sibling bridge already did.
- **`dhvani_detect_tempo` could produce a negative lag.** Rust's float→int
  `as usize` **saturates** (negative → 0), so `min_lag`/`max_lag` could never go
  negative there; Cyrius's `f64_to` truncates, so a negative or NaN BPM reached
  `vec_get` as a negative index and aborted the process. Now clamped, reproducing
  the oracle's saturating cast.

### Changed — dependencies

- **All 16 vendored sibling bundles are now real `[deps]`**, declared in dependency
  order with `git` + `path` + `tag`, replacing the hand-copy-into-`lib/` step.
  Versions are declared and hash-locked in `cyrius.lock` (74 entries) instead of
  living in an uncommitted copy, CI resolves them from git tags, and the whole
  surface is auditable from one file. `cyrius deps` reproduced all 16 bundles
  **byte-identically**, and the `include "lib/<x>.cyr"` lines are unchanged —
  `[deps]` governs vendoring, the includes still govern compile order.
- The two defects that forced hand-vendoring are gone, so the workaround retired:
  transitive ordering is now **declared** (every sibling lists its full closure and
  ships a `.deps` sidecar `cyrius deps` consumes), and the LEXID identifier cap went
  16384 → 65536 (cyrius 6.4.21) with the pool 256 KB → 512 KB (6.4.76), so the
  documented "`bayan` overflows the cap" ceiling is no longer reachable.
- **`sankoch` 2.7.10 declared explicitly.** It arrives transitively under
  shravan/nidhi; left implicit, `cyrius deps` pinned it to a bare commit hash.
  Declaring it makes the closure **100% tag-pinned** (0 commit-pins). dhvani makes
  no `sankoch_*` calls — it DCE-prunes — but it is now auditable.
- `lib/` grows ~5.4 MB → 8.5 MB: promoting to `[deps]` pulls the siblings' full
  declared stdlib closure (bayan, chrono, mmap, slice, sync, thread*, sankoch, …)
  rather than only the leaves the hand-vendoring happened to need. These are
  unreachable from dhvani and DCE-prune; `bayan`'s size is an upstream matter.

### Changed — audit gate

- **`cyrius audit` fmt and lint gates now pass** (they were `FAIL: files need
  reformatting` + 33 warnings). All 58 `src/*.cyr` are canonically formatted, and
  the 33 long-line warnings and 1 untracked deferral are cleared. The line-wrapping
  was verified **token-identical** on 56 of 58 files; the two exceptions are
  `biquad.cyr` and `delay.cyr`, where long nested expressions were given
  intermediate names by hand rather than wrapped.
- Toolchain pin stays **6.5.41** deliberately (6.5.42 is in progress upstream), so
  a `toolchain drift` warning on 6.5.42 boxes is expected and benign.

Full suite **65 suites / 1,712 assertions green**; `cyrius audit` fmt+lint clean.
Every alloc-free and NaN assertion added here is **mutation-proven** — reverting
the fix makes the test fail with the exact wrong value (130240 leaked bytes;
peak 0.2 instead of 0.8).

## [2.2.2] — toolchain 6.5.41 + full dependency sweep

### Fixed

- **Rounding parity break (`f64_round` → `f64_round_half_away`)** — abaco 2.4.x
  **deleted** `f64_round`, renaming it to `f64_round_half_away`. dhvani's three
  call sites kept compiling because the bare name silently rebound to the **cycc
  builtin `f64_round`**, which rounds **ties-to-even** where abaco's (and Rust's)
  rounds **half away from zero**. Measured divergence: `0.5 → 0` (was 1),
  `2.5 → 2` (was 3), `4.5 → 4` (was 5). All three oracle sites use Rust
  `f32::round()` (half-away), so this was a silent parity regression against
  `rust-old/`:
  - `src/reverb.cyr:46` — comb/allpass delay length
    (`rust-old/src/dsp/reverb.rs:160`); ties are reachable at 22050 Hz, where
    `base * 0.5` lands on an exact `.5` for every odd `base`.
  - `src/dither.cyr:65` — quantization step
    (`rust-old/src/buffer/dither.rs:58`).
  - `src/chroma.cyr:83` — semitone → pitch-class
    (`rust-old/src/analysis/chroma.rs:72`); an exact `.5` is a quarter-tone.

  All three now call `f64_round_half_away` explicitly. The oracle has exactly
  three `.round()` calls and dhvani exactly three `f64_round` calls — a 1:1 map.

- **`tests/hw/device.tcyr` no longer breaks CI.** As of 6.5.x `cyrius test`
  auto-discovery **recurses into `tests/` subdirectories**, so the bare
  `cyrius test` CI runs now pick up the hardware suite that the old top-level-only
  discovery excluded (verified: 65 suites with `tests/hw/`, 64 without). The test
  now **gates itself at runtime** — when enumeration returns no PCM endpoints it
  prints a named SKIP and exits 0, so a headless runner stays green while a box
  with a sound card still gets the full `n > 0` assertion. Mutation-proven in both
  directions. The gate is deliberately a runtime check on the enumeration result,
  not a compile-time `#ifdef`/CI flag, matching the toolchain's own idiom for
  capability-gated tests (cyrius 6.5.27).

### Changed

- **Toolchain pin `6.4.12` → `6.5.41`** (`cyrius.cyml [package].cyrius`) — ~120
  releases. No source change was required to compile. The one broad-reach codegen
  change is **6.4.56 SESTYPE normalization**, which retypes `f64_lt(..)`-style
  builtin results as i64-boolean; dhvani uses the `if (f64_gt(x, y) == 1)` idiom
  at 40+ DSP sites, so every one of those comparisons changed emitted code.
  Re-benched to prove it cost nothing — see `BENCHMARKS.md`.
- **All 17 vendored bundles re-vendored** to current releases:

  | bundle | from | to | | bundle | from | to |
  |--------|------|----|-|--------|------|----|
  | abaco | 2.3.2 | **2.4.5** | | shabda | 3.0.1 | **3.0.4** |
  | naad | 2.1.1 | **2.2.2** | | shabdakosh | 3.0.2 | **3.0.6** |
  | svara | 3.1.0 | **3.5.4** | | varna | 2.0.0 | **2.4.1** |
  | prani | 2.0.1 | **2.0.12** | | hisab | 2.6.8 | **2.11.2** |
  | nidhi | 2.0.0 | **2.1.1** | | shravan | 2.6.7 | **2.8.0** |
  | garjan | 2.0.0 | **2.5.1** | | sakshi | 2.4.4 | **2.4.12** |
  | ghurni | 2.0.0 | **2.6.0** | | vani | 1.0.0 | **1.2.2** |
  | goonj | 2.0.0 | **2.0.4** | | yukti | 2.2.8 | **2.3.8** |
  | | | | | patra | 1.12.8 | **1.13.11** |

- **`FILTER_*` → `NAAD_FILTER_*` (naad 2.2.0) forced a coordinated bump.** naad's
  biquad filter-type constants were renamed, and garjan / ghurni / prani / svara
  all absorbed the rename upstream. naad, svara, prani, ghurni and garjan therefore
  had to move **together** — bumping any one alone leaves undefined constants. The
  already-published dists are all naad-2.2-ready, so no shim was needed. The bump
  also clears a latent duplicate-symbol hazard in `tests/sampler.tcyr`, which
  includes both `lib/naad.cyr` and `lib/nidhi.cyr` — both previously defined
  `FILTER_LOWPASS..NOTCH` at identical values.
- **stdlib gained `unicode`** (`cyrius.cyml [deps].stdlib`) — shabda 3.0.2's
  Unicode rewrite routes `is_alphabetic` / `to_lowercase` / `is_whitespace`
  through real Unicode tables (`unicode_category`, `unicode_to_lower`,
  `GC_LU`/`GC_LO`/`GC_NL`) instead of ASCII-only checks. It vendors as a
  **directory** (`lib/unicode/`, 7 files), unlike every other flat `lib/*.cyr`.
  `hashmap` is consequently no longer "the sole g2p addition"; the manifest
  comment was corrected.
- **`[deps.abaco] tag` `2.3.2` → `2.4.5`** — the tag had drifted out of sync with
  the vendored bundle. Because `path = "../abaco"` wins for local dev, `cyrius
  deps` had already resolved 2.4.5 into `lib/` while CI would still have fetched
  the 2.3.2 tag — the skew that hid the `f64_round` break above.
- **stdlib re-synced to the 6.5.41 snapshot** (19 files) plus the new
  `lib/hashseed.cyr` leaf (per-process hash seed shared by the hashmap variants).
  6.4.63's `./lib/ shadows version-pinned …` warning — which named sakshi / yukti
  / patra / vani skew on every invocation — is now silent.
- **`tests/playback.tcyr` include chain gained `lib/patra.cyr`** ahead of yukti:
  yukti 2.3.8 rewrote `_audio_load_drivers` to read `/proc/asound` via patra's
  `read_procfs_text` instead of raw `sys_open`/`sys_read`, newly externalizing
  `patra_result_get_str_len`.
- **`tests/sampler.tcyr` binds `n_engine_note_on`'s result** at three sites —
  nidhi 2.1.1 marked it `#must_use`.
- **`dist/dhvani.cyr` rebuilt** at 2.2.2 (9,538 lines), now emitted alongside a
  `dist/dhvani.deps` stdlib sidecar (`cyrius distlib` generates it; `cyrius deps`
  consumes it).
- `.gitignore` now excludes `lib/*.cyr.f` / `lib/*.cyr.syms`, the per-dep
  resolution caches `cyrius deps` writes next to each vendored bundle.

### Notable upstream behavior changes (no dhvani code change)

- **vani 1.2.x removed the per-call `alloc()`** in `vani_play_from_ring` /
  `vani_record_to_ring`, caching scratch on the device handle instead. On a
  free-less bump allocator that per-call allocation was an unbounded leak across a
  long render, so this directly hardens dhvani's RT ring path.
- **varna 2.4.1 made the pre-built phoneme inventories shared singletons**
  (build-once). Previously every `dhvani_g2p_text_to_phonemes` / `dhvani_g2p_speak`
  call rebuilt the 47-entry English inventory plus phonotactics — also an
  unbounded bump-allocator leak. Treat the returned inventories as read-only;
  `phoneme_clone` gives a mutable copy.
- **nidhi 2.1.1's render path is allocation-free**, and **svara 3.5.4** closes a
  crash for `sample_rate <= 1200 Hz` in the creature/vocal path (`tests/creature.tcyr`
  only ever passes 44100, which is why the suite never saw it).
- **shabda 3.0.2+** fixed a heap over-read in `_shabda_decode_chars` (UTF-8
  continuation bytes past the NUL terminator) and stopped `shabda_select_phonemes`
  terminating the host process on an empty pronunciation vector. SSML nesting is
  now capped at `SHABDA_SSML_MAX_DEPTH = 256` — a parse error where `rust-old`
  would SIGSEGV, and an intentional divergence from the oracle.
- **naad 2.2.2 / garjan 2.4.0 / ghurni 2.5.0** now range-check constructor
  arguments and return `*_ERR_INVALID_PARAMETER` instead of falling through to a
  last-enum default.

Full suite **65 suites / 1,695 assertions green** on 6.5.41 (1,692 at 2.2.1; the
+3 is `tests/hw/device.tcyr`, now discovered by the recursive runner). Hot paths
re-benched with no regression.

## [2.2.1] — toolchain 6.4.12 + svara 3.1.0 refresh (in progress)

### Changed

- **Toolchain pin `6.4.11` → `6.4.12`** (`cyrius.cyml [package].cyrius`) — current
  release; aligns dhvani with the shabda/shabdakosh/svara chain on one toolchain.
- **svara `3.0.1` → `3.1.0`** (re-vendored) — control-rate glide synthesis: diphthong
  formant coefficients recompute at a 64-sample control rate instead of per-sample
  (~5.8× faster diphthong synth), perceptually identical. Pure drop-in for dhvani
  (identical 246-symbol surface); voice_synth / creature / synthesis / g2p unchanged.
- **shabda `3.0.0` → `3.0.1`** (re-vendored) — dep/toolchain pin refresh (no shabda
  API change): picks up svara 3.1.0 + shabdakosh 3.0.2 end to end, so `dhvani_g2p_speak`
  of a diphthong word gets svara's faster render.
- **shabdakosh `3.0.1` → `3.0.2`** (re-vendored) — dictionary re-pinned to svara 3.1.0,
  keeping the vendored g2p chain consistent with what shabda 3.0.1 ships.

Full suite (64 suites / 1692 assertions) green on 6.4.12; drop-in surfaces confirmed
(zero public symbols removed across svara / shabda / shabdakosh).

## [2.2.0] — g2p (grapheme-to-phoneme) + toolchain/dep refresh (in progress)

### Added

- **`g2p` feature** (`src/g2p.cyr`) — grapheme-to-phoneme: text → phoneme
  sequences → speech, over the newly-ported **shabda 3.0.0**. Two bridges:
  `dhvani_g2p_text_to_phonemes(engine, text)` (→ vec of svara `PhonemeEvent`
  handles, or null on invalid input) and `dhvani_g2p_speak(engine, text, voice,
  sample_rate)` (→ mono `AudioBuffer`, G2P + voice synthesis in one call). The
  rest of the Rust `g2p` module was `pub use shabda::*` / `pub use
  svara::sequence::*` re-exports — no-ops in Cyrius's flat namespace, where a
  consumer calls the bare `shabda_*` / `svara_*` symbols directly. This unblocks
  the last dep-blocked module from the 2.0.0 port audit (only `bhava-voice`
  remains, on bhava). Parity: `tests/g2p.tcyr` (the 14 oracle `#[test]` blocks,
  one-for-one) + `tests/bundle_g2p.tcyr` (dist externalization).
- **shabda 3.0.0 + subtree vendored** — `lib/shabda.cyr` (G2P engine, rules,
  normalize, syllabify, prosody, SSML subset, heteronyms), plus its deps
  `lib/shabdakosh.cyr` (3.0.1, pronunciation dictionary) and `lib/varna.cyr`
  (2.0.0, phoneme inventories). Included in dependency order after the naad/svara
  chain and **externalized** from `dist/dhvani.cyr` like every Wave F sibling
  (unused refs DCE-prune for non-g2p consumers). Added one stdlib leaf, `hashmap`
  (the dictionary `map_*`); `mmap`/`bayan` stay out (unreachable — DCE-prune).

### Changed

- **Toolchain pin `6.4.3` → `6.4.11`** (`cyrius.cyml [package].cyrius`). The full
  suite (64 suites / 1692 assertions) is green on 6.4.11.
- **hisab `2.6.7` → `2.6.8`** (re-vendored) — upstream "collision hardening for
  co-compilation": the float-render scratch moved off an enum-sized stack array,
  and hisab's bare `ERR_*` error constants are now namespaced `HSB_ERR_*` (values
  unchanged). Both changes are transparent to dhvani (dhvani/goonj/naad keep their
  own `ERR_NONE == 0`; hisab simply exits that harmless collision).
- **vani `0.9.9` → `1.0.0`** (re-vendored) — vani's first stable release; a
  drop-in for `src/playback.cyr` (vani 1.0.0 certifies the full 106-symbol
  `vani_*` surface against dhvani 2.1.2's playback path). No consumer-facing
  breaking changes.

## [2.1.2] — capture ring path (in progress)

### Added

- **Lock-free, alloc-free ring capture** (`src/playback.cyr`) — the recorder
  mirror of the 2.1.1 player: `dhvani_recorder_new` / `dhvani_recorder_new_fmt` /
  `dhvani_recorder_fill` (device → ring via `vani_record_to_ring`) /
  `dhvani_recorder_read` (ring → decoded `AudioBuffer` at the recorder's bit
  depth) / `dhvani_recorder_ring`. Reusable scratch, no per-block allocation on
  the fill side; multi-format (S16/S24/S32). Unit-tested hardware-free (fill the
  ring with known PCM → read back → decoded samples match).

- **Device enumeration** (`src/device.cyr`) — `dhvani_devices_list` + descriptor
  accessors (`dhvani_device_card`/`_index`/`_direction`/`_name`/`_is_playback`/
  `_is_capture`) + default-device open (`dhvani_playback_open_default[_fmt]` /
  `dhvani_capture_open_default[_fmt]`: enumerate → open the first match). Wraps
  yukti's PCM discovery (udevadm subprocess + sysfs), which pulls yukti's
  `freelist`/`process`/`fs`/`patra` deps (vendored) — so it's a separate module,
  NOT in the core dist (it references yukti direction consts + the heavier stack;
  the bundle stays device-agnostic). Tested against real endpoints via
  `tests/hw/device.tcyr` — a **hardware test excluded from CI** (bare `cyrius test`
  only discovers top-level `tests/*.tcyr`; `tests/hw/` runs locally by explicit path).

## [2.1.1] — real-time playback path

### Added

- **Lock-free, alloc-free ring playback** (`src/playback.cyr`) —
  `dhvani_player_new` / `dhvani_player_push` / `dhvani_player_ring` /
  `dhvani_player_drain`. A player owns a vani ring plus a reusable scratch PCM
  buffer, so pushing a block converts into scratch and copies into the ring with
  **zero per-block allocation** (what the free-less bump allocator requires of an
  RT hot path); the RT loop pushes producer blocks and drains to the device via
  `vani_play_from_ring`. Unit-tested hardware-free (push → ring read-back matches
  the one-shot `to_s16le` bytes).
- **Multi-format PCM (S16 / S24 / S32 little-endian)** — generic alloc-free
  `dh_pack_le` / `dh_unpack_le` (+ `dh_pcm_bytes`/`dh_pcm_scale`) power new
  format-aware `dhvani_playback_to_pcm` / `dhvani_capture_from_pcm` and `_fmt`
  variants of the device open, capture read, and ring player
  (`dhvani_player_new_fmt`). The 2.1.0 S16 fns stay as thin wrappers (unchanged
  API). Byte-packing + round-trip unit-tested at all three depths.

## [2.1.0] — vani device I/O

Adds real-hardware audio I/O by bridging dhvani to **vani** — dh(vani)'s ALSA
sibling: raw `/dev/snd` PCM playback/capture via ioctls, no libasound, no FFI.
2.0.0 shipped headless (processing only); 2.1.0 gives the engine a device sink/
source without the platform-blocked PipeWire path.

### Added

- **`playback` module** (`src/playback.cyr`) — bridges the f64 `AudioBuffer` to
  vani's interleaved S16_LE PCM:
  - `dhvani_playback_to_s16le` / `dhvani_capture_from_s16le` — hardware-free format
    bridges (f64 interleaved ↔ little-endian i16 bytes), unit-tested (byte packing
    + round-trip within i16 quantization).
  - `dhvani_playback_open`/`_write`/`_close` + `dhvani_capture_open`/`_read` —
    device glue over vani (open → configure S16_LE → start → play/record); needs
    `/dev/snd`, validated on hardware.
  - Bundled into `dist/dhvani.cyr`, externalizing vani (+ its `yukti`/`sakshi`
    deps) and referencing it through functions only, so it DCE-prunes for consumers
    that don't link vani — the core bundle stays device-agnostic.

### Changed

- **Dependencies**: **vani** (ALSA I/O) + **yukti** (device descriptors) vendored
  into `lib/`; a consumer wanting device I/O links `yukti → sakshi → vani` ahead of
  dhvani. No collisions with dhvani/abaco.

## [2.0.0] — Cyrius port — 2026-07-05

Complete rewrite from Rust to **Cyrius**. dhvani's Rust line shipped through
1.1.0; the language port is a major break, so it lands as 2.0.0. The
23,695-line Rust source (64 modules, ~660 tests) is frozen at `rust-old/` as the
parity oracle — every Cyrius module cross-checked against it function-for-function.
**54 of 64 modules ported** (the remainder dependency- or platform-blocked, below);
**1625 parity assertions across 61 test suites, all green.** Per-module ledger in
[`docs/development/port-audit.md`](docs/development/port-audit.md); wave sequencing
in [`docs/development/roadmap.md`](docs/development/roadmap.md); throughput vs the
Rust oracle in [`docs/benchmarks-rust-v-cyrius.md`](docs/benchmarks-rust-v-cyrius.md).

### Added

- **The full portable engine, in Cyrius** — core (buffer/convert/resample/dither/
  ops), the DSP surface (oscillator/biquad/svf/eq/compressor/limiter/delay/reverb/
  deesser/graphic_eq/pan/lfo/envelope/automation/…), analysis (fft/stft/chroma/key/
  onset/beat/loudness/dynamics/convolution/noise_reduction/waveform/zcr), MIDI
  (v1/v2/voice/routing/translate), the RT-safe processing `graph` + `meter`,
  `capture`/`record`, and the feature-gated synthesis stack (synthesis/sampler/
  voice_synth/creature/environment/mechanical/acoustics) wrapping the ported siblings.
- **`dist/dhvani.cyr`** — the consumer distlib bundle (`cyrius distlib`): dhvani's
  own modules in dependency order, externalizing abaco + the synthesis siblings so
  the shipped surface stays auditable (consumers link siblings per feature).
- **Benchmarks** — `tests/hotpath.bcyr`, `tests/bench_compare.bcyr`, `BENCHMARKS.md`,
  and a Rust-vs-Cyrius comparison: scalar-f64 runs 6–250× the Rust f32-SIMD depending
  on vectorizability (per-sample DSP ~6×; flat SIMD reductions worst).

### Changed

- **Language**: Rust → Cyrius (`.cyr`). Toolchain pinned via `cyrius.cyml` (6.4.3).
  Build `cyrius build src/main.cyr build/dhvani`; test `cyrius test tests/<mod>.tcyr`.
- **f32 → f64** throughout (the audio-stack math is f64-only); **enums → integer
  codes**, **`Result`/`Option` → sentinel/error-code returns**, **closures + generic
  traits → fn-ptr**, **tuples → out-params**. No serde, no unwinding/panic.
- **Math**: kept **abaco** (2.3.2) for dhvani's DSP helpers — the numerical
  dsp-reference port caught and fixed abaco's dB constants (a wrong `ln(10)`)
  upstream. The synthesis siblings (naad 2.1.1, svara 3.0.1, prani, nidhi, garjan,
  ghurni, goonj + sakshi/hisab/shravan) are vendored and included in dependency
  order rather than wired as `[deps]`. `serde`/`thiserror`/`tracing`/`criterion`/
  `rayon`/`proptest` dropped.

### Removed / deferred

- **serde surface** + all serde round-trip tests (no serde in Cyrius).
- **SIMD acceleration** (`simd/x86`, `simd/aarch64`) — raw SSE2/AVX2/NEON
  intrinsics have no Cyrius equivalent; only the scalar kernels port (accepted
  throughput regression until Cyrius has a SIMD story).
- **C-ABI FFI** (`ffi`) — deferred; consumers are Cyrius-native.
- **PipeWire capture** (`capture/pw`) — platform FFI deferred behind the
  `pipewire` gate; `capture/{mod,record}` port.

### Blocked (dependency not yet ported to Cyrius)

- **`g2p`** feature — blocked on **shabda** (still Rust).
- **`bhava-voice`** feature (`voice_synth/bhava_bridge`) — blocked on **bhava**
  (still Rust). All other deps are ported.

## [1.1.0] — 2026-04-01

### Changed

#### Dependencies — BREAKING (minor)
- **svara** upgraded from 1.x to 2.0.0 — voice synthesis engine gains LOD, object pooling, batch rendering, trajectory planning, nasalization, vocal effort, tonal language support
- **shabda** upgraded from 1.x to 2.0.0 — G2P engine gains SSML parsing, heteronym disambiguation, conversion options, timing profiles
- **bhava** 2.0.0 added as optional dependency (feature: `bhava-voice`) — personality/mood to voice parameter mapping

### Added

#### Bhava Voice Bridge (feature: `bhava-voice`)
- **`voice_from_personality()`** — derive voice baseline from personality traits (warmth → breathiness, confidence → f0 range, empathy → vibrato, patience → vibrato rate, formality → pressed phonation)
- **`prosody_from_mood()`** — generate f0 contour, duration, and amplitude from emotional state (joy/arousal → pitch, arousal → tempo, frustration → contour jaggedness)
- **`effort_from_mood()`** — map arousal/dominance/frustration to vocal effort level (whisper → shout)
- **`apply_mood_to_voice()`** — real-time voice coloring from current mood (per-utterance)
- **`apply_stress_to_voice()`** — chronic stress degrades voice quality (jitter, shimmer, raised f0, narrowed range)
- **`quality_from_energy()`** — energy/performance → synthesis LOD (full/reduced/minimal)
- **`intonation_from_mood()`** — mood → intonation pattern selection (exclamatory, interrogative, continuation, declarative)

#### Voice Synthesis Bridge (feature: `voice`)
- **`VocalEffort`**, **`EffortParams`** — coordinated vocal effort levels (whisper → soft → normal → loud → shout) with physically-modeled parameter sets
- **`Quality`** — LOD control for multi-voice rendering (full/reduced/minimal pipeline complexity)
- **`Tone`** — lexical tone support for tonal languages (9 variants: Mandarin tones 1–5, Thai/Vietnamese/African patterns) with f0 contour generation
- **`Nasalization`**, **`detect_nasalization()`** — anticipatory nasalization detection and synthesis across phoneme sequences
- **`synthesize_phoneme_nasalized()`** — single-phoneme synthesis with nasal coupling
- **`VoiceOnsetTime`** — VOT parameters for plosive consonants (Lisker & Abramson model)
- **`SynthesisContext`** — reusable synthesis context for zero-allocation per-phoneme rendering
- **`phoneme_spectral_tilt()`**, **`height_adjusted_amplitudes()`** — phoneme-level spectral analysis functions
- **`SynthesisPool`** — pre-allocated object pool for zero-allocation batch phoneme rendering with diagnostic counters and pre-warmed buffer capacity
- **`BatchRenderer`**, **`RenderProgress`**, **`RenderOutput`** — non-real-time batch rendering with per-phoneme progress callbacks
- **`TrajectoryPlanner`**, **`FormantKeypoint`** — Catmull-Rom spline formant trajectory planning across multi-phoneme windows with coarticulation resistance and speaking rate adjustment (Lindblom undershoot)

#### G2P Bridge (feature: `g2p`)
- **`ConvertOptions`** — G2P conversion options: emphasis detection, speaking rate (WPM), timing profiles
- **`TimingProfile`** — independent scaling of vowel, consonant, and pause durations
- **`heteronym` module** — context-based heteronym disambiguation for 20 English heteronyms (read, lead, live, wind, etc.) with preceding-word trigger rules
- **`ssml` module** — SSML 1.1 subset parser (`<break>`, `<emphasis>`, `<prosody>`, `<phoneme>`, `<speak>`) with `no_std + alloc` compatibility

#### Tests
- 20 new voice synthesis tests: vocal effort, LOD quality, tone contours, nasalization detection, spectral tilt, height-adjusted amplitudes, VOT, synthesis context, nasalized phoneme synthesis, synthesis pool (render, capacity, batch), batch renderer (render, progress), trajectory planner (basic, speaking rate, keypoints)
- 12 new G2P tests: convert options builder, timing profile, heteronym lookup/select/trigger/miss, SSML parse (plain text, break, emphasis, prosody, speaking rate WPM)
- 625 unit + 22 doc-tests pass

#### Benchmarks
- **`benches/voice.rs`** (8 benchmarks): render_phoneme, render_sequence, synthesis_pool_render, synthesis_pool_batch, batch_renderer, trajectory_plan, trajectory_formants_at, detect_nasalization, glottal_vocal_tract
- **`benches/g2p.rs`** (6 benchmarks): g2p_hello_world, g2p_sentence, speak, heteronym_lookup/select_variant, ssml_parse (plain/break/complex)

### Fixed
- Doc version strings: `0.22` → `1` in 8 module doc comments (voice_synth, g2p, synthesis, acoustics, creature, environment, mechanical, sampler)
- Supply chain audits updated for all 16 bumped dependencies (svara 2.0.0, shabda 2.0.0, shabdakosh 2.0.0, garjan 1.1.0, hisab 1.4.0, winnow 1.0.1, + transitive bumps)
- `dependency-watch.md` updated with current svara/shabda versions

## [1.0.0] — 2026-03-29

### Changed — BREAKING

#### API Hardening
- `Compressor::set_params()`, `EnvelopeLimiter::set_params()`, `DeEsser::set_params()`, `Envelope::set_params()`, `Reverb::set_params()` now return `Result` — parameters are validated on update (previously bypassed constructor checks)
- `#[non_exhaustive]` added to all public parameter structs (`CompressorParams`, `LimiterParams`, `DeEsserParams`, `ReverbParams`, `AdsrParams`, `ModulatedDelayParams`, `EqBandConfig`, `GainSmootherParams`, `GraphicEqSettings`) and several data structs (`DynamicsAnalysis`, `Spectrogram`, `R128Loudness`, `OnsetResult`, `WaveformData`, `NoteEvent`, `ControlChange`, `MidiClip`, `CcMapping`, `Connection`, `CaptureConfig`, `OutputConfig`, `AudioDevice`)
- `#[non_exhaustive]` added to `EnvelopeState`, `VoiceState`, `CrossfadeType`, `FadeCurve` enums
- `AudioBuffer::from_interleaved()` now rejects sample counts not divisible by channel count (returns `LengthMismatch`)
- Builder constructors added: `CompressorParams::new().with_threshold().with_ratio()...`, `ReverbParams::new().with_room_size()...`, `LimiterParams::new().with_ceiling()...`, `EqBandConfig::new()`
- `NoteEvent::new()` and `ControlChange::new()` constructors added

#### API Encapsulation — v1.0 Freeze
- `DynamicsAnalysis` fields now private — use `peak()`, `peak_db()`, `true_peak()`, `true_peak_db()`, `rms()`, `rms_db()`, `crest_factor_db()`, `lufs()`, `dynamic_range_db()`, `frame_count()`, `channel_count()` accessors
- `R128Loudness` fields now private — use `integrated_lufs()`, `range_lu()`, `short_term_lufs()`, `momentary_lufs()` accessors
- `OnsetResult` fields now private — use `positions()`, `strengths()`, `count()` accessors
- `NoteEvent` fields now private — use `position()`, `duration()`, `note()`, `velocity()`, `channel()` accessors
- `ControlChange` fields now private — use `position()`, `controller()`, `value()`, `channel()` accessors
- `MidiClip` fields now private — use `name()`, `notes()`, `control_changes()`, `timeline_pos()`, `duration()` accessors
- `Connection` fields now private — use `from()`, `to()` accessors
- `NodeId` inner field now private — use `value()` accessor
- `LevelMeter` fields now private — use `peak()`, `rms()`, `lufs()` accessors (plus existing `peak_db()`, `rms_db()`, `peak_hold()`)

### Fixed

#### Correctness
- **SVF Peak/Shelf modes** — Peak mode now correctly boosts/cuts the bandpass component around cutoff (`input + (A²-1) * BP`) with modified `k = 1/(Q*A)` per Cytomic spec (was computing `HP * A²`, a scaled high-pass). Shelf modes: removed dead `* 0.0` terms; formulas were correct underneath
- **R128 loudness** — integrated, ungated, and short-term LUFS now averaged in linear power domain per EBU R128 spec (was incorrectly averaging in dB domain)
- **True peak detection** — upgraded from linear interpolation (which always equaled sample peak) to 4-point cubic Hermite interpolation for proper inter-sample peak detection
- **`AudioClock::set_tempo()`** — now clamps negative and NaN values to 0 (was storing invalid values)
- **`Lfo::set_rate()`** — now clamps negative values to 0 (was allowing negative phase drift)
- **`GainSmoother::new()`** — now clamps attack/release to 0.0–1.0 (was accepting any value)
- **FFI `nada_buffer_silence()`** — now returns null for `channels == 0` or `sample_rate == 0`
- **Oscillator triangle waveform** — now uses PolyBLEP-integrated leaky integrator for proper anti-aliasing (was using naive formula despite docs claiming PolyBLEP)
- **STFT `hop_size.max(1)`** dead code removed (error check already handled `hop_size == 0`)
- **`resample_linear()`** — early return for empty buffers and upper bound validation on target_rate

#### Performance
- **Graph processor** — output buffers reused across cycles (was allocating fresh `AudioBuffer::silence` per node per cycle)
- **STFT** — scratch `real`/`imag` buffers allocated once and reused across frames (was allocating per frame)
- **Noise reduction** — same scratch buffer reuse optimization
- **R128 K-weighting** — filters samples directly instead of cloning the entire `AudioBuffer` (avoids duplicating metadata + allocation overhead)
- **LevelMeter peak hold** — decay now scales by frame count (`powi(frames)`) for buffer-size-independent rate

### Added

#### Annotations
- `#[must_use]` on all public structs and pure functions across the crate (~50+ types), including `BiquadFilter::process_sample()`, `SvfFilter::process_sample()`
- `#[inline]` on hot-path functions: all DSP `process()` methods (BiquadFilter, Compressor, DeEsser, DelayLine, ModulatedDelay, EnvelopeLimiter, ParametricEq, GraphicEq, Reverb), `BiquadState::process`, `BiquadFilter::process_sample`, `Oscillator::sample`, `Envelope::tick`, `Lfo::tick`, `StereoPanner::process`, `GainSmoother::smooth`, SIMD dispatch functions, clock accessors, MIDI translate functions, meter store/load
- `AudioBuffer::silence()` now debug-asserts `channels > 0` and `sample_rate > 0`
- `// SAFETY:` comments on all unsafe blocks in NEON biquad_stereo (aarch64.rs)

#### Tracing
- `tracing::debug!` on all DSP effect constructors: BiquadFilter, SvfFilter, DelayLine, ModulatedDelay, StereoPanner, GainSmoother, GraphicEq, NoiseReducer (plus existing Compressor, Limiter, DeEsser, ParametricEq, Reverb)
- `tracing::debug!` on all analysis entry points (measure_r128, analyze_dynamics, stft, chromagram, detect_onsets)
- `tracing::warn!` on all error paths in conversion functions and FFI null returns
- `tracing::debug!` on noise_reduce, resample_sinc, Graph::compile

#### DSP
- **`ConvolutionReverb`** — FFT-based partitioned overlap-add convolution reverb engine. Works with any `&[f32]` impulse response. Supports mono/stereo, configurable block size, dry/wet mix, IR hot-swap
- **`NoiseReducer`** — stateful spectral noise reducer that reuses Hann window, FFT scratch, and magnitude buffers across calls (avoids 3 large allocations per call). `noise_reduce()` still available as convenience wrapper

#### Acoustics Integration (feature: `acoustics`)
- **`acoustics` module** — bridges [`goonj`](https://crates.io/crates/goonj) 1.1.1 acoustic simulation into dhvani's processing pipeline
- `convolution_from_ir()` / `convolution_from_dhvani_ir()` — create `ConvolutionReverb` from goonj impulse responses
- `convolve_multiband()` — frequency-dependent reverb from `MultibandIr` (8 octave bands)
- `process_fdn()` — FDN late reverb processing into `AudioBuffer` with mono-sum input
- `decode_bformat_stereo()` — decode 1st-order Ambisonics B-Format IR to stereo (W+Y / W-Y cardioid)
- `export_ir_wav()` — export IR as 16-bit PCM WAV
- `generate_ir()` — convenience wrapper for `generate_dhvani_ir` using `(f32, f32, f32)` tuples (no hisab dep needed)
- `acoustics::presets` — 6 curated room presets: studio, rehearsal room, concert hall, bathroom, cathedral, outdoor
- Re-exports: `AcousticRoom`, `AcousticMaterial`, `ImpulseResponse`, `MultibandIr`, `DhvaniIr`, `Fdn`, `FdnConfig`, `BFormatIr`, `HoaIr`, room acoustics analysis functions

#### Documentation
- Redundant explicit rustdoc link targets fixed in lib.rs

#### Synthesis Integration (feature: `synthesis`)
- **`synthesis` module** — re-exports from [`naad`](https://crates.io/crates/naad) 1.0.0: subtractive, FM, additive, wavetable, granular, physical modeling, drum, vocoder synthesis engines
- `render_to_buffer()` and `render_stereo_to_buffer()` — bridge functions from sample-based synthesis to dhvani `AudioBuffer`
- All naad core primitives available: oscillators, SVF/biquad filters, ADSR/multi-stage envelopes, LFO, noise generators, mod matrix, voice manager, parameter smoothing, tuning, panning, effects (chorus, flanger, phaser, distortion)

#### Voice Synthesis Integration (feature: `voice`)
- **`voice_synth` module** — re-exports from [`svara`](https://crates.io/crates/svara) 1.0.0: glottal source (Rosenberg/LF models), formant filtering, vocal tract modeling, phoneme inventory (~50 IPA phonemes), prosody contours, phoneme sequencing with coarticulation
- `render_sequence()` — render a `PhonemeSequence` to `AudioBuffer`
- `render_phoneme()` — render a single `Phoneme` to `AudioBuffer`
- `render_vocal_tract()` — low-level glottal source + vocal tract rendering
- Voice profiles: male, female, child with breathiness, vibrato, jitter, shimmer control

#### Tests
- 18 DSP reference accuracy tests (0.01 dB tolerance): biquad LP/HP/peaking/shelf/allpass/notch, limiter ceiling, compressor unity, panner constant power, coefficient DC/Nyquist gain, dB roundtrip
- 8 convolution reverb tests (identity, delay, stereo, long IR, reset, hot-swap)
- 9 acoustics integration tests (IR generation, FDN, multiband, B-Format decode, WAV export, room presets)
- 7 SVF peak/shelf correctness tests
- 5 PipeWire lifecycle tests (capture start/stop, output send, device enumeration, idempotent start)
- 4 MIDI accessor tests, 2 error Display tests
- 9 P(-1) hardening tests + 7 synthesis tests + 4 voice tests
- 90.02% line coverage via cargo-llvm-cov (597 unit + 22 doc = 619 total)

### Performance
- stereo_to_mono: 97µs → 54µs (−45%)
- mono_to_stereo: 97µs → 68µs (−30%)
- noise_gate: 17.5µs → 10.9µs (−38%)
- reverb: 1.14ms → 967µs (−15%)
- limiter: 689µs → 614µs (−11%)
- parametric_eq_10band: 2.96ms → 2.56ms (−14%)

### Tooling
- Dependencies updated (proptest 1.11, serde_spanned 1.1, cc 1.2.58, etc.)

## [0.22.4] — 2026-03-22

### Changed — BREAKING

#### API Encapsulation
- `AudioClock` fields (`position_samples`, `sample_rate`, `tempo_bpm`, `running`) are now private — use accessor methods `position_samples()`, `sample_rate()`, `tempo_bpm()`, `is_running()`, `set_tempo()`

### Added

#### Abaco Integration
- Added `abaco` 0.22.4 as dependency — shared DSP math crate for the AGNOS ecosystem
- `dsp::amplitude_to_db`, `db_to_amplitude`, `sanitize_sample` now re-exported from `abaco::dsp`
- Biquad filter design uses `abaco::dsp::{angular_frequency, db_gain_factor}`
- Compressor/limiter time constants use `abaco::dsp::time_constant`
- Oscillator uses `abaco::dsp::poly_blep`
- Panner uses `abaco::dsp::constant_power_pan`
- Crossfade uses `abaco::dsp::equal_power_crossfade`
- MIDI voice frequency uses `abaco::dsp::midi_to_freq`
- MIDI constants (`A4_FREQUENCY`, `A4_MIDI_NOTE`, `SEMITONES_PER_OCTAVE`) re-exported from abaco

#### DSP Consistency
- `set_sample_rate()` on all stateful DSP effects: BiquadFilter, Compressor, EnvelopeLimiter, ParametricEq, DeEsser, Reverb, ModulatedDelay, Envelope, Lfo
- `set_bypass()`/`is_bypassed()` on all dynamic effects: BiquadFilter, Compressor, EnvelopeLimiter, ParametricEq, DeEsser, Reverb, DelayLine, ModulatedDelay
- `ParametricEq::set_params()` — bulk band replacement
- `ModulatedDelay::set_params()` — runtime parameter updates
- `DelayLine::latency_frames()` and `ModulatedDelay::latency_frames()` — latency reporting for PDC
- `AudioClock::set_tempo()` — runtime BPM changes

#### Refactoring
- `dsp::soft_knee_gain()` — shared soft-knee gain computation used by Compressor and EnvelopeLimiter
- Removed duplicated `time_constant()` from Compressor and EnvelopeLimiter (now delegates to `abaco::dsp`)
- Removed inline `poly_blep()` from oscillator (now uses `abaco::dsp`)

#### Tooling
- `scripts/bench-history.sh` — benchmark runner with CSV history + 3-point Markdown tracking

#### Tests
- 15 new tests: bypass, set_sample_rate, soft_knee_gain, clock getters, latency_frames, set_params (431 total)

## [0.21.4] — 2026-03-21

### Changed — BREAKING

#### API Encapsulation
- `AudioBuffer` fields (`samples`, `channels`, `sample_rate`, `frames`) are now `pub(crate)` — use accessor methods `samples()`, `samples_mut()`, `channels()`, `sample_rate()`, `frames()` instead
- `Spectrum` fields are now private — use accessor methods `magnitudes()`, `magnitude_db()`, `freq_resolution()`, `sample_rate()`, `fft_size()`, `peak_frequency()`, `peak_magnitude_db()`
- `Chromagram.chroma` is now private — use `chroma()` accessor
- `Voice` fields are now `pub(crate)` — use accessor methods
- `MidiRoute` fields are now private — construct via `MidiRoute::new()`, use getters

#### Analysis Error Propagation
- `spectrum_fft()` now returns `Result<Spectrum, NadaError>` instead of default Spectrum on error
- `spectrum_dft()` now returns `Result<Spectrum, NadaError>`
- `compute_stft()` now returns `Result<Spectrogram, NadaError>`
- `measure_r128()` now returns `Result<R128Loudness, NadaError>`
- `chromagram()` now returns `Result<Chromagram, NadaError>`
- `detect_onsets()` now returns `Result<OnsetResult, NadaError>`

#### Constructor Validation
- `Compressor::new()`, `Reverb::new()`, `EnvelopeLimiter::new()`, `DeEsser::new()` now return `Result` — parameters are validated on construction

### Added

#### Format Conversion
- `SampleFormat::I24`, `SampleFormat::F64`, `SampleFormat::U8` variants
- `i24_to_f32()` / `f32_to_i24()` — 24-bit (i32-padded) conversion
- `i24_packed_to_f32()` / `f32_to_i24_packed()` — 24-bit packed 3-byte LE conversion
- `f64_to_f32()` / `f32_to_f64()` — double-precision conversion
- `u8_to_f32()` / `f32_to_u8()` — unsigned 8-bit PCM (centered at 128)

#### Dithering
- `buffer::dither::tpdf_dither()` — Triangular PDF dithering for bit-depth reduction
- `buffer::dither::noise_shaped_dither()` — first-order error feedback noise-shaped dithering

#### Buffer Utilities
- `buffer::ops::crossfade()` — linear and equal-power crossfade between two buffers
- `buffer::ops::fade_in()` / `fade_out()` — linear and exponential fade ramps
- `buffer::ops::normalize_to_lufs()` — normalize to target LUFS using EBU R128 measurement

#### Memory & Allocation
- `AudioBufferRef<'a>` — zero-copy read-only buffer view (borrows samples, no allocation)
- `BufferPool` — reusable buffer arena to reduce allocation pressure in RT paths
- `StftProcessor` — caches Hann window for repeated STFT computations
- `GraphProcessor` now uses Vec-indexed outputs (was HashMap) and pre-allocated input scratch

#### Parameter Validation
- `AdsrParams::validate()`, `ModulatedDelayParams::validate()`, `Oscillator::validate()`, `Lfo::validate()`
- Sample rate ceiling raised from 384 kHz to 768 kHz

#### Trait Derives
- `GraphicEq` now implements `Debug` and `Clone`

#### Robustness
- `dsp::sanitize_sample()` — NaN/Inf → 0.0 helper
- NaN guards added to reverb, delay, de-esser, limiter process paths
- `// SAFETY:` comments on all unsafe blocks in simd/x86.rs, simd/aarch64.rs, ffi.rs, meter/mod.rs

---

## [0.21.3] — 2026-03-21

### Changed

#### Analysis — BREAKING
- `DynamicsAnalysis` — all fields upgraded from scalar `f32` to per-channel `Vec<f32>`: `peak`, `peak_db`, `true_peak`, `true_peak_db`, `rms`, `rms_db`, `crest_factor_db`. Added `lufs: f32`, `frame_count: usize`, `channel_count: u32`. Convenience methods: `max_peak()`, `max_peak_db()`, `max_true_peak()`, `max_true_peak_db()`, `mean_rms()`, `mean_crest_factor_db()` for whole-buffer summaries
- `Spectrum` — added `magnitude_db: Vec<f32>`, `fft_size: usize`, `peak_frequency: f32`, `peak_magnitude_db: f32` fields. All constructed via internal `from_magnitudes()` which computes dB and peak fields automatically

### Added

#### Analysis
- `Spectrum::spectral_centroid()` — weighted mean frequency by magnitude (brightness indicator)
- `Spectrum::spectral_rolloff(threshold)` — frequency below which a given fraction of spectral energy sits (timbral shape descriptor)

#### Metering
- `LevelMeter` — block-accumulating audio level meter with peak, RMS, LUFS, and peak-hold tracking. Accumulates statistics across multiple `process()` calls and computes integrated LUFS using simplified EBU R128 gating (absolute gate at -70 LUFS, relative gate at mean-10 LU). Includes per-channel peak hold with configurable decay coefficient

---

## [0.20.5] — 2026-03-21

Yanked — superseded by 0.21.3 which includes the same features plus breaking API improvements.

---

## [0.20.4] — 2026-03-20

### Added

#### DSP
- `GainSmoother` — exponential moving average with configurable attack/release coefficients for smooth gain transitions. Prevents pumping in volume normalization workflows
- `GainSmootherParams` — serde-compatible parameters (default: attack 0.3, release 0.05)
- `GraphicEq` — 10-band ISO graphic equalizer (31 Hz–16 kHz) wrapping `ParametricEq` with per-band gain control
- `GraphicEqSettings` — settings with 9 named presets (rock, pop, jazz, classical, bass, treble, vocal, electronic, acoustic)
- `ISO_BANDS` constant — standard 10-band center frequencies

#### Analysis
- `suggest_gain(buf, target_rms) → f32` — per-buffer normalization gain suggestion with 0.1–10.0x clamping. Convenience for media player volume normalization

#### Crate Structure
- Feature flags for module-level compilation: `dsp`, `analysis`, `midi`, `graph` (all default-on)
- `analysis` feature implies `dsp` (R128 K-weighting needs biquad, dynamics needs dB conversion)
- `dsp::noise_reduction` gated behind `analysis` feature (needs FFT)
- Core always available: `buffer`, `capture`, `clock`, `ffi`, `error`
- Consumers can now select only what they need (e.g., `default-features = false, features = ["dsp", "simd"]`)

#### Documentation
- Comprehensive documentation audit and cleanup across all docs
- Updated roadmap: collapsed v0.21–v0.23 into 2 dense releases targeting v1.0
- Architecture overview updated with full module tree
- Migration guide updated with planned v0.21.3 breaking changes

### Fixed
- Sanskrit character: नाद (Nāda) → ध्वनि (Dhvani) in README and docs
- README Quick Start: replaced nonexistent `dsp::compress()` with `Compressor` struct
- README: `spectrum_dft` → `spectrum_fft` in examples
- Roadmap: marked already-completed items (oscillator, envelope, LFO, noise_reduction, waveform, anyhow removal, serde_json)
- Stale version references removed from capability table and roadmap

---

## [0.20.3] — 2026-03-20

### Added

#### Core
- `AudioBuffer` — f32 interleaved audio buffer with channels, sample_rate, frames
- `SampleFormat` (F32, I16, I32) and `Layout` (Interleaved, Planar) enums with `#[non_exhaustive]`
- `AudioClock` — sample-accurate transport with position, tempo, beats, PTS, seek
- `NadaError` enum with FormatMismatch, LengthMismatch, InvalidSampleRate, InvalidChannels, Dsp, Capture, InvalidParameter, Conversion variants

#### DSP
- `BiquadFilter` — 8 filter types (LP, HP, BP, notch, all-pass, peaking, shelf) using Bristow-Johnson cookbook
- `ParametricEq` — N-band biquad cascade with per-band enable/disable
- `Reverb` — Schroeder/Freeverb (4 combs + 2 allpasses, stereo decorrelation)
- `DelayLine` + `ModulatedDelay` — fixed and LFO-modulated for chorus/flanger
- `Compressor` — envelope follower with soft knee, attack/release, makeup gain
- `EnvelopeLimiter` — brick-wall limiter with instant attack, soft knee
- `DeEsser` — biquad sidechain sibilance detection with pre-allocated buffer
- `StereoPanner` — constant-power (sin/cos) panning law
- Stateless: noise gate, hard limiter, normalize, amplitude/dB conversion

#### Analysis
- Radix-2 Cooley-Tukey FFT (O(n log n)) + simple DFT for small windows
- STFT spectrograms with configurable window/hop size
- EBU R128 loudness (K-weighting, 400ms blocks, absolute + relative gating, LRA)
- `DynamicsAnalysis` — true peak (4x oversampled), crest factor, dynamic range
- `Chromagram` — 12 pitch classes mapped from FFT bins
- Onset detection via spectral flux with peak-picking
- Simplified LUFS and silence detection

#### MIDI
- MIDI 1.0: `NoteEvent`, `ControlChange`, `MidiEvent` enum, `MidiClip`
- MIDI 2.0 / UMP: `NoteOnV2`, `NoteOffV2`, `ControlChangeV2`, per-note expression, `UmpMessageType`
- Translation: velocity (7↔16 bit), CC (7↔32 bit), pitch bend (14↔32 bit) with roundtrip tests
- `VoiceManager` — polyphonic voice pool with 4 steal modes (Oldest, Quietest, Lowest, None)
- Routing: `VelocityCurve`, `MidiRoute`, `CcMapping`
- `MidiClip` operations: sorted insert, binary search range query, merge, transpose, quantize

#### SIMD
- SSE2 kernels (x86_64): mix, gain, clamp, peak, RMS, noise gate, i16/f32, weighted sum
- AVX2 kernels (x86_64): mix, gain, clamp, peak — runtime-detected
- NEON kernels (aarch64): mix, gain, clamp, peak, RMS, noise gate, weighted sum
- Platform dispatch module with scalar fallback

#### RT Infrastructure
- `PeakMeter` / `MeterBank` / `SharedMeterBank` — lock-free metering via AtomicU32
- `AudioNode` trait + `Graph` + `ExecutionPlan` + `GraphProcessor` (double-buffered swap)
- `RecordManager` / `LoopRecordManager` — ring-buffer recording with take splitting

#### Capture
- PipeWire capture/output (`PwCapture`, `PwOutput`, `enumerate_devices`)
- Device types, config structs, `CaptureEvent` hot-plug notifications

#### Format Conversion
- i16 ↔ f32, i32 ↔ f32 with clamping
- Interleaved ↔ planar
- Mono → stereo, stereo → mono
- 5.1 → stereo downmix (ITU-R BS.775)
- Sinc resampling (Blackman-Harris window, Draft/Good/Best quality)

#### Crate Quality
- FFI module — C-compatible `nada_buffer_*` API
- CONTRIBUTING.md, SECURITY.md, CODE_OF_CONDUCT.md, deny.toml
- Fuzz targets (mix, resample, DSP chain)
- CI: cargo-vet, cargo-semver-checks, test-minimal, fuzz, bench jobs
- 265+ tests, 7 benchmark suites, 94%+ line coverage
