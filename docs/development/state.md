# dhvani — Current State

> Refreshed every release. CLAUDE.md is preferences/process/procedures
> (durable); this file is **state** (volatile).

## Version

**2.12.11** — **A peak that is the target** (ADR 029, new). No signature, dependency or toolchain changes.
- **`dhvani_dsp_normalize` rounds once:** the peak is the target to the last bit, and each other sample the f64 nearest to the exact one.
- Both `.deps` sidecars name one stdlib leaf more, `math`.
- **For** salai, which had a loop of its own for this. It has not moved yet.
- +13 assertions.

**2.12.10** — **The notices of the codecs** (`LICENSE-THIRD-PARTY`; shravan 2.12.11, nidhi 2.3.2). No source module
changes, and both bundles differ from 2.12.9's in their version line alone.

**2.12.9** — **A resampler that begins anywhere** (ADR 017 amended). No signature, output, dependency or toolchain changes.
- **`dhvani_resampler_seek(self, frame)`:** the streaming resampler goes on as if all input before `frame` had been pushed and pulled,
  and returns the first output frame that only depends on input from there on, with the bits of one whole run. The low-latency one
  refuses all but frame 0: its filters are recursive.
- **For** kiran, which filed it and sets the private counters until it takes this.
- +51 assertions, 49 of them in `resample_seek`, new.

**2.12.8** — **Memory that can be given back, and a resampler that keeps its weights** (ADR 028, new; ADRs 005 and 017 amended). No
signature, output, dependency or toolchain changes.
- **Forms that take an `Allocator`** (`..._a(al, ...)`) for buffers and the pool, the clock, the limiter, the graph with its twenty
  nodes, and the resamplers. What an object takes later comes from the same one.
- **The streaming resampler** keeps a row of weights for each phase, up to 1 MB: 4.2 times as fast from 44.1 to 48 kHz in stereo, the
  same bits.
- **Fixed:** a refused allocation ended the process in four constructors and could in `dhvani_graph_compile`.
- **For** kiran, which filed both. It has not used them yet.
- +561 assertions.

**2.12.7** — **Speech without a dictionary in memory** (dependencies only). shabdakosh 3.5.0 and shabda 3.6.0. No source module
changes, and both bundles differ from 2.12.6's in their version line alone.

**2.12.6** — **More than twice as many words to speak** (dependencies only). shabdakosh and shabda 3.4.0, hisab 3.6.1. No
source module changes, and both bundles differ from 2.12.5's in their version line alone.

**2.12.5** — **A core bundle that needs only abaco** (ADR 027, new; ADR 006 amended). No source module, dependency or
toolchain changes, and `dist/dhvani.cyr` differs from 2.12.4's in its version line alone.
- **`dist/dhvani-core.cyr`** (`[lib.core]`): 65 of the 74 modules, the Rust crate's default features, without the eight
  sibling wrappers and `playback`. 1.31 MB, and no warning, where the full bundle gives 50 with abaco alone and 11 with a
  game's sound libraries.
- **`scripts/bundle-gate.sh`,** in CI: `dist/` is current, both bundles hold the same modules, and the core compiles and passes the
  bundle suite with abaco alone, on x86_64, aarch64 (qemu) and Windows (wine; CI only compiles there).
- **For** kiran's audio and jalwa. Neither has used it yet. All that jalwa calls is in it.
- **Not solved:** `cyrius deps` brings a consumer every sibling with either bundle, 18.9 MB of source where the core and abaco
  need 4.8, and the warnings that those give (roadmap, item 5).
- +40 assertions.

**2.12.4** — **The sweep that closes the 2.12.x mixer line** (ADRs 003, 005, 019, 023, 024, 025 and 026 amended): an audit of
all that 2.12.0 to 2.12.3 added, and its repairs. No function removed, no signature, dependency or toolchain changes.
- **Fixed, what could be heard:**
  - a source that joined a playing mixer came in at nearly full level for a block, muted or not;
  - a graph built again from new nodes, as aethersafta does it, lost what its compensated paths held;
  - `dhvani_buffer_mix()`, the graph's nodes, the PCM conversions and the measurements read what lies behind a short
    block's frames;
  - a de-esser made for fewer channels than it got turned everything down.
- **Fixed, memory:** a reverb wrote over other memory when it was refused some, and a graph of more than 16 nodes ended the
  process. 34 calls off the render path went wrong on a refused allocation. They answer 0 or an error now
  (`tests/refused_memory.tcyr`). 64 functions that promise nothing still do not look (roadmap, item 16).
- **For a host:** a node that puts its own storage into its output has to do so in every cycle, and must not keep what it
  finds there. Over a rebuild an id has to stay with its source, or the nodes have to be kept.
- +647 assertions, and each repair has one that fails on the code before it. The fuzz harness finds 21 of 22 faults
  planted in the graph and its nodes, and a suite the other.
- **Speed:** 108 of 120 rows within 0.002 %. `dhvani_buffer_mix()` takes 2.9 % more, a mixer node and a held path 1 %. The
  cycle that takes in a graph built again takes less than half of 2.12.3's.
- **Checked on x86_64,** and the changed suites as aarch64 code under qemu. No real device was played or recorded through.

**2.12.3** — **Latency compensation, applied for each connection** (ADR 026, new; ADRs 003, 005 and 019 amended), the
fourth release of the 2.12.x mixer line. No signature, dependency or toolchain changes.
- **`dhvani_graph_proc_set_compensation(proc, 1)`:** every path waits for the latest where they meet. Off in a new
  processor, and then the output has the bits it had.
- **`dhvani_plan_connection_delay(plan, from, to)`,** beside `dhvani_plan_compensation_delay()`, whose one delay a node is
  wrong for a node that feeds two paths. That one stays as rust-old has it.
- **A recompile that moves no latency is not heard,** since a node in both plans keeps its past output.
- **For** a host with a late node beside a dry path. None has used it.
- +107 assertions. 135 mutants: 127 caught, 5 equivalent, 3 that nothing can observe in a test. The fuzz harness
  checks graphs that change while they play.
- **Speed:** 114 of 118 rows unmoved; graph rows take 0.05 % more at the most. A held stereo block costs 5.7 k
  instructions.
- **Checked on x86_64,** and the graph suites as aarch64 code under qemu.

**2.12.2** — **A noise gate with attack, hold and release, and its node** (ADR 025, new), the third release of the
2.12.x mixer line. No existing function, output, dependency or toolchain changes.
- **`dhvani_gate_*`:** a tone over the threshold comes through whole, where `dhvani_dsp_noise_gate()` cuts it at
  every zero crossing. Hysteresis, a range, one gain for all channels, exactly 1 when open. The old
  call stays, for parity.
- **For** aethersafta, which gates every source. It is not ported yet, so it has not used it.
- +191 assertions. 193 mutants: 183 caught, 10 equivalent. The fuzz harness checks random gates against a model.
- **Speed:** all 116 rows execute 2.12.1's instructions. The gate takes a third of the compressor's when open,
  and half while its gain moves.
- **Checked on x86_64,** and the gate's and the nodes' suites as aarch64 code under qemu.

**2.12.1** — **A mixing desk out of graph nodes** (ADR 024, new), the second release of the 2.12.x mixer line. No
signature, dependency or toolchain changes.
- **Nodes for a mixer's parts:** input (a queue that takes blocks of any length), gain, pan, both EQs, de-esser,
  delay, reverb, mixer, level meter and peak meter. 0 bytes a cycle.
- **Gains and pans glide:** one that is set moves across the next block, and nothing is rebuilt.
- **For** aethersafta, whose graph these nodes make up. It is not ported yet, so it has not used them.
- **An old fault fixed:** `crossfade` of two buffers whose headers lied alike gave a header that lied too. The
  fuzzer found it, and 2.12.0 has it.
- +197 assertions. 147 mutants: 146 caught, 1 equivalent. The fuzz harness checks random desks against a model.
- **Speed:** 110 of 112 rows within 0.02 % of 2.12.0; `copy_into` takes an eighth of the instructions. A desk of
  four sources and 39 nodes takes 12 % more than the calls it stands for.
- **Checked on x86_64 only.**

**2.12.0** — **Mixing into the caller's buffer, ramped gains, and a delay's live settings** (ADR 023, new;
ADR 005 amended), the first release of the 2.12.x mixer line. No existing function, output,
dependency or toolchain changes.
- **Seven calls on a buffer the caller owns,** at 0 bytes: `clear`, `copy_into`, `add_into`, `mix_into`, and
  the ramps `apply_gain_ramp`, `add_into_ramp` and `mix_into_ramp`. A constant gain gives the bits of
  `apply_gain()` then `mix()`; a ramp is exactly its target at the block's last frame. A refusal leaves
  the destination alone.
- **`dhvani_delay_set_feedback` / `_set_mix`,** clamped as `new()` clamps; a NaN is refused.
- **For** aethersafta, which mixes and clones every block (16.4 KB a call), and shruti, which rebuilds its
  delay (3.8 MB). Neither is ported yet, so neither has used them.
- +97 assertions. 68 mutants: 65 caught, 3 equivalent. The fuzz harness checks random mixes against a
  sum worked out one sample at a time.
- **Speed:** all 106 rows within 0.01 % of 2.11.7. Four stereo sources mixed at a gain each take 44.6 k
  instructions a 512-frame block, and 300.8 k while every gain is moving.
- **Checked on x86_64 only.**

**2.11.7** — **The last repairs from the review of 2.11.4: sizes, MIDI, tests and text** (ADRs 005,
009, 013 and 014 amended). Every finding of the [ledger](review-2.11.4.md) is closed. No public
function, dependency or toolchain change.
- **One maximum** for channels (`DH_MAX_CHANNELS`, 1,024) and rates (`DH_MAX_SAMPLE_RATE`), refused by
  every constructor and every `set_sample_rate`. `44100.0` passed for `44100` no longer makes a
  silent processor. The graphic EQ's calls take the 0 its constructor answers, for jalwa's sake.
- **Moved numbers:** the tempo's confidence is measured (it was always 1), the loudness range is EBU
  Tech 3342's, and `spp_to_samples` answers on the tick grid.
- **A 4× speed-up loses no sound:** the vocoder's frames are twice as dense below a ratio of 0.5, at
  twice the work.
- **MIDI:** a malformed SysEx packet drops its message, the clock follower places a cue, and notes held
  "until stopped" are active.
