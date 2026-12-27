# F-docs: dhvani 2.11.4 documentation against its code

Read-only. Line numbers are those of dhvani as of 2026-12-26 (2.11.4).
Probes are in `probes/` (`docfacts`, `rtsnippet`, `rt2`, `readme_as_written`), and a core-only consumer
project in two throwaway projects (`mini1`, `mini2`, not kept). Static checks: `probes/{symcheck,suffix,sig,counts,ledger}.py`.
Each entry: place, the words, the truth, how known, replacement wording.

## P-2 (a reader who follows it leaks, passes bad audio, or loses audio)

### F-1 The guides call every parameter setter RT-safe; `dhvani_eq_set_params` allocates on every call
- `docs/guides/rt-safety.md:97`: "**Parameter changes** (`set_frequency()`, `set_params()`, `set_band()`, etc.) are
  RT-safe: they update coefficients in place."
- `docs/guides/production.md:34-36`: under "RT-safe (no allocation, no locks)": "and since 2.3.3 their parameter setters
  (`set_params`, `set_band`, …), which rewrite the existing coefficients in place".
- Truth: `dhvani_eq_set_params` (src/eq.cyr:311) builds new config, filter and flag vecs on every call, with fresh filter
  state, so each call leaks and restarts the filters mid-signal. `dhvani_moddelay_set_params` grows the ring when base + depth get longer (its own comment,
  src/delay.cyr:427, says "do it off the RT path"). `dhvani_moddelay_set_sample_rate`, `dhvani_reverb_set_sample_rate` and
  `dhvani_conv_set_ir` (a longer IR) allocate too. A call-graph scan of every `dhvani_*_set*` found no others (the multiband
  setters reach `conv_set_ir` with a same-length IR, which allocates nothing).
- Probe `docfacts`:
  `eq_set_params (5 bands, same count) bytes per call = 2136` / `eq_set_band bytes per call = 0` /
  `moddelay_set_params (longer base) bytes = 26312` / `moddelay_set_sample_rate bytes = 26368` /
  `geq_load_preset bytes = 0` / `geq_set_band bytes = 0` / `geq_set_settings bytes = 0`
- Replacement (rt-safety.md:97): "**Parameter changes** are RT-safe where they redesign in place: `set_frequency()`,
  `set_band()`, and the `set_params()` of the biquad, SVF, compressor, limiter, de-esser and reverb. These are not:
  `dhvani_eq_set_params()` rebuilds every band (it allocates, and restarts the filters; use `dhvani_eq_set_band()` per band),
  `dhvani_moddelay_set_params()` allocates when the delay gets longer, `set_sample_rate()` on the reverb and the modulated
  delay rebuilds the rings, and `dhvani_conv_set_ir()` allocates for a longer IR." Same exception list in production.md:34-36.

### F-2 Troubleshooting sends a NaN to a function that passes NaN through
- `docs/troubleshooting.md:49`, under "DSP output contains NaN or Infinity": "The `dhvani_dsp_hard_limiter()` function clamps
  output — use as a safety net".
- Truth: the clamp passes a NaN (src/simd.cyr, `dhvani_simd_clamp`: "so a NaN sample passes through"; ADR 005 "Not changed").
  It does turn an Inf into the ceiling. The function that zeroes both is the envelope limiter (`dhvani_lim_process`,
  src/limiter.cyr: "a non-finite sample comes out as 0").
- Probe `docfacts`: `hard_limiter: NaN still not finite = 1` / `hard_limiter: Inf becomes = 1.000000`
- Replacement: "`dhvani_dsp_hard_limiter()` clamps an Inf but passes a NaN through. As a safety net use the envelope limiter
  (`dhvani_lim_process()`), which writes 0 for any non-finite sample."
- Lines 47-48 are stale too: "Ensure compressor ratio > 1.0" (1.0 is valid, `compparams ratio 1.0 validate = 0`; a bad ratio makes
  `dhvani_comp_new` return 0, never a NaN) and "Check that sample rates are non-zero" (a zero rate is refused or gives a pass-through, not a NaN).
  Replacement: "A constructor given a bad parameter or rate returns 0: check the handle."

### F-3 The RT-thread example drops what the ring refuses, and does not name the call that resumes it
- `docs/guides/rt-safety.md:70-75` (and `docs/guides/production.md:101`): the loop calls `dhvani_player_push(player, block);`
  and ignores the result; the comment says "pace / retry the remainder next cycle" but not how.