- **A fuzz harness** (`tests/dhvani.fcyr`) replaces the empty one. It found two faults the review had
  not: the level meter looping over a buffer with no channels, and three processors writing past a
  buffer whose frame count is hugely negative.
- **Ordinary audio keeps its bits,** hashed against 2.11.6 for the processors and offline calls
  touched, but for the changes above.
- +323 assertions, and each repair has a group that fails, crashes or never ends on 2.11.6. 204
  mutants: 196 caught, 8 equivalent.
- **Speed:** 101 of 106 rows are within 0.5 % of 2.11.6, and 82 of 2.11.4, the review's baseline.
- **Checked on x86_64 only.** No real device was played or recorded through.

**2.11.6** — **The second repairs from the review of 2.11.4: values, state and live paths** (ADRs
005, 010 and 019 amended). 31 findings of the [ledger](review-2.11.4.md). No public function,
dependency or toolchain change.
- **NaN parameters** are refused, or answered with 0, by the calls the 2.7.2 sweep missed. The
  CHANGELOG lists them; a consumer that ignores what `pan_new`, `lfo_new` or `env_new` answers has
  to look.
- **One bad sample costs its own block at the most:** the FDN, `process_sample` on the biquad and
  the SVF, the noise-shaped dither, the gain smoother, and finite samples too large to square in
  the meter, the dynamics and the convolver. A click is not the denoiser's noise floor any more.
- **No old audio:** a channel that leaves the stream and returns, a compressor at a ratio of 1, an
  SVF whose design could not be used, and the pitch node at another stretch all start afresh.
- **Moved numbers:** the level meter's peak hold is never under the peak, and the dynamic range
  leaves silent channels out.
- **Live paths:** `eq_set_params` with the same band count, and the level meter's `process`, allocate
  nothing.
- **Ordinary audio keeps its bits:** every changed module gave 2.11.5's output, hashed, on mono,
  stereo and three-channel test signals, but for the peak hold.
- +156 assertions, each new group failing on 2.11.5. 93 mutants, all caught.
- **Speed:** 89 of 106 rows are within 0.5 %. The per-sample biquad and SVF calls take 13–14 % more
  instructions.
- The ledger's last part followed in 2.11.7.

**2.11.5** — **The first repairs from the review of 2.11.4** (ADR 005 and ADR 013 amended;
[`review-2.11.4.md`](review-2.11.4.md) is the ledger). No public function, dependency or toolchain
change.
- **The review** read the whole engine for the first time since 2.3.3: all 1,268 public functions,
  8 P-1, 49 P-2 and 66 P-3 findings, and a gap analysis that re-ranked the roadmap.
- **Fixed, wrong output on ordinary input:**
  - EBU R128 loudness read 3.95 LU low in stereo and 0.95 in mono. `normalize_to_lufs` applies
    that much less gain now;
  - spectra, chroma and key of a stereo buffer were of the interleaved samples read as one
    channel. They are of the channels' mean;
  - the noise reducer's first and last hop peaked at up to 190 on noise of 0.05;
  - a delay under one sample played the whole ring's length;
  - `spp_from_clock` was a sixteenth low on some exact boundaries, and the clock follower read
    clocks stamped by block at half their tempo.
- **Fixed, aborts and memory:** long recordings through three converters and `routing_apply`;
  refused allocations, which `resample_sinc` and `crossfade` had written past; frame counts that
  wrap, `capture_read`'s 1 GiB into 4 KiB among them; and `convolve_multiband` with a NaN mix.
- +143 assertions, each new group failing on 2.11.4. 64 mutants: 59 caught, 2 equivalent, 3
  redundant checks removed.
- **Speed:** 100 of 106 rows execute the same instructions. R128 takes 25 % fewer, the noise
  reducer 42 % more on a 4,096-frame block, the delays 1.6–2.6 % more.
- The ledger's other findings followed in 2.11.6 and 2.11.7.

**2.11.4** — **A maintenance release on cyrius 6.7.24**, with all 18 dependencies moved. No
public function added, removed or changed in signature.
- **Fixed:** what dhvani keeps in a global (the FFT twiddles, the pitch shifter's kernel, the
  MPE responder's message, the device scratch) no longer comes from the caller's allocation
  scope. After such a scope was taken back, or `alloc_reset()`, 2.11.3 gave wrong values,
  crashed, or wrote over the caller's memory. `dh_keep_alloc` (error.cyr) is the one way in.
- **The AVX2 gate is the stdlib's** `simd_has_avx2()`, which checks the OS state since cyrius
  6.7.19. dhvani's own CPUID and XCR0 code (2.4.0) is gone.
- **A consumer needs cyrius 6.7.23 or newer** (hisab 3.6.0). The bundle includes its two
  extra stdlib leaves, `freelist` and `simd`, and `dist/dhvani.deps` names them.
- **Speed against 2.11.3 on cyrius 6.7.18:** 31 % fewer cycles in the middle row of 106. The plain
  gain is slower on a shared core, by where its code lands (BENCHMARKS.md). The same-size PCM
  decoders multiply instead of dividing: the same bits.
- **Output:** bit-identical to 2.11.3 on x86_64 wherever it was compared. On aarch64 what takes a
  gain or a time constant from `f64_exp` can move in its last bits, since cyrius rounds it better
  there: the peaking and shelving filters, the dynamics, the formant-keeping pitch shift. The
  CHANGELOG has the measured table.
- `LICENSE-CMUDICT` ships beside the program.
- **Not done:** the review and gap analysis the roadmap schedules next.

**2.11.3** — **The 2.11.x close-out sweep** (ADRs 016, 021 and 022 amended), the last
release of the 2.11.x formats line.
- **Three read-only audits** (DoP, ambisonics, the G.711 extras), each claim proved by a
  probe on the 2.11.2 bundle.
- **Fixed, P-1:** an ambisonic direction vector under about 1e-154 gave wrong gains. Any
  finite vector but 0 now normalizes exactly; inside [2^-500, 2^500] the bits are 2.11.2's.
- **Fixed, P-2:**
  - huge or tiny valid vectors were refused;
  - an in-place ambisonic decode was accepted but wrong;
  - a refused DoP write could grow the module scratch by up to 2 GiB;
  - DoP detection read a byte before it checked the channel count.
- **Found sound:** DoP's core against the standard, MPD and squeezelite; the ambisonic
  math; the G.711 concealment against `lowcfe.c` on 7,300 random scenarios; and the
  transcoding tables. Text was corrected in all three ADRs, among them a false clamp claim
  in 2.11.2's own amendment.
- 22 mutants of the changed lines: 20 caught, 2 equivalent by design. No
  measurable cost (A/B: the decoder moved with an unchanged row).
- **Every line scheduled on 2026-12-01 has shipped.**

**2.11.2** — **G.711 extras** (ADR 016 amended), the third release of the 2.11.x line.
- **µ-law ↔ A-law transcoding by Tables 3 and 4**, octet to octet and in buffer form. The
  tables align the laws by their load capacities (1.985 units per unit, not G.191's 2), so
  they are not decode-then-encode. The test reproduces them from that rule, but for the one
  departure Note 2 names.
- **§3.2 zero suppression** for µ-law links that must not carry the all-zero octet.
- **Appendix I packet-loss concealment** (`dhvani_g711_plc_*`): 10 ms frames of 16-bit
  samples, 3.75 ms of delay. It is the Appendix's `LowcFE` (the STL's `lowcfe.c`) in double
  precision, bit for bit against a transcription of it on five signals and loss patterns,
  and against the Appendix's delay, pitch-range and fade statements.
- 82 mutants: 73 caught, 9 equivalent. The first run's one gap (the correlation's energy
  floor, which only a quiet history shows) is closed.
- About 10 ns an octet to transcode; 1.25 µs per received 10 ms frame and about 13.5 µs
  for a loss's first frame to conceal. Not tried on a live VoIP stream here.

**2.11.1** — **Ambisonic channel layouts** (ADR 022), the second release of the 2.11.x line.
- **`src/ambisonics.cyr`:** AmbiX (ACN order, SN3D, x front / y left / z up) at orders 0–7:
  trig-free harmonics, exact at the poles; a ramped encoder for moving sources (overwrite or
  mix onto a bus); a ramped rotator (Ivanic–Ruedenberg bands; matrix, yaw / pitch / roll and
  head compensation); sampling decoders with basic, max-rE or in-phase weights; SN3D ↔ N3D
  and first-order FuMa conversion.
- **The roadmap's "higher orders on the same layout" is shipped,** not deferred: all three
  operations are general in the order, and each has an exact identity tested at every order
  (addition theorem, quadrature orthogonality, rotate(Y(d)) = Y(R d), t-design energy and
  r_E).
- **Cross-checked** against goonj's closed forms (orders 0–3) and its B-Format stereo decode.
  120 mutants: 116 caught, 2 equivalent; 2 more found dead code, now removed.
- About 50 µs to encode, 440 µs to rotate (order 3) and 220 µs to decode (order 2 to 12
  speakers) per 512-frame block. Not decoded on real speakers or a head tracker here.

**2.11.0** — **DSD over PCM (DoP)** (ADR 021), the first release of the 2.11.x formats line.
- **`src/dop.cyr`**, from the DoP open standard v1.1: a packer for both of its methods
  (STD, 0x05 / 0xFA, one PCM channel per DSD channel; PAIR, 0x06 / 0xF9, a PCM pair per DSD
  channel for 176.4 kHz links) into `(24, 3)`, S24_LE or S32_LE words. It keeps the marker
  phase and partial frames across calls, so any block cut packs as the whole; 0x69 idle
  frames keep a DAC locked through a pause and flush a stream's tail.
- **The receiver is section 4's two rules:** detect from the first 32 frames; unpack until
  the first frame missing its marker.
- **`dhvani_playback_write_dop` / `_idle_dop`** check the packer against the device's
  storage layout and channel count before packing, then write every frame.
- **Checked** against frame vectors written by hand from the standard, MPD's `DsdToDop`
  loop and squeezelite's silence word. 86 mutants: 83 caught, 3 equivalent.
- 5.6 ms to pack a second of stereo DSD64 and 4.2–4.5 ms to unpack it (0.6% and 0.5% of
  real time).
  Not played on a DoP DAC (none here); the glue runs against vani's fake handle.