- Truth: `dhvani_player_push` returns BYTES, always starts at frame 0, and cannot resume. `dhvani_player_push_from(self, buf,
  start_frame)` (returns FRAMES) is the call; no guide names it.
- Probe `rt2` (the example's ring and block, 20 pushes, no drain): `20 blocks pushed, no drain: bytes not enqueued = 16384` /
  `bytes allocated by 20 pushes = 0` / `ring used = 65536`: the last 4 blocks are gone.
- Replacement for the loop body: `var done = dhvani_player_push_from(player, block, 0);` / `dhvani_player_drain(player, dev);` /
  `if (done < dhvani_buffer_frames(block)) { dhvani_player_push_from(player, block, done); }`, and in the comment: "resume with
  `dhvani_player_push_from(player, block, frames_done)`".

## P-3: examples that do not build or mislead

### F-4 The README quick start does not compile
- `README.md:48-73`: none of its thirteen statements ends in `;`. `docs/migration.md:39-44` has the same fault.
- Probe `readme_as_written` (the block verbatim between my own setup and prints): 9 errors from the block, the first
  `error:<source>:8:1: expected ';', got var … dhvani_buffer_from_interleaved(samples_b, 2, 44100)`, then `FAILED (compiler exit 1)`. With the semicolons it builds and runs (`docfacts`: `README: output frames = 48000`).
- Replacement: end every statement with `;`.

### F-5 The README quick start calls a gain "lufs"
- `README.md:67-69`: under "# Analyze", `var lufs = dhvani_ops_normalize_to_lufs(mixed, -16.0)`.
- Truth: it applies a gain to `mixed` and returns that gain in dB (src/ops.cyr:132). It is not a measurement.
- Probe: `README: 'lufs' = 0.727863` while `README: measured LUFS = -16.000000`.
- Replacement: move it out of "Analyze": `# Loudness: measure, then normalize (returns the gain applied, in dB)` /
  `var r128 = dhvani_loudness_measure_r128(mixed);` / `var lufs = dhvani_r128_integrated_lufs(r128);` /
  `var gain_db = dhvani_ops_normalize_to_lufs(mixed, -16.0);`

### F-6 The README takes the spectrum of a stereo buffer, which halves every frequency
- `README.md:68`: `dhvani_fft_spectrum(mixed, 4096)` with `mixed` stereo. Also `docs/performance.md:47` "Always prefer
  `dhvani_fft_spectrum()` for production code", and `docs/architecture/overview.md:165-166`: no doc says mono.
- Truth: the FFT and the DFT read the interleaved samples as one stream (src/fft.cyr:391, src/analysis.cyr:138), as
  rust-old does. On stereo the result is not the signal's spectrum.
- Probe: `dominant Hz of a 1 kHz tone, mono = 1001.293945` / `the same tone, stereo = 495.263672` /
  `spectrum_dft dominant Hz, stereo (window 512) = 516.796875`
- Replacement: `var mono = dhvani_convert_stereo_to_mono(mixed);` / `var spectrum = dhvani_fft_spectrum(mono, 4096);` and in
  performance.md: "Both read the buffer as one stream: give them a mono buffer." The doc comments of the two functions should
  say so too (src/fft.cyr:367, src/analysis.cyr:120).

### F-7 The device examples call a function the bundle does not have
- `docs/guides/rt-safety.md:66` and `docs/guides/production.md:94`: `dhvani_playback_open_default_fmt(48000, 2, 16)`, offered with
  `dist/dhvani.cyr` and "the vani stack" (production.md:87).
- Truth: it lives in src/device.cyr, which is not in the bundle and needs yukti, patra and fs as well.
- Probe `rtsnippet`: `warning: undefined function 'dhvani_playback_open_default_fmt' (reachable call site)` /
  `error: refusing to emit binary with 1 reachable undefined function(s)`
- Replacement: before the snippet, "`dhvani_playback_open_default_fmt` is in `src/device.cyr`: include it after the bundle, with
  the freelist, process, fs, patra, yukti, sakshi and vani bundles before both. With the bundle and vani alone, open a known
  endpoint: `dhvani_playback_open_fmt(card, device, 48000, 2, 16)`."

### F-8 ffi.md: `silence` does not refuse zero channels or a bad rate
- `docs/guides/ffi.md:30-32` ("0 sentinel on bad args") and `:46-48`: "Constructors return a **0 sentinel** on invalid parameters
  (zero channels, zero/oversized sample rate, mis-sized interleaved length)".
- Truth: that is `dhvani_buffer_from_interleaved`. `dhvani_buffer_silence` (the example) refuses only negative counts and a
  size past the vec cap.
- Probe: `silence(2,100,0) handle nonzero = 1` / `silence(0,100,44100) handle nonzero = 1` /
  `silence(2,100,10000000) handle nonzero = 1` / `from_interleaved rate 0 = 0`
- Replacement: "`dhvani_buffer_from_interleaved()` returns 0 for zero channels, a rate outside 1 .. 768,000, or a length that is
  no multiple of the channels. `dhvani_buffer_silence()` returns 0 only for a negative count or a size past the vec limit: it
  does not check the rate or a channel count of 0."

### F-9 getting-started: a new feature does not go into src/main.cyr
- `docs/guides/getting-started.md:19`: "Edit `src/main.cyr` (or add a new module and `include` it)." `:21`: "Add a test case to
  `tests/dhvani.tcyr`." `:50`: "See `../adr/template.md`". `:23`: "Bump `VERSION`" (CONTRIBUTING.md:101 leaves that to maintainers).
- Truth: src/main.cyr is a 14-line stub that prints "dhvani ready" and includes no module; tests/dhvani.tcyr is the scaffold's
  two-assert smoke test. A module reaches consumers only through `[lib].modules` in cyrius.cyml.
- Replacement: "1. Add `src/<module>.cyr`, list it in `[lib].modules` in `cyrius.cyml` in dependency order, and run
  `cyrius distlib`. … 3. Add `tests/<module>.tcyr`. … ADRs go in `docs/decisions/`."

## P-3: the architecture and layout pages

### F-10 "src/main.cyr orders all modules" is false
- `docs/architecture/overview.md:23-24`: "Modules never `include` each other — the entry file (`src/main.cyr`) orders them in
  dependency order." and `:29`: "main.cyr  Entry: orders all modules in dependency order". `docs/development/state.md:639`: "`src/main.cyr`
  (smoke stub only so far) + per-module `src/*.cyr` as they land".
- Truth: main.cyr includes none. The order is `[lib].modules` (cyrius.cyml:24-104). So `cyrius build src/main.cyr` (README.md:44, :176,
  CI's Build step) compiles no dhvani module; the test suites do.
- Replacement: ":23 … `[lib].modules` in `cyrius.cyml` orders them." / ":29 main.cyr  Smoke binary: prints "dhvani ready"" /
  "state.md:639 `src/main.cyr` (a smoke stub) + 74 modules, flattened to `src/<name>.cyr`". README.md:44 comment: "# compile the smoke
  binary (the modules are compiled by the tests)".

### F-11 overview.md's module tree misses five modules and misstates four
- `docs/architecture/overview.md:27-112`: no `ambisonics.cyr`, `dop.cyr`, `midi_ci.cyr`, `resample_mp.cyr`, `resample_rt.cyr` (script: tree against src/).
- `:40` dsp.cyr "dB conversions": it has none (they are abaco's). Truth: noise_gate, hard_limiter, normalize, soft_knee_gain.
- `:83` voice.cyr "16-voice pool, 4 steal modes": the caller sizes the pool (probe: `voice manager(5) capacity = 5`), and the modes are
  oldest, quietest, lowest, or none.
- `:93` record.cyr "(ring-buffer)": it is a chunked accumulator (src/record.cyr:4-26); there is no ring. Siblings: `CONTRIBUTING.md:61` "ring-buffer
  recording", ADR 004:24 "(config + WAV/ring recorder)", `port-audit.md:222` "WAV/ring recorder"; there is no WAV in it, nor in the oracle's record.rs.
- `:22-23` "all symbols `dhvani_`/`DHVANI_`/`DH_`-prefixed": also `dh_` (514 internal fns) and `Dh…` (structs). Sibling: port-audit.md:558.
- `:12` formats "(i16/i24/i32/f32/f64/u8)": also i8, G.711 A-law and µ-law since 2.6.0. Siblings: `docs/migration.md:66`
  "`SampleFormat` covers i16/i24/i32/f32/f64/u8" (nine codes, src/buffer.cyr:14-22), `CLAUDE.md:22`.
- Replacement lines: "├── ambisonics.cyr  AmbiX (ACN / SN3D) encode, rotate, decode, orders 0–7 (2.11.1, ADR 022)", "├── dop.cyr  DSD over PCM:
  pack, unpack, detect, idle (2.11.0, ADR 021)", "├── midi_ci.cyr  MIDI-CI discovery + profile configuration (2.9.4, ADR 020)", "├── resample_rt.cyr
  The multi-stage resampler, streamed (2.8.0, ADR 017)", "├── resample_mp.cyr  The low-latency (IIR halfband) plan (2.8.1, ADR 017)".

### F-12 CONTRIBUTING.md's layout misses 23 modules
- `CONTRIBUTING.md:46-70` lists 52 files with no "…". Missing: ambisonics, automation, convolution, denoise, dop, g2p, g711, gain_smoother, graph_nodes,
  midi_ci, midi_sync, mpe, multiband, ops, oversample, resample_hq / _mp / _rt, routing, smf, stretch, stretch_rt, sysex.
- Replacement: point at `docs/architecture/overview.md` for the full tree instead of keeping a second copy.

### F-13 The docs send readers to an empty ADR folder
- `CLAUDE.md:146`: "`docs/adr/` — Architecture Decision Records". `docs/adr/README.md:22`: "_No ADRs yet. Add the first as `0001-kebab-case-title.md`._"
- Truth: 22 ADRs are in `docs/decisions/` (001–022, three digits). `docs/adr/` holds a README and a template.
- Replacement: CLAUDE.md:146 "`docs/decisions/` — Architecture Decision Records"; docs/adr/README.md: "The ADRs are in `../decisions/`, numbered `NNN-title.md`."
- `CLAUDE.md:149`: "`docs/examples/` — Runnable examples": it holds only `.gitkeep`. Drop the line, or say "none yet".
- `CLAUDE.md:17`: both First-Party links are 404 (checked with curl). The files moved to `agnosticos/docs/development/first-party/`, which is not
  on that repo's main either. Name the local path.

## P-3: dependencies and linking

### F-14 `[deps]` does more than vendor: every declared bundle is compiled into every unit, in manifest order
- `cyrius.cyml:202-203`: "`[deps]` governs vendoring into `lib/`, the includes still govern compile order."; `docs/development/dependency-watch.md:9-10`;
  `docs/development/state.md:647-648`.
- Truth: `cyrius build` / `test` prepend every `[deps.X]` module before the entry file, in declaration order (cyrius cbt/deps/named.cyr:708), so the
  `include "lib/<x>.cyr"` lines are include-once no-ops here.
- Proof: `docfacts` includes only `dist/dhvani.cyr` and resolves every abaco call; the log of `tests/bundle.tcyr` (which includes abaco and the bundle only)
  prints `duplicate fn 'detect_format' (… first defined in lib/sankoch.cyr)` and `20893 unreachable fns`.
- Consequence: `docs/decisions/006-math-base-abaco.md:39-40` "`tests/bundle.tcyr` links `lib/abaco.cyr` and the bundle alone", `port-audit.md:472`
  and `state.md:869` ("core: abaco+dist") are not what that suite tests. The claim itself holds: `mini1`, a project with no `[deps.X]`, links abaco and the
  bundle alone and runs (`comp rc = 0`, `[exit 0]`), but no suite in the repo covers it.
- Replacement: "`[deps]` vendors each bundle into `lib/` and compiles it into every unit, in the order declared here; the `include` lines repeat that order
  for a unit built without the prepend." In ADR 006: "A project that declares only abaco links and runs the bundle (checked 2026-12-26). `tests/bundle.tcyr` calls only
  the core, but in this repo the build adds every `[deps]` bundle to it."

### F-15 cyrius.cyml comments
- `:274` "environment; sakshi + goonj": garjan calls no goonj function; it calls naad (11), sakshi and bayan. → "environment; naad + sakshi". (dependency-watch.md:31 has it right.)
- `:280` "creature; svara + sakshi" → "creature; svara + naad + hisab + sakshi".
- `:206` "goonj/garjan/ghurni/prani call sakshi_*": so do svara, shabda, shabdakosh, patra, yukti and vani.
- `:152-155`, the helpers dhvani takes from abaco: `sanitize_sample` and `equal_power_crossfade` are not called anywhere in src/, and `f64_round_half_away` is
  missing. The eight are ADR 006's. → "(amplitude_to_db, db_to_amplitude, db_gain_factor, angular_frequency, time_constant, poly_blep, constant_power_pan,
  f64_round_half_away)".

### F-16 ADR 006's table says "today" and is two bumps old
- `docs/decisions/006-math-base-abaco.md:19-24`: "calls today … abaco 2.8.0 (8.5k lines) … hisab 3.5.0 (80.6k lines)"; `:59` "8.5k lines of math, not 89k"; `:73` "about 10× larger".
- Truth: abaco 2.11.0 is 13.4k lines, hisab 3.6.0 is 85.7k (99k together, 6.4×). The eight symbols and the one hisab call are still exact (script).
- Replacement: "abaco 2.11.0 (13.4k lines)", "hisab 3.6.0 (85.7k lines)", "13.4k lines of math, not 99k", "about 6× larger".

## P-3: state.md, port-audit.md, roadmap.md, threat-model.md

### F-17 state.md
- `:863-867` "`[lib].modules` = all 65 modules … the 2.6.2 oversampler. … (19.6k lines at 2.6.3)": 73 modules, 29,783 lines. → "73 modules: the 54 ports of 2.0.0, g2p,
  playback, and 17 later modules (multiband … ambisonics)", "`dist/dhvani.cyr` (29.8k lines at 2.11.4)".
- `:867` "externalizes abaco + the 10 siblings": it references abaco, hisab, goonj, svara, nidhi, ghurni, garjan, prani, shabda and vani directly, and the rest through them (18 deps). → "abaco + the siblings".
- `:872-877` "NOT wired as `[deps]` (which mis-orders …)": false since 2.2.3; `:645` in the same file says all are `[deps]`. Delete the paragraph.
- `:709` "**2.1.x (in progress):**": shipped 2026-07. Drop "(in progress)".
- `:626` "(explicit path — no discovery)" contradicts `:627`. Drop the bracket. Sibling port-audit.md:168.
- `:701` "still Rust, or have no checkout here": all three have one. → "shruti (dhvani 0.21.3), aethersafta (1) and kiran (1.1, optional, its `audio` feature: `graph::Graph` and `AudioClock`) are still Rust."
  Siblings of the known kiran item: `roadmap.md:138-139`, `docs/decisions/022-ambisonics.md:30`.
- `:899` onwards and every count of 2.11.4 (84 suites, 88 locked files, 19 pins, 18 deps, versions) check out.

### F-18 port-audit.md
- Every LOC and T cell of the ledger matches rust-old (62 rows, by script), and so do "~660" tests (632 + 32) and 23,695 lines.
- `:6-7` "Sequencing (waves, gates) lives in `roadmap.md`": the roadmap has no waves. → "This file is the per-module reference; the port's waves are recorded under Progress."
- `:42` "Cyrius has no tuples": it has multi-value returns, and dhvani uses them (`var ores_tag, d = vani_open_playback(...)`, src/playback.cyr:307). → "Cyrius had no multi-value returns then."
- `:117-118` "every ported `.max()`/`.min()` accumulator goes through `dh_max_ignore_nan`": the accelerated `simd_peak_abs`, compressor and limiter inline the same
  rule. Sibling `threat-model.md:30` "All six running-max folds go through `dh_max_ignore_nan`". → "go through `dh_max_ignore_nan` or its test inline (`f64_gt` is 0 for a NaN)".
- `:147` "`rust-old/src/ssml.rs`": that is shabda's rust-old, not this repo's.
- `:158-160` "The comment at `src/automation.cyr:38` … is stale": it was rewritten (now :48-52). Delete the sentence.
- `:171` "(named SKIP + exit 0 when the capability is absent)": a suite that exits before its summary FAILS since cyrius 6.6.11 (CLAUDE.md says so). → "(a named SKIP per group; the summary still runs with N ≥ 1)".
- `:209` "+ `flush_denormal`": not in src/. Drop it.
- `:341` capture/pw "Deferred … until Cyrius has an audio-device story": superseded by vani (ADR 004, roadmap "Not planned"). → "**Superseded** by vani (ADR 004)."
- `:350-352` "## Progress / **8 / 64 modules ported**", `:372`, `:398`, `:421`, `:457` "in flight", `:492` "⬜ Finalize CHANGELOG `[2.0.0]`, then tag": all done. Title the section
  "Progress log of the 2.0.0 port (closed)", and tick or drop :492. `:387` "no `f64_tan` in stdlib" belongs to the log (ganita has one now).

### F-19 roadmap.md
- `:36-38` "every claim proved with a probe on the 2.11.3 bundle, and every fix with a test that fails on 2.11.3": the base is 2.11.4 now. (`:30` "as it stands at 2.11.3" with its three counts is right for that release.)
- `:138-139` kiran: see F-17. `:146` "Consumers are Cyrius-native": only jalwa is. See F-21.

### F-20 threat-model.md
- `:65` "Cyrius has **no panic/unwinding** and no `Result`/`Option`": Cyrius has both, as values; vani's calls return `Result` and playback.cyr checks them with `is_ok`. → "Cyrius has no panic or unwinding, and
  dhvani's own API returns sentinels rather than `Result`/`Option`: …". Sibling `docs/migration.md:34` "there is no `?`" (the language has it; dhvani's API does not use it).

### F-21 "The consumers are all Cyrius-native"
- `docs/guides/ffi.md:11-12`: "the consumers (shruti, jalwa, aethersafta, kiran) are all Cyrius-native and link the in-language bundle directly". Siblings: `port-audit.md:340`, `roadmap.md:146`, `migration.md:73`.
- Truth: jalwa only. The other three are Rust and depend on the Rust crate (their Cargo.toml).
- Replacement: "the consumer that has ported (jalwa) links the bundle; shruti, aethersafta and kiran will when they port."

### F-22 SECURITY.md and testing.md: the property tests are not random
- `SECURITY.md:36`: "Property tests feed random input to the engine (`tests/proptest.tcyr`)". `docs/guides/testing.md:31`: "Randomized input robustness".
- Truth: that file says "each random property is driven by a handful of fixed representative inputs". (Random mutants do exist, in the smf, midi_ci and sysex suites.)
- Replacement: "Property tests drive each invariant with fixed representative inputs (`tests/proptest.tcyr`); the parsers' suites add seeded random mutants."

### F-23 testing.md
- `:15` "Every `#[test]` block from the Rust source was ported one-for-one": not ffi (13), capture/pw (9), bhava_bridge (38). → "Every `#[test]` block of a ported module …".
- `:35`, `:39-42`: tests/hw/device.tcyr "exercises the vani ALSA device I/O path against actual `/dev/snd` PCM … run it on a machine that has one before trusting device code". It enumerates endpoints and never opens, plays or records on
  one that exists (its only opens are ones that must return 0). → "enumerates the machine's PCM endpoints. No suite opens a real device: play or record through one before trusting device code."
- `:30` leaves out `tests/bundle_g2p.tcyr`.

## P-3: ADR text overtaken by a later release, with no note in place

### F-24 ADR 017: the sinc path was fixed in 2.6.3, and the ADR still says it was not
- `docs/decisions/017-multistage-resampling.md:35` "Both behaviours are rust-old's, so `dhvani_resample_sinc` keeps them (parity)."; `:45` "The oracle path is unchanged."; `:93-95` "The oracle path's `ceil(…)` in f64 gives 48001 frames";
  `:139-142` "**Found in passing, not changed** … window mismatch when downsampling; its f64 output length."
- Truth: 2.6.3 fixed both (ADR 005 "Added in 2.6.3"). ADR 017's own 2.6.3 section does not mention it.
- Replacement: append to :35 and :142 "*Both fixed in 2.6.3 (ADR 005).*", and add the item to the 2.6.3 amendment.
- `:145-148` "Not done" has both items done (2.8.0, 2.8.1): add "*done in 2.8.0*" / "*done in 2.8.1*", as ADRs 012–016 do.

### F-25 Other "Not done" / "still open" lists
- ADR 009 `:99-104` "**Still open** … transient handling; cross-channel phase locking; formant preservation": done in 2.10.1, 2.10.0 and 2.10.2. Mark each.
- ADR 008 `:96` "there is no formant preservation": the items above it carry their notes, this one does not. Add "(2.10.2 adds it as an option.)"
- ADR 007 `:7-8` "The extras listed under Consequences below are done there": per-band lookahead is not (ADR 011 and the roadmap list it as open). → "… but per-band lookahead". And mark :88-92.
- ADR 018 `:108` the minimum-phase item: "*done in 2.8.1*" (its neighbour :111 has its note).
- ADR 009 `:40` "(`dh_pv_synth`: …)" is named as the shared frame code; it went in 2.10.1 (ADR 008:266). Add the note.
- ADR 009 `:92` "about 0.5 MB": now 0.59 MB (`stretcher_new(2,44100,2048,512) bytes = 594288`).
- ADR 005 `:4-6` Status lists the 2.6.3 and 2.7.2 sections, not the 2.8.3 one.
- ADR 001 `:11` "the scalar DSP/conversion kernels (`src/simd.cyr`)": packed since 2.3.2. Drop "scalar".

## P-3: guides, numbers and names

### F-26 rt-safety.md names
- `:7` "The type names below use the `dhvani_*` bundle surface": the tables use the Rust names and paths (`BiquadFilter`, `dsp::biquad`, `Graph::compile()`, `ParametricEq::new()`). → "The tables use the Rust type names; the functions are
  `dhvani_<module>_<verb>` (`BiquadFilter::process` is `dhvani_biquad_process`)."
- `:14` `beat_position()`: the clock has `dhvani_clock_position_beats()`; `dhvani_beat_position` is the beat tracker's accessor. → `position_beats()`.
- `:44` "`dhvani_buffer_from_interleaved()` | Constructor allocates a `vec`": it allocates only the 32-byte header and keeps the caller's vec, so the buffer and the vec share samples. → "Allocates the header; wraps the caller's vec (no copy)".

### F-27 production.md:113 "MeterBank: 24 bytes per slot"
- Probe: `meter_bank_new(1000) bytes = 32296`: the slot vec grows by doubling and leaves its outgrown copies. → "about 32 bytes per slot". (:110 768 KB and :112 the reverb's 111 KB hold: 768,056 and 112,832 bytes.)

### F-28 The Rust comparison is offered as today's gap
- `docs/troubleshooting.md:73-75` "for the expected Rust-vs-Cyrius throughput gap"; `docs/performance.md:26-28` "the compressor and limiter are unchanged"; `docs/benchmarks-rust-v-cyrius.md:31-36`, whose newest column is 2.3.2.
- Truth: 2.3.3 alone took fft 4096 to 768 µs (2.2× Rust, not 9.1×), r128 to 3.69 ms, limiter to 3.58 ms, compressor to 5.28 ms, dynamics to 2.88 ms (BENCHMARKS.md:1186-1193), and 2.11.4 cut cycles by 31 % in the middle row. The ratios in the table are arithmetically right for their columns.
- Replacement: add a 2.3.3-or-later column, or a line: "The Cyrius columns stop at 2.3.2. Later releases are faster (BENCHMARKS.md): fft 4096 took 768 µs in 2.3.3."

## P-3: scripts, CI and bench-latest.md

### F-29 scripts/version-bump.sh is the Rust one, and fails half way
- `:14` "Bumping nada", `:19` edits Cargo.toml, `:23` `cargo generate-lockfile`, `:37-38` "git add VERSION Cargo.toml Cargo.lock".
- Run in a throwaway copy: `Updated VERSION`, then `sed: can't read …/Cargo.toml`, `rc=2`: VERSION is already changed when it fails.
- Replacement: write VERSION and stop (cyrius.cyml takes it through `${file:VERSION}`), or delete the script.

### F-30 scripts/bench-history.sh and bench-latest.md
- `scripts/bench-history.sh:4,29`: "Run criterion benchmarks", `cargo bench --features full`. There is no Cargo.toml at the root, so it cannot work (read, not run: it also calls git). It creates `bench-history.csv` first.
- `bench-latest.md:1-3` "Benchmark Results — Last 3 Runs": Rust 1.x numbers of 2026-03-29, not labelled. Nothing links to it. Delete both, or move them to rust-old's record and title it "Rust 1.x".

### F-31 Workflow comments
- `.github/workflows/release.yml:69-72` "The source tarball + SHA256SUMS are what `cyrius deps` fetches and sha256-verifies downstream — without them this project cannot be consumed as a dependency": `cyrius deps` git-clones the tag and pins the commit (cbt/deps/named.cyr:313; cyrius.lock's `commit` lines). There is no tarball path. → "Release artifacts for people; `cyrius deps` clones the tag."
- `.github/workflows/ci.yml:48-52` "picks up the [build].test entry AND auto-discovers tests/*.tcyr": the manifest declares no such entry, and discovery is recursive (tests/hw too). → "bare `cyrius test` runs every .tcyr under tests/, subfolders included".

## Known items, siblings found
- vani credited with enumeration (it is yukti): also `README.md:34` and `README.md:91`, beside :120 and CONTRIBUTING.md:62. `README.md:5` puts device I/O "in a single bundle", but src/device.cyr is not in it.
- jalwa on 2.7.2: also `state.md:683-685`, `:924`, `roadmap.md:58-60`, `:132-137`. Its checkout now pins 2.11.4, cyrius 6.7.24, abaco 2.11.0. The 17 functions plus one accessor in state.md:686-690 are still exactly what it calls.
- src/buffer.cyr:8 cites roadmap.md for AudioBufferRef, which the roadmap no longer lists.

## Checked and sound
- **Names and signatures.** Every back-ticked identifier in the docs in scope (about 700 distinct) was looked up in src/, tests/, lib/ and rust-old/, and every call written with arguments was compared with its
  signature (about 130, all right). What does not exist is listed above; abbreviated names (`rx_set_zone`, `mtc_cue_read`, …) all resolve with their module prefix.
- **Links and paths:** every relative link and every src / tests / docs path resolves (upstream repos' own paths aside).
- **Versions:** the 18 tags in cyrius.cyml = cyrius.lock = the `# Version:` header of each lib/ bundle = dependency-watch.md = state.md. 18 deps, 19 commit pins, 88 locked files = 88 files in lib/. All five stdlib folds as stated.
- **state.md counts:** 84 suites; the per-suite numbers it gives agree with the gate run in `logs/tests.tsv` (playback 152, simd 86, alloc_scope 35, ambisonics 208, dop 141, g711 213, convert 54, mpe 574, midi_ci 265, midi_sync 359, multiband 206, …); the chain of release
  totals from 2.3.4 to 2.11.4 adds up. The gate run had finished 77 of the 84 suites, all green, when this was written, so the 6,897 total itself was not re-added. roadmap.md:30: 75 files and 1,268 public functions (script).
- **Latencies** (probe `docfacts`): resampler 85 / 79 / 1,827 / 79 / 216; low-latency 5 / 5 / 78 / 1 / 7 with DC delays 3.7 / 4.1 / 2.4 / 1.8 / 4.7; oversampler 27 / 79 / 199 and 87 at 4×; minimum phase 2 / 4 / 5 and 3 / 5 / 7; stretcher 2,065
  and 1,041; convolution 512; denoiser 1,023; multiband 2,303 and 383. All as ADRs 009, 010, 011, 017, 018 and the guides say.
- **Constants against the ADRs:** windows and ranges of the vocoder, denoiser and multiband; SMF 2^22 events and 2^40 ticks; MTC 2^45 and 768,000; MDS chunk 57,316; DoP 64 channels and 176,400 / 88,200; ambisonics order 7 = 64 channels; PLC 80 / 30 and 7,448 bytes; G.711 0x02 = −30,076.
- **ADR 006's symbol table** (eight from abaco, one from hisab, no shared name) and the claim that a core consumer needs abaco alone (`mini1`, with nine stdlib leaves).
- **"Not done" lists still open and really absent from src/:** ADRs 010, 012, 013, 014, 016, 019, 020, 021, 022. Packed min / max / compare verbs are absent from cyrius 6.7.24; vani 1.3.2 has no DSD formats.
- **benchmarks-rust-v-cyrius.md:** every ratio recomputed; all right.
- The flat-gain claims of performance.md and simd.md, the kernel count (14) and the row-helper names.

## Suspicions not proven
- `docs/guides/production.md:96-97` presents `dhvani_playback_write(dev, buf)` as the "Blocking write of one AudioBuffer". It returns the frames written and does not retry a short write (the DoP writer does). Not reproduced: no device was opened.
- `threat-model.md:67` "There is no exception path an attacker can trigger to abort a render": `vec_push` and `vec_get` still `exit(1)`. Whether a public call reaches one is the code groups' question.
- `cyrius.cyml:238-240`, which of the five folds come from the snapshot and which from the tag: not tested (it needs a resolve with mismatched tags).

## Not covered
- Listening, hardware and mutation-count claims, and the measured dB / ms tables of the ADRs: taken as dated records, checked only where a constant, a latency or a size could be read back.
- The external specifications the ADRs quote (M2-101, M2-104, RP-053, G.711, the DoP standard) were not re-read.
- `BENCHMARKS.md` and the CHANGELOG were read only where another doc cites them.