**2.10.3** — **The 2.10.x close-out sweep** (ADRs 008, 009 amended), the last release of the
2.10.x phase-vocoder line.
- **Four audits** of the line: the lock and formants sound (doc wording aside); 2.10.1's
  transients sound only where its tests looked. Five P-1s fixed: an endless re-take of one
  attack (silence, offline 0), debts never paid back, attacks off the grid by up to 25 ms,
  the input's end lost after `finish()`, and a reset of every bin that dipped steady tones
  by up to 18 dB.
- **Transients rebuilt** (a user decision, 2026-12-03): the gap between attacks; the move
  counts the deviation; moves up to 1.5 windows back, holds while the frames hold the
  attack; every move and setting change re-plans the payback; only the regions that rose
  are reset, the rest carry on; the detector scores against a frame a hop back with a
  SuperFlux maximum filter (no false transients on noise or a 3% vibrato at 512–8192).
- **Real-input transforms** (a user decision, 2026-12-03): every frame's transforms at half
  the butterflies; the output moves by rounding only (−257 dB). The vocoder is
  22–33% faster than 2.10.2.
- +76 assertions; every sweep check fails on 2.10.2. 63 mutants: 58 caught, 4 equivalent, 1
  redundant check removed.

**2.10.2** — **Formant preservation for pitch shift** (ADRs 008, 009 amended), the third
release of the 2.10.x phase-vocoder line.
- **Each frame's bin k scaled by A(p · k) / A(k)** before the read-back moves it to p · k,
  A the frame's envelope: Rubber Band R3's cepstrum, liftered to quefrencies under
  1/650 s, floored 1e-8 under the loudest bin, the ratio held within 1/60 .. 60. Locked
  channels share one envelope (their summed magnitudes'), so a downmix still holds.
- **Measured** on a vowel (the formants of /a/) at pitches of 100–300 Hz and shifts of
  0.5–2: its harmonics within 2.2–3.6 dB RMS of the envelope (6.4 an octave down from
  300 Hz), against 9.2–14.4 dB without. A lone partial is its own envelope and drops (to
  −35.6 dB), so it suits voices and dense spectra.
- **Opt-in:** `dhvani_stretcher_set_formants`, and `DH_PV_OPT_FORMANTS` in the offline
  `*_opts` calls. No latency, no state; at pitch 1, or off, the output is 2.10.1's bit for
  bit.
- **The 2.10.1 transient tests' grid is corrected** (test-only): it scaled the lag of a
  threshold-found attack by the ratio, which over a bed made a false pre-echo, and on a
  kick hid its (r − 1) × 0.9 ms offset. Re-measured over 10 noise realizations.
- +68 assertions. 52 mutants: 48 caught, 4 equivalent. Off, the vocoder is within noise
  of 2.10.1; on, a pitch shift costs 54–58% more (two FFTs a frame).

**2.10.1** — **Transients kept as played** (ADRs 008, 009 amended), the second release
of the 2.10.x phase-vocoder line.
- **A streaming detector:** on the channels' summed magnitudes, the share in bins that
  rose 3 dB, against Rubber Band's real-time rule (over 0.35 and 1.1 × the last frame's,
  50 ms apart). Rubber Band's plain count took 25 false transients in 2 s of a steady
  sine; the share takes 1.
- **At a transient:** a phase reset, the frame moved so its attack plays on the grid, and
  4 frames held at ratio 1; the frames after pay the time back (≥ 8 steps, hops of ½–1
  window). The onset takes two looks: the energy's centre in the frame that fired, then
  the first rise in a frame centred there (the risen bins back in time). One look put
  attacks 5–9 ms early over a noise floor, or 2–5 ms late from a centred frame.
- **Measured:** attacks keep the input's envelope (within 0.06 on bursts) and land within
  0.15 ms of the grid, 0.7 ms under beds and noise floors, with no pre-echo; off, 0.5–0.96
  off and 1.6–4.9 ms early.
- **Opt-in** (a user decision, 2026-12-03): `dhvani_stretcher_set_transients`, and the
  offline `dhvani_time_stretch_opts` / `dhvani_pitch_shift_ratio_opts` with
  `DH_PV_OPT_TRANSIENTS` (and `DH_PV_OPT_LOCK`). Latency grows by 1.5 windows while on. Off,
  the output is 2.10.0's, bit for bit.
- +124 assertions. 65 mutants: 63 caught, 1 equivalent, 1 redundant guard removed. Off,
  the vocoder is within noise of 2.10.0; on, the detector costs 0.4–2.4% on steady input.

**2.10.0** — **An opt-in stereo phase lock** (ADRs 008, 009 amended), the first release
of the 2.10.x phase-vocoder line.
- **The lock:** the regions found once on the channels' summed magnitudes, each peak
  propagated from the channel loudest there, every channel's bins given that rotation.
  A channel that is a mix of the others comes out as that mix of their outputs, to
  −310 dB (2.10.3: this said the output's mix was the input's mix processed); unlocked it can be +2 dB off where the channels' partials overlap.
- **Off by default** (a user decision, 2026-12-03): the lock mangles a channel's partial
  within ~3 bins of a louder one in another channel (452 Hz beside 440 Hz: −18 dB).
  `dhvani_stretcher_set_channel_lock`, `dhvani_time_stretch_locked_win` and
  `dhvani_pitch_shift_ratio_locked_win` turn it on. The default output is 2.9.5's, bit
  for bit.
- +43 assertions. 38 mutants, 32 caught and 6 equivalent. The default path is within
  noise of 2.9.5, and the lock costs nothing measurable.

**2.9.5** — **The 2.9.x close-out: a P(-1) sweep** (ADRs 012, 013, 014, 015, 020 amended),
the last release of the 2.9.x MIDI line.
- **Four parallel audits** of the 6 files the line changed. Every finding was proven with a
  probe, and every fix has a `sweep_2_9_5` test that fails on the 2.9.4 sources.
- **The P-1:** the MPE Profile responder refused Set Profile On at level 7F (M2-102 §3.2's
  "highest possible"), so MPE was never enabled. It takes level 01 or 7F now.
- **The MPE Profile:** enabling it starts its zone fresh; Set On over it disables first
  (two reports); CC120 passes on members; an upper zone's MCM beside it is taken;
  `rx_set_mono` and `rx_set_zone` stop the zone's notes. A Mode 4 retrigger with no idle
  voice takes the held note's own voice.
- **SysEx:** a SysEx8 end with byte count 15 aborts; another UMP on a SysEx7's group ends
  it (new `ump_sysex_rx_other`).
- **MIDI sync:** MTC sample rates 1 .. 768,000 (2^62 divided by zero); the follower refuses
  non-data bytes; the cue Specials' time and events; generators refuse a block past
  `VEC_CAP_MAX` messages.
- **SMF and clips:** whatever parses writes (the cap counts `write()`'s events);
  `from_clip` refuses out-of-range fields and negative positions; the tempo map and
  `clip_merge` are no longer quadratic; `to_clip`'s key tables are kept per file.
- +225 assertions. 149 mutants, all caught but 8 equivalents (6 of them performance
  guards). A Mode 4 note-on is about 40% cheaper, strict SMF parsing about 2% dearer; the
  rest is within noise of 2.9.4.

**2.9.4** — **MIDI-CI** (ADR 020, new; ADR 015 amended), the fifth release of the 2.9.x
MIDI line.
- **A MIDI-CI 1.2 codec** in `src/midi_ci.cyr`:
  - writers for every discovery and profile configuration message;
  - one reader (`ci_read` into `DhCiMsg`), with version 1 / later rules and NAK-able
    version errors;
  - MUID and profile ID helpers.
- **The MPE Profile:**
  - `mpe_rx_profile_on` / `_off` enable the profile's zone: manager channel 1,
    sensitivity 48 set on the manager, MCM and CC124–127 ignored, `rx_set_mono`;
  - `ci_mpe_respond` answers profile inquiries, details (channels and features: pitch
    bend, channel pressure and CC74, no bipolar alternatives) and Set On / Off.
- +275 assertions (`tests/midi_ci.tcyr` 225, a new suite; mpe +50). 96 mutants, all
  caught. The MPE paths are within noise of 2.9.3. Answering a details inquiry takes
  316 ns.

**2.9.3** — **SysEx content** (ADR 014 amended), the fourth release of the 2.9.x MIDI
line.
- **The UMP Mixed Data Set:**
  - `ump_mds_encode_into` writes a set in chunks of up to 57,316 bytes;
  - the assembler takes statuses 8 and 9, keyed by (group, MDS ID), with chunk order,
    abort (chunk 0) and streaming (count 0);
  - `ump_mds_msg_*` give a completed set's header fields;
  - the valid-byte count is read as the spec words it, packet bytes with the header;
    cmidi2 differs.
- **The universal SysEx catalogue:** `sysex_universal_read` (a payload's header) and
  `sysex_universal_name` / `_group`, which name every message in the MMA's table.
- **Device inquiry:** identity request and reply writers and readers (`DhSysexIdentity`).
- **16-bit MfrIDs:** `sysex_id_to_ump` / `_from_ump`.
- +148 assertions (sysex, 252). 66 mutants, all caught. The SysEx
  paths are within noise of 2.9.2. A 64 KB data set encodes and reassembles in 1.37 ms.

**2.9.2** — **UMP system messages** (ADR 013 amended), the third release of the 2.9.x
MIDI line.
- **The system messages as UMP words:** `ump_system_word` / `ump_system_read` (message
  type 1; the reader ignores reserved bytes), `midisync_spp_ump`, and `mtc_qf_to_ump`,
  which turns either quarter-frame generator's bytes into words in place.
- **UMP followers:** `clockfollow_ump` and `mtc_follow_ump` follow a chosen group (UMP spec
  §7.6.1). Each word goes through the byte path, so both transports behave the same.
- **The SysEx MTC readers take a payload** (`*_read_payload`): the bytes between F0 and
  F7 that both SysEx assemblers give.
- +76 assertions (midi_sync, 326). 46 mutants, all caught. No benchmarked path
  changed; a UMP clock word costs 55 ns against 39 ns for the byte.

**2.9.1** — **MIDI 1.0 gaps** (ADRs 013 and 015 amended), the second release of the 2.9.x
MIDI line.
- **MIDI Modes 3 / 4** in the MPE receiver.
  - CC126 / 127 count on an instrument's basic channel: a zone's lowest member (ignored on
    its manager or another member), or a non-MPE channel on its own.
  - Mono On with M makes the first M channels monophonic. Both mode messages release the
    instrument's notes.
  - A Mode 4 note-on stops the held note, by retrigger (default) or legato
    (`rx_set_legato`).
  - Program change and bank select pass to the caller on a Mode 4 member, and CC124 / 125
    are ignored in a zone.
  - New: `rx_is_mono`, `tx_basic` and `mode_write`.
- **CC96 / 97 step RPN 0 a semitone at a time,** held to 0..127, keeping the cents, and
  zone-wide on a member. RP-018 is not public; the rule is TiMidity++'s.
- **MTC in reverse.**
  - `mtc_qf_reverse_into` walks the forward quarter-frame grid down: pieces 7..0, with
    piece 0 on the coded frame.
  - The follower takes either direction and reports it (`mtc_follow_direction`).
- **MTC user bits and cueing.**
  - `mtc_user_bits_write` / `_read`.
  - Cueing: `mtc_cue_write` (set-up), `mtc_cue_rt_write` (real time) and `mtc_cue_read`
    into a `DhMtcCue`; `mtc_cue_to_samples` gives a cue's sample.
- **Fixed:** the full-frame writer refuses a device past 7 bits; it masked it to another
  device.
- +245 assertions (mpe +115, midi_sync +130). 87 mutants: 85 caught, 2 equivalent (kept
  checks). The changed paths are within noise of 2.9.0. A Mode 4 note-on costs about
  340 ns, a legato one 130 ns, and a reverse MTC block 118 ns.

**2.9.0** — **SMF extras** (ADR 012 amended), the first release of the 2.9.x MIDI line.
- **A lenient reader** (`dhvani_smf_parse_lenient`) salvages broken files.
  - A file the strict reader accepts reads the same, with no repairs.
  - Otherwise a track ends at its first unreadable event and keeps the events before it,
    as midly does. Smaller faults are repaired in place: data bytes over 127 read as 127,
    as mido's `clip` does; running status carries over metas; system messages and bad
    metas are dropped; tracks past the declared count are read.
  - Each kind of repair is a `DH_SMF_FIX_*` bit (`dhvani_smf_repairs`).
- **Per-track tempo maps for format 2.**
  - The `track_*` time functions work for any format; `track_to_clip` converts one track.
  - The file-wide functions refuse a format-2 file with a ppq division
    (`DH_SMF_ERR_FORMAT` / NaN).
- **The clip keeps pitch bend, pressure and program changes** as `messages`
  (`DhMidiEvent`s), with adders that check their ranges, a range query, and the
  `DhMidiEvent` payload getters. `to_clip` keeps them and `from_clip` writes them.
- **Changed:**
  - a known meta longer than defined is read, as the spec says;
  - `from_clip` writes CCs before the note-ons at a shared tick, so a bank select precedes
    its program change;
  - `to_clip` orders simultaneous notes by their note-ons and builds the clip by stable
    sort: 16 tracks × 3,000 notes took 38 s, and take 0.14 s.
- +223 assertions (smf +164, midi +59). 68 mutants: 66 caught, 2 equivalent (redundant
  tick checks removed; a map rebuild's truncation kept). Parse and write are within noise
  of 2.8.3; `to_clip` on one track costs 8% more (its second pass), lenient reading of a
  valid file costs one parse.

**2.8.3** — **The 2.8.x close-out: a P(-1) sweep** (ADRs 003, 005, 009, 010, 011, 017,
018, 019 amended), the last release of the 2.8.x live-path line.
- **Four parallel audits** of the 8 files the line changed. Every finding was proven with a
  probe, and every fix has a `sweep_2_8_3` test that fails on the 2.8.2 sources.
- **A pitch raise glides in** (a user decision, 2026-12-02). A raise the input in hand could not
  cover left silence in the real-time pitch shift (since 2.4.1): up to 0.85×
  `latency_frames()`. The span already made now plays at a rate between the old and the
  new pitch, or at the old one. Lowerings and covered raises take 2.8.2's path.
  - `latency_frames()` at pitch 1 counts the read-back's 16 taps (1,041 at window 1024).
  - `dhvani_stretcher_output_delay()` is new.
- **The pitch node reports its real delay** (`output_delay()`): a pitch change makes the
  plan stale. It reports 0 at stretch ≠ 1, and holds through the drain. The multiband
  node asks its latency live. Node latencies are clamped to `VEC_CAP_MAX`.
- **Leaving a bypass restarts the processor** (a user decision; an ADR 005 divergence for
  the rust-old ports).
  - Every processor with its own bypass now starts from fresh-stream state instead of
    replaying what froze. That is the biquad, SVF, compressor, limiter, de-esser, delay,
    modulated delay, reverb, parametric and graphic EQ, and multiband compressor. The
    denoiser keeps its noise estimate.
  - A graph node leaving the graph's bypass restarts its processor through a new reset
    hook.
  - Steady-state output is unchanged, bit for bit.
- **The residuals are closed.** Every IIR halfband stage reads a non-finite sample, or
  one at or above 2^512, as 0, so no section can overflow. That ends the halving's
  overflow and the min-phase oversampler's NaN spread. `output_frames` no longer
  overflows either.
- **The low-latency plan:** the halfband design without cancellation near half the rate,
  where it gave NaN; an overflowed allpass section cleared at that sample.
- **The streaming resampler:**
  - `process()` takes a block whole or refuses it;
  - a refused `new()` keeps only its plan;
  - the stage FIFOs are sized without the lookahead;
  - a frame limit replaces i64 overflow.
- **The oversampler** refuses a buffer rate above 768 kHz.
- +205 assertions. 106 mutants: 105 caught (9 of them after tests were added), and 1
  equivalent line deleted.

**2.8.2** — **Graph-node forms** (ADR 019; ADRs 003, 005, 009, 010, 011, 018 amended), the
third release of the 2.8.x line.
- **Live node state.** A node may answer latency and finished through query functions,
  asked each time, as rust-old's `AudioNode` methods are. A bypassed node reports latency
  0. `dhvani_plan_is_stale()` says when a compiled plan's latencies no longer hold.
- **Node forms** (`src/graph_nodes.cyr`): compressor (plain and keyed), limiter, saturator,
  convolution, denoiser, the oversampler with its stage, and the real-time pitch shift.
  Each equals its processor run directly, bit for bit, at 0 bytes a cycle.
- **The pitch shift's latency** is the delay primed into it (frames in minus frames out).
  Pitch changes from +24 to −24 semitones kept it; a reset re-primes.
- +111 assertions; 25 mutants, 24 caught, and the survivor showed a redundant check, now
  removed.

**2.8.1** — **Low-latency filter options** (ADRs 017, 018 amended), the second release of
the 2.8.x line.
- **The oversampler: `new_min_phase()`.** Elliptic IIR allpass halfbands
  (`dh_rsm_iir_halfband`) to the same spec. 4 frames of delay at 2× GOOD, against 79;
  `dc_delay()` exact at 0 Hz; about half the cost.
- **The resampler: a low-latency plan.** IIR halfbands around a short fractional stage
  between oversampled rates (`src/resample_mp.cyr`).
  - Offline `dhvani_resample_multistage_min_phase`, the oracle of the streaming
    `dhvani_resampler_new_min_phase`, bit for bit.
  - Lookahead 5 frames at 48 ↔ 44.1 kHz GOOD (against 85), 78 at 768 → 44.1 kHz
    (against 1,827).
  - The oversampler's spec: the passband A dB clean, the transition band not covered.
- **The multiband crossover: `new_low_delay()`** (ADR 011 amended). The linear-phase
  split with its lowpasses centred early, so the bands still sum to a pure delay, now
  256 + `delay` frames. Isolation is what it costs: −60 dB at a 2 kHz crossover for 8 ms,
  against −137 dB for 16 ms.
- **Tried and dropped:**
  - a cepstral minimum-phase fractional kernel: a stopband plateau folds onto DC;
  - a minimum-phase FIR multiband crossover, which cannot sum flat.
- +151 assertions; 54 mutants, 53 caught and 1 equivalent guard. Linear-phase paths give
  the same bits as 2.8.0.

**2.8.0** — **The streaming resampler** (`src/resample_rt.cyr`, ADR 017 amended), the
first release of the 2.8.x live-path line.
- **`DhResampler`:** a fixed source → target rate, live, in blocks of any size.
  - API: push / pull / process, prime, finish, reset.
  - Lookahead `latency_frames()`. After `prime()`, `process()` writes exactly
    ceil(N · target / source) frames in all after N in.
  - 0 bytes per call.
- **Its output is `dhvani_resample_multistage`'s, bit for bit,** for any block sizes;
  primed, it is a pure delay of it.
  - Both paths now run one plan, `dh_rsm_plan`. The offline output is unchanged bit for
    bit.
  - The streaming stages are new per-frame code, so the offline functions stay the
    oracle.
- A 512-frame stereo block at 44.1 → 48 kHz costs 0.91 ms (8% of real time); a second
  streamed costs less than the offline call.
- +66 assertions (`tests/resample_rt.tcyr`, 65); 28 mutants, all caught or resolved.

**2.7.2** — **Hardening: what the 2.7.1 docs pass found** (ADR 005, 2.7.2 section).
- Each report was checked against the code and the oracle, and each class swept for every
  member.
- **Fixed:**
  - eight result accessors and six buffer walks that could reach `vec_get`'s `exit(1)`;
  - `analyze_dynamics` dividing by a frames field past the storage;
  - NaN parameters through a clamp. Setters refuse them, constructors return 0, and a
    non-finite filter design is a pass-through;
  - the de-esser's NaN-accepting `validate`;
  - the modulated delay reading its raw feedback and mix;
  - non-finite values persisting in the convolution, the gain smoother, the oscillator and
    the LFO;
  - negative MIDI route bounds.
- **Oscillator and LFO phases wrap at any frequency** (user decision; this reverses the
  2.3.2 pin of the oracle's runaway square). Below the sample rate the output is the same
  bits.
- **Kept at parity:** ADSR with an infinite stage time (already the oracle's behaviour).
- **For 2.8.2:** graph nodes must report a changed latency.
- +141 assertions. Of 50 mutants, 44 were caught; the 6 survivors were resolved (checks
  folded, a line dropped, a test added). The 25 re-run and wrap mutants were all caught. Finite,
  in-range input gives the same bits as 2.7.1.
- **Bench:** guards cost ±1 ns per sample (within noise). A biquad redesign costs 6 ns
  more (+5%).

**2.7.1** — **The 2.6.3 sweep's untaken refactors and the docs debt.**
- **Refactors:** each kept only with bit-identical output and a win in an isolated bench
  A/B.
- **Kept:**
  - the stretcher's accessor hoist, which leaves the offline vocoder 1–4% faster than
    2.6.3, where 2.7.0 had made it 3–5% slower;
  - the halfband stages' interior / edge split (−18% decimating, −9% interpolating);
  - the denoiser's locals (1–2%);
  - the clock follower's running sum (4.3×);
  - a single-pass MPE Reset All Controllers (5.4×);
  - direct G.711 i16 loops (−7%).
- **Dropped:** the multiband FIR single scrub, which showed no win in isolation.
- Three bench rows and 12 assertions are new; the assertions cover fast paths the
  mutation check found unreached.
- **Docs debt:** all 463 fns the docs check flagged now have a doc comment, so
  `cyrius audit` passes whole for the first time. Every release keeps it so.
- No behaviour, dependency or toolchain change.

**2.7.0** — **Window-sized scratch for the offline phase vocoder** (ADRs 008, 009), the
first release of the 2.7.x debt line.
- `dhvani_time_stretch*` / `dhvani_pitch_shift*` now drive the real-time stretcher's
  engine. Their scratch is one window per channel, where it was output-long. For 2 s of
  stereo at ×4 a pitch shift allocates 2.02 MB (12.85 MB before), 1.41 MB of it the
  output.
- The output is bit-identical to 2.6.3, checked against the old whole-buffer loop kept in
  `tests/stretch.tcyr`. The one exception is pitch exactly 1, which now returns the
  stretch's own samples, as the real-time path already did (≤ 1.1e-16 apart).
- The offline calls are 3–5% slower. About half of that is the per-sample input accessor,
  which 2.7.1 hoists.
- No dependency or toolchain change.

**2.6.3** — **The 2.6.x close-out.** Three ADR 005 fixes, plus a P(-1) sweep of the 19 files
changed since 2.3.3: five parallel audits, every claim probed, and every fix with a
regression test that fails on 2.6.2.
- **ADR 005:**
  - u8 NaN is silence;
  - `resample_sinc` windows its kernel right when downsampling;
  - exact resampled lengths;
  - the compressor and limiter refuse the Inf / NaN parameters and rates that latched
    them.
- **P-1:**
  - a heap overflow in `resample_multistage` near the vec cap;
  - oversampler allocation and top-buffer swap crashes;
  - stuck zero-length notes and unreadable VLQs in SMF;
  - the stretcher's `finish()` after a tempo change with a backlog;
  - the clock follower one clock ahead and confused by pauses;
  - a tick generator that never returned.
- **P-2 / P-3:**
  - O(n²) SMF paths (8 s → 5 ms on a 60 KB hostile file);
  - MTC overflow hangs;
  - NaN in the oversampler's histories and the vocoder's phases;
  - the denoiser after an overflow;
  - the STFT's 32 MB window;
  - MPE's null voice;
  - SysEx's double count, and error returns.
- No dependency or toolchain change.

**2.6.2** — **Oversampled DSP** (`src/oversample.cyr`, ADR 018).
- **`DhOversampler`:** streaming 2× / 4× with up / down / process(fp, state), on 2.6.1's
  halfbands. Its latency is a whole number of frames, and it allocates nothing per block.
- **`DhSaturator`:** tanh with a drive.
- **Measured:** a clipped 9 kHz tone's 17.1 kHz alias falls from −17 dB to −155 dB at 2×.
- No dependency or toolchain change. The planned 2.6.x items are done.

**2.6.1** — **High sample rates** (`src/resample_hq.cyr`, ADR 017).
- **`dhvani_resample_multistage`:** halfband ÷2 / ×2 stages plus at most one exact-phase
  polyphase stage. Each quality has a stated spec (60 / 100 / 130 dB, flat to 0.80 / 0.90
  / 0.95 of the lower Nyquist), measured on tones from 8 kHz to 768 kHz.
- **At 768 kHz ↔ 44.1 kHz** it replaces the oracle sinc path's 31 dB alias rejection
  (GOOD) with at least 100 dB, at a fraction of the cost.
- **`tests/high_rate.tcyr`** pins loudness, biquad and SVF across 44.1 – 768 kHz.
- No dependency or toolchain change.

**2.6.0** — **G.711 and i8** (`src/g711.cyr`, i8 in `src/convert.cyr`, ADR 016).
- **G.711:** A-law and µ-law encode / decode on the 16-bit scale (as ITU-T G.191),
  with i16 and f32 buffer forms. f32 goes through the i16 rule, and a NaN is silence.
- **Checked** against a model of G.711 Tables 1a / 2a over all 256 octets and all
  65,536 inputs, plus the Recommendation's own milliwatt and §3.2 numbers.
- **i8 ↔ f32:** the i16 rule at 8 bits. Format codes `DH_FMT_I8` / `_ALAW` / `_ULAW`.
- **Allocation:** 0 bytes. No dependency or toolchain change.

**2.5.3** — **MPE** (`src/mpe.cyr`, ADR 015).
- **Zones:** the MCM (RPN 6) or `rx_set_zone`, with the spec's overlap rule (the newest
  zone wins), its 2 / 48 semitone range defaults, and notes released and controls reset
  on every channel that changes zone or role.
- **Per-note expression into voices:** each channel's pitch bend, pressure, CC74 and
  range are kept and written into the voices held on it. The manager's bend is added to
  each member note's pitch. RPN 0 on a member channel sets the range of the whole zone.
- **Sender:** a member-channel allocator following the spec's §3.2 rules, plus byte
  writers (MCM, RPN 0, expression, note setup in the §3.3.1 order).
- **Allocation:** 0 bytes after `new()`.
- No dependency or toolchain change. This completes the 2.5.x MIDI line.

**2.5.2** — **SysEx** (`src/sysex.cyr`, ADR 014).
- **MIDI 1.0:** a bounded receiver that lets realtime bytes through, aborts on any other
  status, and reports overflow once; plus a writer and manufacturer IDs.
- **UMP:** SysEx7 / SysEx8 encoders, and one fixed-slot assembler keyed by (kind, group,
  stream), so any interleaving is safe.
- **Allocation:** 0 bytes per byte or packet.
- No dependency or toolchain change.

**2.5.1** — **MIDI sync** (`src/midi_sync.cyr`, ADR 013).
- **MIDI clock** ticks come straight from an AudioClock's own beat position, at any block
  split.
- **Song Position Pointer.**
- **A byte-level clock follower:** tempo from the last 24 tick intervals, plus the song
  position.
- **MTC timecodes** at 24 / 25 / 29.97 drop-frame / 30, with exact integer sample
  conversion.
- **MTC messages:** quarter-frame generation and decoding, and the full-frame message.
- No dependency or toolchain change.

**2.5.0** — **Standard MIDI Files** (`src/smf.cyr`, ADR 012).
- **The reader** is strict and bounded at every step. Every prefix of a valid file is
  refused, and random mutants never crash.
- **The writer** is canonical: running status, one end of track, and `write(parse(x)) ==
  x`.
- **The tempo map** is merged from all tracks, and converts ticks to and from frames.
- **Clips** convert in both directions.
- No dependency or toolchain change.

**2.4.3** — **multiband extras** (ADR 011), which close the 2.4.x "Advanced DSP" line.
- **Linear-phase crossover:** windowed-sinc lowpasses on the partitioned convolver,
  telescoping into bands. Uncompressed it is a pure delay of 256 + (taps − 1) / 2.
- **Sidechain:** a twin splitter for the key, and `dhvani_comp_process_keyed`.
- **Band solo / mute.**
- **A graph-node wrapper.**
- The IIR path is bit-identical to 2.4.2. No dependency or toolchain change.

**2.4.2** — **streaming noise suppression** (`src/denoise.cyr`, ADR 010).
- **The noise floor:** minimum statistics per bin. The bias factor is calibrated on white
  noise, which leaves the floor estimate within 0.05 dB of the truth.
- **The gain:** a decision-directed Wiener gain, floored at the reduction set (20 dB by
  default) and shared across channels.
- **Real time:** in place, at any block size, a fixed N − 1 latency (1,023 samples at the
  default window), and 0 bytes per call.
- **Cost:** about 4% of a core for stereo at 44.1 kHz.
- No dependency or toolchain change.

**2.4.1** — **real-time time stretch and pitch shift** (`src/stretch_rt.cyr`, ADR 009).
- It is a push / pull stretcher. It allocates nothing after `new()` and takes tempo and
  pitch changes between calls.
- With fixed settings it equals the offline vocoder bit for bit, for any block sizes.
- `prime()` plus `process()` gives full blocks at a reported lookahead (2,049 frames at
  pitch 1, 46 ms).
- The pitch read-back is now table-driven, so the offline pitch shift is about 3× faster;
  offline stretch is bit-identical to 2.4.0.
- No dependency or toolchain change.

**2.4.0** — **time stretch and pitch shift** (`src/stretch.cyr`, ADR 008), the first item of
the 2.4.x "Advanced DSP" line.
- It is an offline phase vocoder with identity phase locking. Pitch shift is a stretch
  plus a windowed-sinc read-back.
- A stationary sine keeps its frequency to 3e-6 and its level to 0.6% at 0.25–4×.

Also in 2.4.0:
- The 256-bit SIMD gate applies the Intel SDM OS check that the stdlib skips
  (`dhvani_simd_avx2_usable`). This closes the SIGILL that qemu `-cpu max,-xsave`
  reproduced.
- The roadmap is reorganized into release lines (2.4.x – 2.x.x).
- No dependency or toolchain change.

**2.3.4** — the **multiband compressor** (`src/multiband.cyr`, ADR 007), the first
"Advanced DSP" backlog item.
- It uses LR4 crossovers in a tree, with allpass compensation and one `DhCompressor` per
  band, for 2 to 8 bands.
- Uncompressed, it is a flat-magnitude allpass. It allocates 0 bytes per call at any host
  block size.

Also in 2.3.4:
- Onset and tempo detection compute the spectral flux one STFT frame at a time
  (`dhvani_spectral_flux_from_buffer`), bit for bit with the spectrogram path. 10 s of
  audio allocates 72.5 KB, not 7.1 MB.
- MIDI 1.0 → 2.0 up-scaling is the spec's min-center-max rule, an oracle divergence
  recorded in ADR 005.
- ADR 006 records abaco as the math base.
- **jalwa** is confirmed on the bundle, and its DSP suite passes against 2.3.4.
- The AVX2 OS-check gap is filed in cyrius.
- No dependency or toolchain change: every dep was already on its newest tag.
**2.3.3** — **P(-1) sweep**: a seven-group audit of all of `src/`. It fixed two
regressions in 2.3.2's new code (the biquad fast path's frame count, the resample default
path's unchecked raw stores), 9 P-1s, about 30 P-2s and the parity P-3s. It also added
allocation-free forms of every per-call-allocating RT path, and optimized loops that stay
bit-identical (FFT 6.2×, graph cycle 4–9×, LRA 600×). Convolution now streams with one
block of latency, so every frame is processed for any host block size. Deliberate oracle divergences are in
`docs/decisions/005-hardening-divergences.md`. No dependency change.
**2.3.2** — **SIMD kernels restored** and every dep on its newest tag, abaco included. The
14 `src/simd.cyr` kernels run on Cyrius's packed verbs (`f64v_*` / `f64v256_*`), each
`_scalar` form kept as its oracle. `biquad` takes the oracle's stereo fast path again, and
`resample_sinc` its default path. abaco's hold lifts (naad renamed `power_spectrum`), and
goonj 2.3.2 closes the `DH_SIZE` overrun. Toolchain stays **6.7.18**.
**2.3.1** — toolchain **6.7.18** + every dep on its newest tag, except **abaco, held at
2.7.0** because 2.8.0's `power_spectrum` collides with naad's. No dhvani source change.
**2.3.0** — toolchain **6.7.9** + the **6.7.9 dependency batch** (every dep on its
6.7.9 release; hisab 3.3.7 → **3.4.0**). No dhvani source change was needed.
**2.2.7** — toolchain **6.6.20** + the **6.6.20 dependency batch** (every dep on
its 6.6.20 release; hisab 2.11.2 → **3.3.7**), and the compressor/limiter
**time-constant fix**: the integer sample rate reached abaco's f64
`time_constant` raw, so every attack/release had collapsed to one sample (abaco
2.4.9+ answers NaN for it, which is how the bump surfaced it). **2.2.4–2.2.6** —
toolchain 6.6.3 → 6.6.10, vani device glue on the value form, and no committed
`path` deps (a local resolve reads the same tags as CI). **2.2.3** — **P-1 hardening sweep** (2 device-buffer overruns, 2
alloc-path leaks, 1 process-abort, + sentinel/saturation repairs) and the
**vendored → real `[deps]` migration**: all 16 sibling bundles are now declared,
tag-pinned and hash-locked instead of hand-copied. `cyrius audit` fmt+lint gates
pass. **2.2.2** — toolchain **6.5.41** + a **full 17-bundle dependency
sweep** (naad 2.2.2 / svara 3.5.4 / hisab 2.11.2 / vani 1.2.2 / …), the
`f64_round` → `f64_round_half_away` **rounding-parity fix**, and a self-gating
`tests/hw/device.tcyr` (6.5.x made test discovery recursive). **2.2.1** —
toolchain 6.4.12 + svara 3.1.0 (control-rate glide synthesis) + shabda 3.0.1 /
shabdakosh 3.0.2 refresh. **2.2.0** — **g2p**
(grapheme-to-phoneme over shabda) + hisab 2.6.8 / vani 1.0.0.
**2.1.2** — capture ring path. **2.0.0** (Rust→Cyrius parity port),
**2.1.0** (vani device I/O), **2.1.1** (RT ring player + multi-format S16/S24/S32)
released. The `playback` module (`src/playback.cyr`) bridges `AudioBuffer` ↔ vani
ALSA PCM; 2.1.2 adds the recorder (`dhvani_recorder_*` over `vani_record_to_ring`), the
capture mirror of the RT player, plus **device enumeration** (`src/device.cyr`:
`dhvani_devices_list` + default-device open, over yukti's PCM discovery — a
separate module, not in the dist). The 2.1.1 ring path (`dhvani_player_*` over
`vani_play_from_ring`) gives real-time-safe playback —
zero per-block allocation, as the free-less bump allocator requires.

## Toolchain

- **Cyrius pin**: `6.7.24` (in `cyrius.cyml [package].cyrius`). Five deps — sakshi,
  sankoch, patra, yukti, vani — also ship in this pin's stdlib snapshot; their tags
  are kept equal to it (see `dependency-watch.md`).
- Build: `cyrius build src/main.cyr build/dhvani` (smoke binary — builds green).
- Test ONE suite: `cyrius test tests/<mod>.tcyr`.
- ⚠ **`cyrius test` discovery is RECURSIVE as of 6.5.x** — it walks `tests/`
  subdirectories, so `tests/hw/` is no longer invisible to CI. `tests/hw/device.tcyr`
  self-gates instead: no PCM endpoints → a named SKIP for that group, while its
  hardware-free groups still assert (6.6.11+ fails a `.tcyr` with no `N ≥ 1` summary).
- **Parallel-porting concurrency**: every `cyrius …` call re-resolves deps and
  races on `cyrius.lock` (concurrent runs corrupt it). Serialize toolchain calls
  behind `flock <scratch>/dhvani-build.lock cyrius …`.

## Source

- Rust reference: 23,695 lines across 64 modules at `rust-old/` (frozen — do
  not edit; it is the oracle).
- Cyrius port: 75 modules, one `src/<name>.cyr` each (the oracle's `buffer/`, `dsp/`,
  `analysis/`, `midi/` and `capture/` are flattened), and `src/main.cyr`, a smoke stub that
  includes none of them. `[lib].modules` in `cyrius.cyml` orders the 74 in the bundle, and `[lib.core].modules`
  the 65 of the core; the one in neither is `device.cyr`. 1,314 public functions.

## Dependencies

**As of 2.2.3 all of these are real `[deps.X]` entries** (`git`+`tag`; no committed `path` since 2.2.6),
resolved by `cyrius deps` into `lib/` and hash-locked in `cyrius.lock` — 18
declared, 88 locked, 100% tag-pinned (versions below as of 2.12.11). `cyrius
build` compiles every one into each unit, in the order `cyrius.cyml` declares them; the `include`
lines repeat that order for a unit built without the prepend.
Bump a version via its `tag`, never by hand-copying into `lib/`.
Cost of the migration: `lib/` grew ~5.4 MB → 8.5 MB, because the siblings'
declared stdlib closure (bayan, chrono, mmap, slice, sync, thread*, sankoch, …)
comes along; all of it is unreachable from dhvani and DCE-prunes.

Direct (declared in `cyrius.cyml`):

- **stdlib** — base set + the DSP-math set (`math`, `ganita`, `tagged`,
  `fnptr`, `callback`, `bench`) + the g2p set (`hashmap`, `unicode`; **not** `bayan`,
  0 reachable calls) + `simd` (2.3.2: the AVX2 gate of the packed kernels) + `freelist`
  (2.11.4: memory kept outside the caller's allocation scope) + `thread` (2.11.4: the sankoch
  bundle includes it, and dhvani starts no thread). The bundle includes `simd` and `freelist`
  itself.
- **Math**: ✅ **abaco 2.11.0** (`[deps.abaco]`, git+tag; `lib/abaco.cyr`, hash-locked; 2.3.1's
  hold at 2.7.0 lifted once naad 2.3.4 renamed its `power_spectrum`). DSP helpers
  verified (poly_blep/amplitude_to_db/constant_power_pan/…). abaco's unused
  json/http/net helpers DCE-prune.
- **Synthesis stack** (Wave F): naad **2.3.6**, svara **3.15.0**, prani **2.4.0**,
  nidhi **2.3.2**, garjan **2.9.0**, ghurni **2.8.1**, goonj **2.4.0** + sakshi
  **2.7.1** (logging) + hisab **3.6.1** (HVec3 for goonj) + shravan **2.12.11**
  (WAV codec for nidhi) + sankoch **2.10.2** (codec substrate) — real `[deps]`
  since 2.2.3, still included in dependency order.
- **g2p stack**: **shabda 3.6.0** (G2P engine, ported 2.2.0) + shabdakosh **3.5.0**
  (dictionary) + varna **2.7.0** (phoneme inventories) — same vendored-include pattern
  as Wave F (`… svara → varna → shabdakosh → shabda`), externalized from the dist.
- **Device I/O**: vani **1.3.2** (ALSA PCM; 1.2.x dropped the per-call scratch
  `alloc()` in the ring paths — an unbounded leak under the bump allocator) + yukti
  **2.5.1** (device enumeration, separate module — not in the dist) + patra
  **1.17.3** (yukti reads `/proc/asound` through patra's `read_procfs_text`,
  so patra now leads the include chain in `tests/playback.tcyr` too).
- **Not wired yet**: bhava (→ bhava-voice). It is in Cyrius since its 3.0.0; the bridge over
  it is not ported (`roadmap.md`).

## Consumers

- **jalwa** (media player) is on the Cyrius bundle. Its manifest pins dhvani **2.11.6**'s
  `dist/dhvani.cyr`, with cyrius 6.7.24.
  - **Its surface** is 17 functions: `dhvani_geq_*` (new, process, reset, set_enabled,
    set_settings, band_name, settings_default / band / set_band / enabled / is_flat),
    `dhvani_buffer_{from_interleaved, silence, samples, rms, peak}` and
    `dhvani_analysis_suggest_gain`. It also calls one accessor,
    `DhGraphicEqSettings_set_enabled`.
  - **Checked for 2.3.4** (2026-11-20):
    - Every one of those signatures, and the `DhGraphicEqSettings` layout, is unchanged
      since 2.2.4.
    - jalwa's `tests/dsp.tcyr` passes against the 2.3.4 bundle (42/42) on cyrius 6.7.18
      with abaco 2.8.0.
  - **Checked for 2.11.4** (2026-12-26): a copy of jalwa 1.5.2 on cyrius 6.7.24, with this
    bundle, abaco 2.11.0, sankoch 2.10.2, shravan 2.12.7, vani 1.3.2 and its own other packages
    on their newest tags, builds with no source change. Its `dsp` (42), `engine` (46),
    `engine_playback` (27) and `decode_thread` (15) suites pass.
  - **Checked for 2.11.5** (2026-12-26): a copy of jalwa 1.5.2 with this bundle and no source
    change passes its `dsp` (42), `engine` (46) and `engine_playback` (30) suites. Nothing it calls
    changed.
  - **Checked for 2.11.6** (2026-12-26): the same copy passes the same suites (42, 46, 30) with this
    bundle and no source change. Of what changed it calls `suggest_gain`, which no longer answers NaN,
    and the gain smoother.
  - **Checked for 2.11.7** (2026-12-26): the same copy, with jalwa's sources of that day and no change, passes
    `dsp` (53), `engine` (46), `engine_playback` (30) and `decode_thread` (15).
    Of what changed it calls `dhvani_geq_new`, with a file's own rate and without testing the answer,
    which is 0 now past 768 kHz. Its own test of a refused rate crashed on the first build of this
    release. So the graphic EQ's calls take that 0 and do nothing.
  - **Checked for 2.12.0** (2026-12-26): a copy of jalwa's sources of that day with this bundle and no change
    passes the same four suites (53, 46, 30, 15). Nothing it calls changed, and it uses none of the new
    calls.
  - **Checked for 2.12.1** (2026-12-26): a copy of jalwa 1.6.0 with this bundle and no change passes the same
    four suites (53, 46, 30, 15). Nothing it calls changed.
  - **Checked for 2.12.2** (2026-12-27): the same suites pass on a copy with this bundle and no change (53,
    46, 30, 15). The release only adds functions.
  - **Checked for 2.12.3** (2026-12-27): the same four suites pass on the same copy (53, 46, 30, 15). It uses no
    graph.
  - **Checked for 2.12.4** (2026-12-27): the same four suites pass on the same copy (53, 46, 30, 15). Of what changed
    it calls `dhvani_buffer_rms` and `_peak`, which give the same bits on every buffer whose header is true, and
    `dhvani_geq_new`, which answers 0 when memory is refused.
  - **Before changing that surface**, grep jalwa for the symbol.
- **shruti** (dhvani 0.21.3), **aethersafta** (1.x) and **kiran** (1.1, optional) are still Rust.
  Every call they make is mapped to the bundle as it was at 2.11.4 in
  [`review-2.11.4/G-consumers.tsv`](review-2.11.4/G-consumers.tsv).

## Port progress

**2.0.0 RELEASED** — the full Rust→Cyrius parity port (54/64 modules; 9 deferred on
blocked deps/platform): Waves A–F + Wave G assembly (dist bundle, integration/
dsp-reference/proptest suites, hot-path benches + Rust-vs-Cyrius comparison).

**2.1.x:** device I/O via vani. `playback` bridges `AudioBuffer` ↔
little-endian PCM (**S16/S24/S32**) + device glue (open/write/close/capture) + the
alloc-free RT ring **player** (`dhvani_player_*`, 2.1.1) and **recorder**
(`dhvani_recorder_*`, 2.1.2); bundled into the dist (DCE-prunes for vani-free
consumers). **Device enumeration** (`src/device.cyr`, 2.1.2) over yukti — separate
module, not in the dist, tested against real HW.

**g2p (2.2.0; deps refreshed 2.2.1):** `src/g2p.cyr` bridges text → phonemes → speech over shabda 3.0.1
(`dhvani_g2p_text_to_phonemes` → svara `PhonemeEvent` vec; `dhvani_g2p_speak` →
`AudioBuffer`). The Rust module was otherwise `pub use` re-exports (no-ops in the
flat namespace). shabda 3.0.0 + shabdakosh 3.0.1 + varna 2.0.0 vendored and
externalized from the dist like the Wave F siblings; stdlib gained only `hashmap`
(the dictionary `map_*`) — not `mmap`/`bayan` (unreachable, DCE-prune). Parity `tests/g2p.tcyr` (14 one-for-one) +
`tests/bundle_g2p.tcyr`. **Full CI suite: 1692 assertions across 64 top-level
suites, all green on 6.4.12** (+ `tests/hw/device.tcyr`, HW-gated, excluded from CI).
**As of 2.11.6: 84 suites green on 6.7.24**: 7,196 assertions headless (the CI shape).
- New since 2.11.5, +156, in `*_2_11_6` groups: delay +14 (105), svf +11 (52), simd +9 (95), clock
  +7 (21), biquad +7 (59), oscillator +7 (35), meter +7 (108), pan +6 (20), ops +6 (21), routing +6
  (40), eq +6 (50), dsp +6 (39), dynamics +6 (47), acoustics +6 (62), graph_nodes +6 (104), analysis
  +5 (36), dither +4 (13), graphic_eq +4 (46), compressor +4 (50), gain_smoother +4 (31), envelope
  +4 (30), deesser +4 (42), convolution +4 (59), denoise +4 (69), reverb +2 (36), lfo +2 (29), stft
  +2 (28), multiband +2 (208), fft +1 (55).

**As of 2.11.5: 84 suites green on 6.7.24**: 7,040 assertions headless (the CI shape).
- New since 2.11.4, +143, in `*_2_11_5` groups: loudness +22 (36), midi_sync +20 (379), fft +16
  (54), delay +15 (91), buffer +12 (52), playback +12 (164), noise_reduction +10 (22), convert +8
  (62), acoustics +6 (56), routing +5 (34), key +4 (16), synthesis +4 (29), graph +3 (170), ops +3
  (15), resample +2 (34), sampler +2 (14), integration_advanced −1 (124).

**As of 2.11.4: 84 suites green on 6.7.24**: 6,897 assertions headless (the CI shape).
- New since 2.11.3, +44: alloc_scope 35 (new suite), playback +5 (152), convert +3 (54), simd +1 (86).

**As of 2.11.3: 83 suites green on 6.7.18**: 6,853 assertions headless (the CI shape).
- New since 2.11.2, +32 (the `sweep_2_11_3` groups): ambisonics +16 (208), playback +9 (147),
  dop +7 (141).

**As of 2.11.2: 83 suites green on 6.7.18**: 6,821 assertions headless (the CI shape).
- New since 2.11.1, +122: g711 +120 (213; transcoding, zero suppression, concealment),
  bundle +2 (33).

**As of 2.11.1: 83 suites green on 6.7.18**: 6,699 assertions headless (the CI shape).
- New since 2.11.0, +197: ambisonics 192 (new suite), acoustics +3 (50, `goonj_cross_check`),
  bundle +2 (31).

**As of 2.11.0: 82 suites green on 6.7.18**: 6,502 assertions headless (the CI shape).
- New since 2.10.3, +160: dop 134 (new suite), playback +24 (138, `dop_device_glue`),
  bundle +2 (29).

**As of 2.10.3: 81 suites green on 6.7.18**: 6,342 assertions headless (the CI shape).
- New since 2.10.2, +76: stretch_rt +55 (245, `sweep_2_10_3`), stretch +2 (246), fft +19
  (38, `real_transforms_2_10_3`).

**As of 2.10.2: 81 suites green on 6.7.18**: 6,266 assertions headless (the CI shape).
- New since 2.10.1, +68, in `formants_2_10_2` groups: stretch +49 (244),
  stretch_rt +19 (190).

**As of 2.10.1: 81 suites green on 6.7.18**: 6,198 assertions headless (the CI shape).
- New since 2.10.0, +124, in `transients_2_10_1` groups: stretch +82 (195), stretch_rt +42
  (171).

**As of 2.10.0: 81 suites green on 6.7.18**: 6,074 assertions headless (the CI shape).
- New since 2.9.5, +43, in `stereo_lock_2_10_0` groups: stretch +28 (113), stretch_rt +15
  (129).

**As of 2.9.3: 80 suites green on 6.7.18**: 5,531 assertions headless (the CI shape).
- New since 2.9.2, +148: sysex +148 (252).

**As of 2.9.2: 80 suites green on 6.7.18**: 5,383 assertions headless (the CI shape).
- New since 2.9.1, +76: midi_sync +76 (326).

**As of 2.9.1: 80 suites green on 6.7.18**: 5,307 assertions headless (the CI shape).
- New since 2.9.0, +245: mpe +115 (476), midi_sync +130 (250).

**As of 2.9.0: 80 suites green on 6.7.18**: 5,062 assertions headless (the CI shape).
- New since 2.8.3, +223: smf +164 (330), midi +59 (152).

**As of 2.8.3: 80 suites green on 6.7.18**: 4,839 assertions headless (the CI shape).
- New since 2.8.2, in `sweep_2_8_3` groups, +205:
  - stretch_rt +26 (114), graph_nodes +25 (98), multiband +21 (206), resample_mp +20
    (65), oversample +16 (153), resample_rt +15 (108), graph +14 (167);
  - eq +11 (44), delay +10 (76), denoise +8 (65), biquad +7 (52), graphic_eq +7 (42),
    svf +5 (41), reverb +5 (34);
  - compressor, limiter and deesser +4 each, resample_hq +3 (107).

**As of 2.8.2: 80 suites green on 6.7.18**: 4,634 assertions headless (the CI shape).
- New since 2.8.1: `tests/graph_nodes.tcyr` (73), +31 `tests/graph.tcyr` (122 -> 153), +5
  `tests/stretch_rt.tcyr`, +2 bundle.

**As of 2.8.1: 79 suites green on 6.7.18**: 4,523 assertions headless (the CI shape).
- New since 2.8.0: `tests/resample_mp.tcyr` (45), +36 `tests/oversample.tcyr`, +28
  `tests/resample_rt.tcyr`, +27 `tests/multiband.tcyr` (158 -> 185), +13
  `tests/resample_hq.tcyr`, +2 bundle.

**As of 2.8.0: 78 suites green on 6.7.18**: 4,372 assertions headless (the CI shape).
- New since 2.7.2: `tests/resample_rt.tcyr` (65) and +1 bundle.

**As of 2.7.2: 77 suites green on 6.7.18**: 4,306 assertions headless (the CI shape).
- New since 2.7.1: +141 across 23 suites, one regression test per hardening fix.

**As of 2.7.1: 77 suites green on 6.7.18**: 4,165 assertions headless (the CI shape).
- New since 2.7.0: +2 `tests/resample_hq.tcyr`, +3 `tests/midi_sync.tcyr`, +7 `tests/mpe.tcyr`.

**As of 2.7.0: 77 suites green on 6.7.18**: 4,153 assertions headless (the CI shape).
- New since 2.6.3: +16 in `tests/stretch.tcyr` (69 -> 85).

**As of 2.6.3: 77 suites green on 6.7.18**: 4,137 assertions headless (the CI shape).
- New since 2.6.2: 132 regression assertions in 15 suites (the close-out sweep).

**As of 2.6.2: 77 suites green on 6.7.18**: 4,005 assertions headless (the CI shape).
- New since 2.6.1: `tests/oversample.tcyr` (92) and +2 bundle.

**As of 2.6.1: 76 suites green on 6.7.18**: 3,911 assertions headless (the CI shape).
- New since 2.6.0: `tests/resample_hq.tcyr` (84), `tests/high_rate.tcyr` (17) and +1 bundle.

**As of 2.6.0: 74 suites green on 6.7.18**: 3,809 assertions headless (the CI shape).
- New since 2.5.3: `tests/g711.tcyr` (93) and +1 bundle.

**As of 2.5.3: 73 suites green on 6.7.18**: 3,715 assertions headless (the CI shape).
- New since 2.5.2: `tests/mpe.tcyr` (349) and +1 bundle.

**As of 2.5.2: 72 suites green on 6.7.18**: 3,365 assertions headless (the CI shape).
- New since 2.5.1: `tests/sysex.tcyr` (96) and +1 bundle.

**As of 2.5.1: 71 suites green on 6.7.18**: 3,268 assertions headless (the CI shape).
- New since 2.5.0: `tests/midi_sync.tcyr` (94) and +2 bundle.

**As of 2.5.0: 70 suites green on 6.7.18**: 3,172 assertions headless (the CI shape).
- New since 2.4.3: `tests/smf.tcyr` (137) and +1 bundle.

**As of 2.4.3: 69 suites green on 6.7.18**: 3,034 assertions headless (the CI shape).
- New since 2.4.2: +55 in `tests/multiband.tcyr` (99 -> 154) for the extras.

**As of 2.4.2: 69 suites green on 6.7.18**: 2,979 assertions headless (the CI shape).
- New since 2.4.1: `tests/denoise.tcyr` (56) and +1 bundle.

**As of 2.4.1: 68 suites green on 6.7.18**: 2,922 assertions headless (the CI shape).
- New since 2.4.0: `tests/stretch_rt.tcyr` (76) and +1 bundle.

**As of 2.4.0: 67 suites green on 6.7.18**: 2,845 assertions headless (the CI shape).
- New since 2.3.4: `tests/stretch.tcyr` (66), +16 simd for the AVX2 gate, +2 bundle.

**As of 2.3.4: 66 suites green on 6.7.18**: 2,761 assertions headless (the CI shape).
The additions since 2.3.3:
- the new `tests/multiband.tcyr`, 99 assertions, and +2 in `tests/bundle.tcyr`;
- +22 onset and +3 beat for the streamed flux;
- +23 translate for min-center-max.
**As of 2.3.3: 65 suites green on 6.7.18**: 2,612 assertions headless (the CI shape).
Every new regression group fails on the 2.3.2 sources. **As of 2.3.2: 65 suites green on 6.7.18** — 1,759 assertions headless (the CI shape),
1,760 with audio hardware (+23 simd, +4 biquad, +5 resample, +1 g2p). **As of 2.3.1: 65 suites green on 6.7.18** — 1,726 assertions headless, 1,727 with
audio hardware. **As of 2.3.0: 65 suites green on 6.7.9** — 1,726 assertions headless (the CI
shape), 1,727 with audio hardware. **As of 2.2.7: 65 suites green on 6.6.20** — 1,727 assertions on a box with
audio hardware, 1,726 headless (CI: 1,716 across the other 64 suites + 10 in
`tests/hw/device.tcyr`, which runs 11 with hardware). New: the compressor-attack /
limiter-release time-constant regressions, and the hw suite's always-run groups (its
SKIP is per group since 6.6.11's summary rule). **As of 2.2.3: 65 suites / 1,712 assertions green on 6.5.41** (the +17 are the
hardening regression tests: S24 storage-width + round-trip, convolution
block-spanning / alloc-free / set_ir-grows-partitions, graph alloc-free, and the
NaN-ignoring peak fold). The alloc-free assertions are
mutation-proven — reverting the convolution fix makes the test report exactly
130240 leaked bytes per call. **As of 2.2.2: 65 suites / 1,695 assertions green on 6.5.41** — `tests/hw/device.tcyr`
is now discovered (recursive runner) and contributes its 3 assertions, skipping
cleanly where there is no audio hardware.

**abaco 2.3.2** (dep bump): the numerical dsp-reference port caught abaco's dB
constants (`DB_SCALE`/`DB_EXP`/`DB_GAIN_EXP`) encoding a wrong `ln(10)` — ~0.04%/dB
error across 8 dhvani DSP modules. Fixed upstream (abaco 2.3.2), re-vendored;
`dsp_reference` now tests the real shipped dB path.

**Bundle:** `[lib].modules` = 74 modules in L0→L4 order: the 54 ports of 2.0.0, g2p, playback,
and the 18 modules added since (the multiband compressor of 2.3.4 to the noise gate of 2.12.2).
`cyrius distlib` → `dist/dhvani.cyr` (33.0k lines at 2.12.11). It **externalizes abaco and the
siblings** — dhvani ships only its own auditable code; a consumer links the siblings for the
features it uses, and the compiler warns of each function whose sibling is missing.
`tests/bundle.tcyr` calls only the core, and `tests/bundle_synth.tcyr` the
synthesis bridges, but in this repo the build adds every `[deps]` bundle to both.

**Core bundle (2.12.5):** `[lib.core].modules` = the 65 of these that call no sibling but abaco →
`dist/dhvani-core.cyr` (31.4k lines). `tests/bundle_core.tcyr` runs the checks of `bundle.tcyr` on it, and
`scripts/bundle-gate.sh` builds it as a consumer does.

| Layer / Wave | Modules | Status |
|--------------|---------|--------|
| A — Foundation (core) | ✅ error, ✅ clock, ✅ simd(scalar), ✅ buffer/{mod,convert,resample,dither,ops} | ✅ |
| B — DSP L0/L1 (dsp) | ✅ oscillator, pan, gain_smoother, lfo, envelope, automation, svf, biquad, dsp(facade), routing | ✅ |
| C — DSP dependents (dsp) | ✅ compressor, limiter, delay, reverb, eq, deesser, graphic_eq | ✅ |
| D — Analysis (analysis) | ✅ waveform, zcr, analysis, fft, dynamics, loudness, stft, chroma, convolution, noise_reduction, key, onset, beat | ✅ |
| E — MIDI/meter/capture/graph | ✅ midi, voice, midi_routing, midi_v2, translate, meter, capture, record, graph | ✅ |
| F — Synthesis stack | ✅ synthesis(naad), sampler(nidhi), voice_synth(svara), creature(prani), environment(garjan), mechanical(ghurni), acoustics(goonj) | ✅ |
| G — Assembly | lib facade, dist/dhvani.cyr bundle, tests/{mod,proptest}, benches | ✅ |
| g2p (2.2.0) | g2p (shabda 3.0.1 + shabdakosh 3.0.2 + varna 2.0.0) | ✅ ported |
| Open | voice_synth/bhava_bridge (bhava, in Cyrius since 3.0.0) | not ported yet |
| SIMD (2.3.2) | simd kernels on packed verbs + biquad stereo fast path + resample default path (simd/{x86,aarch64} intrinsics superseded) | ✅ |
| ⛔ Blocked (platform) | ffi, capture/pw (superseded in practice by vani device I/O) | deferred |
| ✂ Dropped | tests/serde_tests (no serde) | n/a |

Per-module parity ledger + conventions: [`port-audit.md`](port-audit.md).

## Tests

One `tests/<module>.tcyr` per ported module, each Rust `#[test]` ported one-for-one
(serde round-trip + Display tests dropped), plus the integration / dsp-reference /
proptest / bundle suites and `tests/hw/device.tcyr` (self-gating). **89 suites, 9,423
assertions headless** (9,410 at 2.12.10, 9,359 at 2.12.8, 8,798 at 2.12.7, 8,758 at 2.12.4, 8,111 at 2.12.3, 8,004 at 2.12.2, 7,813 at 2.12.1, 7,616 at 2.12.0, 7,519 at 2.11.7, 7,196 at 2.11.6, 7,040 at 2.11.5, 6,897 at 2.11.4, 6,853 at 2.11.3, 6,821 at 2.11.2, 6,699 at 2.11.1, 6,502 at 2.11.0, 6,342 at 2.10.3, 6,266 at 2.10.2, 6,198 at 2.10.1, 6,074 at 2.10.0, 6,031 at 2.9.5, 5,806 at 2.9.4, 5,531 at 2.9.3, 5,383 at 2.9.2, 5,307 at 2.9.1, 5,062 at 2.9.0, 4,839 at 2.8.3, 4,634 at 2.8.2, 4,523 at 2.8.1, 4,372 at 2.8.0, 4,306 at 2.7.2, 4,165 at 2.7.1, 4,153 at 2.7.0, 4,137 at 2.6.3, 4,005 at 2.6.2, 3,911 at 2.6.1, 3,809 at 2.6.0, 3,715 at 2.5.3, 3,365 at 2.5.2, 3,268 at 2.5.1, 3,172 at 2.5.0, 3,034 at 2.4.3, 2,979 at 2.4.2, 2,922 at 2.4.1, 2,845 at 2.4.0, 2,761 at 2.3.4, 2,612 at 2.3.3, 1,759 at 2.3.2). The oracle's five SIMD-vs-scalar
tests, dropped while only the scalar path existed, are ported since 2.3.2.

## Next

The release lines are in [`roadmap.md`](roadmap.md). Every line from 2.4.x through 2.12.x is
done, and the review and gap analysis scheduled on 2026-12-04 has reported.

The review's repairs are done with 2.11.7 ([`review-2.11.4.md`](review-2.11.4.md), Part 3).

**The 2.12.x line is done:** the mixer building blocks, which the gap analysis puts first. 2.12.0
shipped the mixing calls and the delay's setters, 2.12.1 the graph nodes, 2.12.2 the noise gate, 2.12.3
the applied latency compensation, and 2.12.4 the closing sweep. 2.12.5 added the core bundle for kiran's port. No line is
open. The roadmap's list starts with live loudness.

Waiting on something outside dhvani (2.x.x), each rechecked on 2026-12-26:
- packed min/max/compare verbs for `peak_abs` / `clamp` / `noise_gate`;
- JACK and the FFI-gated backends;
- MIDI device I/O: neither vani nor yukti has a MIDI endpoint;
- consumers: jalwa is on the bundle; shruti, aethersafta and kiran are still Rust.

Nothing blocks `voice_synth/bhava_bridge` any more (bhava is in Cyrius since its 3.0.0). It is
not ported yet.

Not planned: `ffi`, and `capture/pw` (superseded by vani, ADR 004).
