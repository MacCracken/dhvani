# dhvani benchmarks

Hot-path throughput for the inner loops a real-time consumer runs every
sample/block. These are the **2.0.0 Cyrius-port baseline** — the port has no prior
Cyrius version to regress against, so future changes compare against these.

Run: `cyrius bench tests/hotpath.bcyr` (links `abaco` + the assembled
`dist/dhvani.cyr`, the same surface a consumer ships).

## Baseline (2.0.0, cycc 6.4.5, x86_64 Linux — **scalar fallbacks only**)

dhvani is the ecosystem's SIMD owner but ships only the scalar kernels in Cyrius
(the x86/aarch64 intrinsic arms are platform-blocked, an accepted regression until
Cyrius has a SIMD story). So these are scalar numbers.

| hot path | per call | ≈ per sample |
|----------|---------:|-------------:|
| `osc_sample` (sine, per-sample) | 63 ns | 63 ns |
| `biquad_process_sample` (per-sample) | 51 ns | 51 ns |
| `svf_process_sample` (per-sample) | 55 ns | 55 ns |
| `simd_peak_abs` (512-block) | 5.71 µs | ~11 ns |
| `simd_apply_gain` (512-block) | 6.72 µs | ~13 ns |
| `simd_i16_to_f32` (512-block) | 6.65 µs | ~13 ns |
| `fft_spectrum` (1024-radix-2) | 713 µs | — |

## 2.2.2 re-measure (cycc 6.5.41, same x86_64 Linux box)

Captured after the toolchain 6.4.12 → 6.5.41 bump and the sibling-dep sweep, per
the "never skip benchmarks" rule. 6.5.41's SESTYPE normalization (6.4.56) changed
the emitted code for the `f64_gt(x, y) == 1` idiom dhvani uses at 40+ DSP sites,
so this is the check that the codegen change cost nothing. **No path regressed.**

| hot path | 2.0.0 (6.4.5) | 2.2.2 (6.5.41) | delta |
|----------|--------------:|---------------:|------:|
| `osc_sample` (sine, per-sample) | 63 ns | **59 ns** | −6 % |
| `biquad_process_sample` (per-sample) | 51 ns | **50 ns** | −2 % |
| `svf_process_sample` (per-sample) | 55 ns | **51 ns** | −7 % |
| `simd_peak_abs` (512-block) | 5.71 µs | **4.16 µs** | −27 % |
| `simd_apply_gain` (512-block) | 6.72 µs | **5.00 µs** | −26 % |
| `simd_i16_to_f32` (512-block) | 6.65 µs | **4.88 µs** | −27 % |
| `fft_spectrum` (1024-radix-2) | 713 µs | **689 µs** | −3 % |

⚠ Read the deltas as "no regression", not as a precise speedup: the two runs are
months apart on a box whose load was not pinned, and 6.5.41 subtracts a measured
1.34 µs timer floor per clock read. The three 512-block SIMD kernels moving
together by ~27 % is the only delta large enough to be structural.

## 2.2.7 re-measure (cycc 6.6.20 vs 6.6.10, same box, back to back)

Captured for the toolchain 6.6.10 → 6.6.20 bump and the 6.6.20 dependency batch.
Unlike the 2.2.2 row this is a same-session A/B: a clean `git archive` of 2.2.6 on its
own pin (6.6.10) against the 2.2.7 tree, interleaved base/new/base/new; each cell is the
mean of the two runs. **No path regressed.**

| hot path (`tests/hotpath.bcyr`) | 2.2.6 (6.6.10) | 2.2.7 (6.6.20) | delta |
|----------|--------------:|---------------:|------:|
| `osc_sample` (sine, per-sample) | 17.4 ns | **14.0 ns** | −20 % |
| `biquad_process_sample` (per-sample) | 25.2 ns | 25.9 ns | +3 % (run 2: equal) |
| `svf_process_sample` (per-sample) | 28.3 ns | 28.2 ns | 0 % |
| `simd_peak_abs` (512-block) | 5.92 µs | 5.89 µs | 0 % |
| `simd_apply_gain` (512-block) | 5.14 µs | 5.15 µs | 0 % |
| `simd_i16_to_f32` (512-block) | 5.14 µs | 5.07 µs | −1 % |
| `fft_spectrum` (1024-radix-2) | 666 µs | 680 µs | +2 % (within max spread) |

| per second of audio (`tests/bench_compare.bcyr`) | 2.2.6 (6.6.10) | 2.2.7 (6.6.20) | delta |
|----------|--------------:|---------------:|------:|
| compressor stereo_1s | 5.40 ms | **5.18 ms** | −4 % |
| limiter stereo_1s | 3.58 ms | **3.47 ms** | −3 % |
| gain / peak / biquad_lp / r128 / dynamics stereo_1s | — | — | each within ±2 % |
| fft 4096 mono | 3.18 ms | 3.26 ms | +2.5 % avg, +1 % min |

The compressor and limiter rows matter most: 2.2.7 also fixes their attack/release
coefficients (see CHANGELOG), and abaco's `amplitude_to_db`, which both call per frame,
gained input checks upstream. They still came out faster. The coefficients are computed
once per block, so fixing them costs nothing per sample.

The per-sample figures sit well under the 2.2.2 table's (59 → 14 ns for `osc_sample`).
That gap spans ~60 toolchain releases and different box load, so compare only within a
table.

## 2.3.0 re-measure (cycc 6.7.9 vs 6.6.20, same box, back to back)

Captured for the toolchain 6.6.20 → 6.7.9 bump and the 6.7.9 dependency batch: a clean
`git archive` of 2.2.7 on its own pin against the 2.3.0 tree, interleaved twice per tree;
each cell is the mean of the two runs. **No path regressed**; every delta is within ±2.3 %.

| hot path (`tests/hotpath.bcyr`) | 2.2.7 (6.6.20) | 2.3.0 (6.7.9) | delta |
|----------|--------------:|---------------:|------:|
| `osc_sample` (sine, per-sample) | 14.0 ns | 14.0 ns | 0 % |
| `biquad_process_sample` (per-sample) | 25.5 ns | 25.0 ns | −2.0 % |
| `svf_process_sample` (per-sample) | 28.0 ns | 28.0 ns | 0 % |
| `simd_peak_abs` (512-block) | 5.83 µs | 5.81 µs | −0.3 % |
| `simd_apply_gain` (512-block) | 5.09 µs | 5.17 µs | +1.5 % |
| `simd_i16_to_f32` (512-block) | 4.96 µs | 5.08 µs | +2.3 % |
| `fft_spectrum` (1024-radix-2) | 672 µs | 663 µs | −1.4 % |

| per second of audio (`tests/bench_compare.bcyr`) | 2.2.7 (6.6.20) | 2.3.0 (6.7.9) | delta |
|----------|--------------:|---------------:|------:|
| gain stereo_1s | 889 µs | 903 µs | +1.6 % |
| peak stereo_1s | 1.02 ms | 1.03 ms | +1.2 % |
| biquad_lp stereo_1s | 2.64 ms | 2.63 ms | −0.3 % |
| compressor stereo_1s | 5.39 ms | 5.33 ms | −1.1 % |
| limiter stereo_1s | 3.54 ms | 3.47 ms | −2.0 % |
| r128 stereo_1s | 8.87 ms | 8.67 ms | −2.2 % |
| dynamics mono_1s | 4.71 ms | 4.64 ms | −1.3 % |
| fft 4096 mono | 3.27 ms | 3.21 ms | −1.7 % |

## 2.3.1 re-measure (cycc 6.7.18 vs 6.7.9, same box, back to back)

Captured for the toolchain 6.7.9 → 6.7.18 bump and the newest dependency tags: a clean
`git archive` of 2.3.0 on its own pin against the 2.3.1 tree, interleaved twice per tree;
each cell is the mean of the two runs. **No path regressed**; every delta is within ±2.4 %.

| hot path (`tests/hotpath.bcyr`) | 2.3.0 (6.7.9) | 2.3.1 (6.7.18) | delta |
|----------|--------------:|---------------:|------:|
| `osc_sample` (sine, per-sample) | 13.5 ns | 13.5 ns | 0 % |
| `biquad_process_sample` (per-sample) | 24.5 ns | 25.0 ns | +2.0 % (1 ns resolution) |
| `svf_process_sample` (per-sample) | 27.5 ns | 27.5 ns | 0 % |
| `simd_peak_abs` (512-block) | 5.73 µs | 5.78 µs | +0.9 % |
| `simd_apply_gain` (512-block) | 4.96 µs | 5.04 µs | +1.6 % |
| `simd_i16_to_f32` (512-block) | 4.92 µs | 5.04 µs | +2.4 % |
| `fft_spectrum` (1024-radix-2) | 656 µs | 651 µs | −0.7 % |

| per second of audio (`tests/bench_compare.bcyr`) | 2.3.0 (6.7.9) | 2.3.1 (6.7.18) | delta |
|----------|--------------:|---------------:|------:|
| gain stereo_1s | 862 µs | 856 µs | −0.6 % |
| peak stereo_1s | 997 µs | 998 µs | +0.1 % |
| biquad_lp stereo_1s | 2.53 ms | 2.52 ms | −0.7 % |
| compressor stereo_1s | 5.09 ms | 5.05 ms | −0.7 % |
| limiter stereo_1s | 3.36 ms | 3.36 ms | 0 % |
| r128 stereo_1s | 8.45 ms | 8.51 ms | +0.8 % |
| dynamics mono_1s | 4.52 ms | 4.47 ms | −1.2 % |
| fft 4096 mono | 3.08 ms | 3.10 ms | +0.6 % |

## 2.12.8 — a row of weights for each phase (A/B, no new rows)

The streaming resampler against 2.12.7's, through `dist/dhvani-core.cyr`: 200 blocks of 1,024 frames through `dhvani_resampler_process`, GOOD but
where it says otherwise, and 40 calls of `dhvani_resampler_new`. User-mode cycles and instructions, the least of 7 rounds in turn on a Ryzen 7
5800H, at a load average of 6. Both print the same samples. Millions for each block, or for each call:

| | cycles, 2.12.7 | 2.12.8 | | instructions, 2.12.7 | 2.12.8 |
|---|---:|---:|---:|---:|---:|
| 44.1 → 48 kHz, stereo | 6.41 | 1.51 | 4.2× | 23.74 | 6.00 |
| the same, mono | 4.63 | 1.06 | 4.4× | 17.31 | 3.98 |
| the same, six channels | 13.55 | 4.08 | 3.3× | 49.45 | 16.56 |
| 48 → 44.1 kHz, stereo | 5.87 | 1.38 | 4.2× | 21.77 | 5.49 |
| 22.05 → 48 kHz, stereo | 7.33 | 2.47 | 3.0× | 27.29 | 9.54 |
| 768 → 44.1 kHz, mono | 0.55 | 0.34 | 1.6× | 1.82 | 1.07 |
| 44.1 → 48 kHz, low latency, stereo | 2.71 | 1.89 | 1.4× | 10.31 | 7.26 |
| 44.1 → 47.999 kHz, no rows | 9.70 | 8.61 | 1.1× | 33.70 | 29.62 |
| 48 → 96 kHz, no fractional stage | 1.21 | 1.25 | 1.0× | 4.90 | 4.90 |
| `dhvani_resampler_new`, 44.1 → 48 kHz | 10.85 | 11.56 | 0.9× | 22.26 | 24.75 |

- **The rows alone** gave 3.2 times in stereo, 2.4 in mono and 1.3 in six channels. Four taps to a statement did the rest.
- **What is left** for each frame in stereo is some 1,360 cycles for 156 taps.
- Nothing else that runs in a block changed.

## 2.12.4 — the closing sweep (an A/B in instructions, no new rows, and the 2.12.x cycles taken again)

2.12.3 against 2.12.4 on cyrius 6.7.24, all 120 rows, measured as in the 2.11.5 section below. 108 of them are within
0.002 %, and all but these within 0.4 %:

| row | 2.12.3 | 2.12.4 | |
|---|---:|---:|---|
| `mix 4 new buf st 512` | 30.7 k | 31.6 k | +2.9 %: `mix()` goes by each input's header |
| `mixer nodes 4 st 512` | 220.4 k | 222.8 k | +1.1 %: the mixer marks the places where nothing is heard |
| `late path st 512` | 85.1 k | 85.9 k | +0.9 %: the same, in a graph of three nodes |
| `late path held st 512` | 90.8 k | 91.7 k | +1.0 %: a held block carries its source's marks |

The one cycle that takes a new plan in, with latency compensation on: 100 sources that wait, stereo blocks of 256 frames.

| the new plan has | 2.12.3 | 2.12.4 |
|---|---:|---:|
| the same nodes and ids | 1.90 M | 1.68 M |
| the last source gone | 1.93 M | 1.71 M |
| new nodes under the old ids, as aethersafta builds it | 4.78 M | 2.04 M |
| the same nodes under other ids | 1.90 M | 2.21 M |
| (a cycle with no swap) | 1.46 M | 1.50 M |

2.12.3 lost every held path in the third.

**The cycles of the 2.12.x tables are new.** Each is the best over twelve cores now. They were the best of one run on a
busy machine, and such a run is in one of two states that lie nearly a factor of 2 apart: `gain ramp st 512`
stood at 22.6 k in one table and at 13.2 k in another, for the same code. The instruction counts repeat exactly
and are as they were.

## 2.12.3 — latency compensation (two new rows, and an A/B in instructions)

2.12.2 against 2.12.3 on cyrius 6.7.24, measured as in the 2.11.5 section below. 114 of the 118 rows are within
0.0001 %. The four that run a graph pay about 12 instructions a node for a setting that is off, 0.05 % at the
most (`mixer nodes 4 st 512`, 220.3 k → 220.4 k). The new rows, in `tests/bench_dsp.bcyr`:

| row (stereo, 512 frames) | instructions | cycles, best |
|---|---:|---:|
| `late path st 512` | 85.1 k | 20.4 k |
| `late path held st 512` | 90.8 k | 22.8 k |

- **The graph** is a source into a gain node that says it is 639 frames late, and past it into a mixer. The second row
  is the same with compensation on: the source's block into a ring, and out of it 639 frames later.

## 2.12.2 — a noise gate (two new rows, and an A/B in instructions)

2.12.1 against 2.12.2 on cyrius 6.7.24, measured as in the 2.11.5 section below. All 116 rows execute the same
number of instructions. The new rows, in `tests/bench_dsp.bcyr`, beside two for scale:

| row (stereo, 512 frames) | instructions | cycles, best |
|---|---:|---:|
| `gate open st 512` | 79.1 k | 18.1 k |
| `gate moving st 512` | 121.1 k | 29.9 k |
| `comp stereo 512` | 241.4 k | |
| `gain ramp st 512` | 62.2 k | 13.6 k |

- **Open,** the gate looks for each frame's peak and leaves the samples alone. Moving, it steps its gain and
  multiplies too. 29.9 k cycles is under 0.1 % of the block's time at 48 kHz on a 3.2 GHz core.

## 2.12.1 — a mixing desk of graph nodes (four new rows, and an A/B in instructions)

2.12.0 against 2.12.1 on cyrius 6.7.24, measured as in the 2.11.5 section below. 110 of the 112 rows are within
0.02 %. The other two copy with the packed scale now:

| row | 2.12.0 | 2.12.1 | |
|-----|------:|------:|------:|
| `copy into st 512` | 21.8 k | 2.7 k | −87 % |
| `graph 4 nodes st 512` | 8.13 M | 8.05 M | −0.9 % |

The new rows, in `tests/bench_dsp.bcyr`:

| row (stereo, 512 frames) | instructions | cycles, best |
|---|---:|---:|
| `desk 39 nodes st 512` | 8.60 M | 2.76 M |
| `desk direct st 512` | 7.69 M | 2.49 M |
| `mixer nodes 4 st 512` | 220 k | 60 k |
| `mixer moving 4 st 512` | 725 k | 170 k |

- **The desk** is aethersafta's graph: four sources, each pushed into an input node and through gain, a
  three-band EQ, compressor, de-esser, delay, reverb, pan and a peak meter, then the mixer, a limiter and a level
  meter. 2.76 M cycles is about 8 % of a 512-frame block at 48 kHz on a 3.2 GHz core.
- **The graph costs 12 % over the calls themselves.** That holds a copy and a cleared block for each node,
  the input nodes' queues, and four peak meters that the direct row does not have.
- **The mixer rows** are input, gain and mixer nodes alone. Eight moving gains cost 3.3 times the same at
  rest, and only in the blocks where they move.
- **The packed copy** is the scale by 1.0. On 512 stereo frames the loop took 3,614 cycles, the stdlib's `memcpy`
  5,219, and this 988.

## 2.12.0 — mixing into the caller's buffer (six new rows, and an A/B in instructions)

2.11.7 against 2.12.0 on cyrius 6.7.24, measured as in the 2.11.5 section below. All 106 rows are within
0.01 %: no existing path changed. The new rows, in `tests/bench_dsp.bcyr`:

| row (stereo, 512 frames) | instructions | cycles, best |
|---|---:|---:|
| `copy into st 512` | 21.8 k | 3.6 k |
| `add into st 512` (a gain) | 6.5 k | 1.7 k |
| `mix 4 into st 512` (a gain each) | 44.6 k | 10.2 k |
| `mix 4 ramp st 512` (every gain moving) | 300.8 k | 65.6 k |
| `gain ramp st 512` | 62.2 k | 13.6 k |
| `mix 4 new buf st 512` (`dhvani_buffer_mix`, no gains, 8.2 KB a call) | 30.7 k | 7.5 k |

- **A constant gain is packed,** a product and then a sum. `simd_add_scaled` on 512 samples takes 3,158
  instructions against its scalar form's 69,745, and a 20th of the cycles (1.65 k against 33.9 k).
- **A ramp is not:** it works out one gain a frame, then walks the frame. It costs about 7 times a constant
  gain in a mix, and only while the gain moves, since from == to takes the packed path. 66 k cycles is about
  0.2 % of a 512-frame block at 48 kHz on a 3.2 GHz core.
- **The copy and the clear** walk the samples. The stdlib's `memcpy` and `memset` were tried: 27.0 k
  instructions for the copy, against 21.8 k.
- **`mix 4 new buf`** is cheaper because it has no gains to multiply by, and each call keeps its 8.2 KB.

## 2.11.7 — the review's last repairs, and the three releases together (A/B in instructions, no new rows)

2.11.6 against 2.11.7 on cyrius 6.7.24, all 106 rows, measured as in the 2.11.5 section below. 101
rows are within 0.5 %. The others:

| row | 2.11.6 | 2.11.7 | |
|-----|------:|------:|------:|
| `midi clock ticks 512` | 526 | 553 | +5.1 % |
| `osc_sample triangle` | 458 | 463 | +1.1 % |
| `osc_sample sine` | 389 | 391 | +0.5 % |
| `resample 1s st 48k` | 1,145 M | 1,130 M | −1.3 % |
| `rs sinc 768k->44.1k 1s` | 16.58 G | 16.36 G | −1.4 % |

- **The MIDI clock** compares the block with the end of its timeline. **The sinc resampler** finds the
  taps inside the buffer once a frame, where it tested each one.
- **A stretch under a ratio of 0.5** takes twice the vocoder's frames, and no row covers it. Half a
  second of audio, window 1024, in instructions: at 0.25× 53.5 M → 99.4 M in mono and 102.8 M →
  192.9 M in stereo (1.86 and 1.88 times); at 0.4× 81.8 M → 153.7 M and 157.3 M → 298.6 M (1.88 and
  1.90). At 0.5× it is 98.7 M and 189.7 M on both sides.

**The close-out: 2.11.4's baseline against 2.11.7.** 82 rows are within 0.5 %. The 24 others:

| row | 2.11.4 | 2.11.7 | |
|-----|------:|------:|------:|
| `noise_red st 4096` | 39.51 M | 56.24 M | +42.4 % |
| `r128 stereo_1s` | 43.24 M | 31.89 M | −26.2 % |
| `svf per-sample` | 252 | 289 | +14.7 % |
| `biquad per-sample` | 208 | 236 | +13.5 % |
| `midi clock ticks 512` | 517 | 553 | +7.0 % |
| `osc_sample triangle` | 438 | 463 | +5.7 % |
| `dynamics mono_1s` | 20.07 M | 19.28 M | −4.0 % |
| `delay stereo 512` | 156.1 k | 160.3 k | +2.7 % |
| `moddelay stereo 512` | 384.6 k | 376.0 k | −2.2 % |
| `clock follow F8 + bpm` | 325 | 330 | +1.5 % |
| `rs sinc 768k->44.1k 1s` | 16.58 G | 16.36 G | −1.3 % |
| `resample 1s st 48k` | 1.14 G | 1.13 G | −1.3 % |
| `biquad set_params` | 835 | 845 | +1.2 % |
| `clock follow ump + bpm` | 470 | 475 | +1.1 % |
| `tempo 1s` | 179.74 M | 181.45 M | +1.0 % |
| `onsets 1s 2048/512` | 179.66 M | 181.36 M | +0.9 % |
| `denoise 1s stereo` | 414.44 M | 418.26 M | +0.9 % |
| `denoise stereo 512` | 4.566 M | 4.608 M | +0.9 % |
| `gain smoother step` | 122 | 122 | −0.8 % |
| `fft spectrum 1024` | 1.437 M | 1.446 M | +0.7 % |
| `fft 4096 mono` | 6.565 M | 6.604 M | +0.6 % |
| `direct 4 procs st 512` | 7.905 M | 7.947 M | +0.5 % |
| `graph 4 nodes st 512` | 8.085 M | 8.128 M | +0.5 % |
| `osc_sample sine` | 389 | 391 | +0.5 % |

Every one is explained in the section of the release that moved it.

## 2.11.6 — the review's second repairs (A/B in instructions, no new rows)

2.11.5 against 2.11.6 on cyrius 6.7.24, all 106 rows, measured as in the 2.11.5 section below. 89
rows are within 0.5 %. The others:

| row | 2.11.5 | 2.11.6 | |
|-----|------:|------:|------:|
| `svf per-sample` | 252 | 288 | +14 % |
| `biquad per-sample` | 208 | 235 | +13 % |
| `osc_sample triangle` | 438 | 458 | +4.6 % |
| `midi clock ticks 512` | 517 | 526 | +1.7 % |
| `biquad set_params` | 835 | 845 | +1.2 % |
| `onsets 1s 2048/512`, `tempo 1s` | 179.7 M | 181.4 M | +1.0 % |
| `denoise 1s stereo`, `denoise stereo 512` | 414.4 M | 418.3 M | +0.9 % |
| `fft spectrum 1024`, `fft 4096 mono` | 1.437 M | 1.446 M | +0.7 % |
| `direct 4 procs st 512`, `graph 4 nodes st 512` | 7.905 M | 7.947 M | +0.5 % |
| `gain smoother step` | 122 | 122 | −0.8 % |
| `r128 stereo_1s` | 32.33 M | 31.89 M | −1.4 % |
| `moddelay stereo 512` | 390.7 k | 376.0 k | −3.8 % |
| `dynamics mono_1s` | 20.07 M | 19.28 M | −4.0 % |

- **The two per-sample filters** test their state after every sample: 27 and 36 instructions. The
  block forms do it once a block and do not move.
- **The denoiser** limits each bin's power before it tracks it, and the spectra test each bin's sum
  of squares.
- **`dynamics`** loads one sample a frame for the true peak, where it loaded four. **`moddelay`** wraps
  its phase only when it has left the range.

## 2.11.5 — the review's first repairs (A/B in instructions, no new rows)

2.11.4 against 2.11.5 on cyrius 6.7.24, all 106 rows, by the CPU's own counters in user space for
the benchmark's process alone (Ryzen 7 5800H, load average 20 to 40 on 16 threads).
**Instructions are compared, not cycles:** they repeat exactly from run to run, where a row's best
cycle count moved by 21 % between rounds in the middle row on that machine. The 2.11.4 side is
the baseline in [`docs/development/review-2.11.4/benchmarks.md`](docs/development/review-2.11.4/benchmarks.md),
which has both for every row.

100 rows are unchanged. The six that moved each run code this release changed:

| row | 2.11.4 | 2.11.5 | |
|-----|------:|------:|------:|
| `r128 stereo_1s` | 43.24 M | 32.33 M | −25 % |
| `noise_red st 4096` | 39.51 M | 56.24 M | +42 % |
| `delay stereo 512` | 156.1 k | 160.2 k | +2.6 % |
| `moddelay stereo 512` | 384.6 k | 390.7 k | +1.6 % |
| `clock follow F8 + bpm` | 325 | 330 | +1.5 % |
| `clock follow ump + bpm` | 470 | 475 | +1.1 % |

- **`r128`** walks the filtered samples' storage where it read each through `vec_get`.
- **`noise_red`** transforms two more frames per channel, the ones past the buffer's ends. That is a
  fixed cost per call, so 4,096 frames (3 whole frames) show it at its largest.

## 2.11.4 — cyrius 6.7.18 → 6.7.24 and the current dependency set (A/B, no new rows)

2.11.3 on its own pin against 2.11.4, the same rows on both sides. The machine (Ryzen 7
5800H) was busy throughout (load average 25–40 on 16 threads), and wall-clock rows were
unusable. So each row was timed by the CPU's own counters: cycles and instructions in user
space, for the benchmark's process alone. Each run keeps a row's best window, old and new
alternate, and the table gives the median of five runs.

- **All 106 rows execute fewer instructions, or as many:** 0 to 54 % fewer, 38 % in the middle row.
- **Cycles fall by 31 % in the middle row.** 100 rows fall, four move by less than 2 %, and
  two rise, explained below.

| row | 2.11.3, cycles | 2.11.4, cycles | cycles | instructions |
|-----|------:|------:|------:|------:|
| `osc_sample sine` | 266 | 148 | −44 % | −47 % |
| `biquad per-sample` | 142 | 84 | −40 % | −48 % |
| `svf per-sample` | 157 | 113 | −28 % | −48 % |
| `simd peak_abs 512` | 5,444 | 4,558 | −16 % | −43 % |
| `simd clamp 512` | 9,103 | 5,134 | −44 % | −48 % |
| `simd i16->f32 512` | 7,326 | 3,933 | −46 % | −39 % |
| `simd f32->i16 512` | 17,025 | 8,818 | −48 % | −43 % |
| `simd apply_gain 512` | 506 | 629 | **+24 %** | −6 % |
| `gain stereo_1s` | 76,109 | 104,248 | **+37 %** | 0 % |
| `fft spectrum 1024` | 912 k | 626 k | −31 % | −39 % |
| `biquad_lp stereo_1s` | 4.65 M | 4.36 M | −6 % | −5 % |
| `compressor stereo_1s` | 30.1 M | 23.1 M | −23 % | −42 % |
| `limiter stereo_1s` | 20.7 M | 15.1 M | −27 % | −41 % |
| `r128 stereo_1s` | 23.6 M | 19.7 M | −17 % | −24 % |
| `eq 3-band stereo 512` | 151 k | 153 k | +1 % | −5 % |
| `reverb stereo 512` | 378 k | 256 k | −32 % | −34 % |
| `conv 4k-ir st 512` | 3.37 M | 2.48 M | −26 % | −35 % |
| `mbcomp 3b st 512` | 1.36 M | 1.22 M | −10 % | −26 % |
| `denoise stereo 512` | 2.81 M | 2.09 M | −26 % | −33 % |
| `stretch 1s st 1.25x` | 633 M | 434 M | −32 % | −38 % |
| `resample 1s st 48k` | 924 M | 533 M | −42 % | −48 % |
| `ambi rot o3 head 512` | 2.83 M | 1.36 M | −52 % | −54 % |

- **The two gain rows are the address, not the code.** Both run the loop cyrius emits for
  `f64v256_scale`, whose instructions are the same in both builds, and their best runs are level
  (+0.6 % and −5.8 %). Sixteen builds, eight of each release with the code shifted by 0 to 56 bytes,
  were each run until the core was free at least once:
  - then a 512-sample block took 297 to 312 cycles in every one of them;
  - with another program on the same core it took 380 to 560 cycles at some addresses and 570 to
    770 at the others.
- **`i16->f32` was the one row slower for a reason of its own.** The loop with the divide took
  8,250 cycles on 6.7.24, 15 % more than 2.11.3's. The decoders now multiply by the reciprocal
  power of two, which gives the same bits.

## 2.11.3 — the 2.11.x close-out sweep (A/B, no new rows)

The sweep changed two benched paths:
- **The ambisonic decoder** now compares its source and destination once a frame, to decode
  a copy in place.
- **DoP detection** checks the layout before its first read. Detection is not benched; the
  pack and unpack rows run the unchanged code.

The device writers' new checks run before any device call, so no row reaches them. The
direction fix scales only vectors outside [2^-500, 2^500], and the encoder row aims by
angles.

The A/B was the 2.11.2 bundle against the 2.11.3 bundle, row-filtered, with old and new
alternating. Another session's jobs held the machine (load average 8, then 6 falling to 3).

| row | 6 rounds, 5 rows (median) | 10 rounds, 2 rows (median, min) |
|-----|------:|------:|
| `ambi dec o2 12 spk 512` | +2.2% | +2.7%, +3.0% |
| `dop unpack 1s dsd64 st` (code unchanged) | +2.2% | +2.1%, +2.7% |
| `dop pack 1s dsd64 st` (unchanged) | −0.3% | — |
| `ambi enc o3 moving 512` (unchanged path) | −0.8% | — |
| `ambi rot o3 head 512` (unchanged) | −0.5% | — |

- **The decoder's check costs nothing measurable.** It moved with `dop unpack`, whose code did
  not change: about 2% in both runs, which comes from the new bundle's layout, not the
  change. The per-frame compare is one branch against 108 multiply-adds at order 2 to 12
  loudspeakers.
- No row allocates.

## 2.11.2 — G.711 extras (three new rows)

Three new `bench_dsp.bcyr` rows for the 2.11.2 additions to `src/g711.cyr`. Another job held
most of the 16 cores throughout (load average 11–16). So the measurement is the full-file
audit run, whose existing `g711 alaw i16 rt 4096` row matched its 2.7.1 value (86.4 µs
against 85.5–86.3 µs). Five runs of the G.711 rows alone came out 1.1–2.3× slower, row for
row, and bracket it.

| row | what | audit run | alone, 5 runs (min) |
|-----|------|------:|------:|
| `g711 mu-A-mu 4096` | 4096 µ-law octets to A-law by Table 3, then back by Table 4 | 81.1–83.4 µs | 88.8–182 µs |
| `g711 plc good 80` | one 10 ms frame received by the Appendix I concealment | 1.25–1.27 µs | 1.37–2.80 µs |
| `g711 plc lost+good 160` | one frame lost (pitch search and synthesis), then one received (the cross-fade back) | 14.8–15.1 µs | 16.1–32.6 µs |

- **Transcoding is about 10 ns an octet each way,** a little under the i16 codecs' round
  trip in the same run. Each direction is a chain of up to eight comparisons.
- **Concealment costs almost nothing in real time.** A received frame is 1.25 µs per 10 ms
  of audio (0.013%): the 30-sample delay and the history shift.
- **A loss's first frame is the expensive one,** about 13.5 µs, dominated by the pitch
  search: 41 coarse lags of 80 products, then 3 fine lags of 160. Later lost frames reuse the
  pitch and only copy and scale. At 14.8 µs per 20 ms, even a stream that lost every other
  frame would spend 0.07% of real time concealing.
- None of the three allocates (`tests/g711.tcyr`).

## 2.11.1 — ambisonics (three new rows)

Three new `bench_dsp.bcyr` rows for `src/ambisonics.cyr`, each a 512-frame block. Each call
moves the source or the head, so the ramped path is the one measured. They ran five times on
their own at a load average near 3.3; ranges are the per-run minimums.

| row | what | time | share of 10.7 ms (48 kHz) |
|-----|------|-----:|------:|
| `ambi enc o3 moving 512` | a mono source encoded at order 3 (16 channels), its gains ramped to a new direction | 50.3–50.6 µs | 0.5% |
| `ambi rot o3 head 512` | an order-3 bus rotated in place for a turning head, the matrix ramped | 441–444 µs | 4.1% |
| `ambi dec o2 12 spk 512` | order 2 (9 channels) decoded to the 12 icosahedron loudspeakers, max-rE | 220–221 µs | 2.1% |

- **The rotator dominates.** Each frame multiplies 9 + 25 + 49 = 83 entries (W passes as is; 2.11.3
  corrected "1 + 9 + 25 + 49 = 84"), every one
  interpolated between the old and the new matrix while the head moves: about 10 ns an
  entry. At first order it is 9 entries. Two places to look if a consumer needs it faster:
  - a steady head takes the unramped loop, which skips the interpolation;
  - the per-band products are short dot rows, a fit for the `dh_simd_row_*` kernels.
- Encoding is 16 gains a frame; decoding is a 12 × 9 matrix a frame, about 4 ns a
  multiply-add.
- None of the three allocates (`tests/ambisonics.tcyr`).

## 2.11.0 — DSD over PCM (two new rows)

Two new `bench_dsp.bcyr` rows for `src/dop.cyr`, on one second of stereo DSD64 (352,800
bytes a channel, 176,400 DoP frames, S32_LE). They ran six times on their own at a load
average near 2, and once in the full-file audit run. Ranges are the per-run minimums.

| row | what | alone | full file |
|-----|------|------:|------:|
| `dop pack 1s dsd64 st` | `dhvani_dop_pack` of the second | 5.55–5.59 ms | 5.55 ms |
| `dop unpack 1s dsd64 st` | `dhvani_dop_unpack` of its frames, every marker checked | 4.40–4.52 ms | 4.17 ms |

- **0.6% and 0.5% of real time,** about 16 ns a word to pack and 12 ns to unpack.
- The cost is linear in the rate, so DSD512 stereo would be near 4.5% to pack.
- Neither call allocates (`tests/dop.tcyr`). The packer writes one word at a time through
  `dh_dop_put`, which branches on the container. A per-container loop would be the first
  place to look if a consumer ever needs it faster; nothing asks for that.

## 2.10.3 — the 2.10.x close-out sweep (A/B, no new rows)

Every phase-vocoder frame's transforms now take real input (`dh_fft_real_fwd` / `_inv`: one
complex transform of N/2 and a separating pass, 196 → 104 µs at 2048), and the transient
engine was rebuilt (its detector scores against a frame a hop back, through a maximum filter,
and keeps each frame's region frequencies and magnitudes). The A/B runs the vocoder rows,
with two untouched controls, alone: the 2.10.2 bundle (the release) against 2.10.3's, six
rounds alternating which goes first, at a load average of 2.6–4.1. Each cell is the minimum
over the rounds; the last column is the median of the per-round ratios.

| row | 2.10.2 | 2.10.3 | min ratio | median ratio |
|-----|------:|------:|------:|------:|
| `stretch 1s st 1.25x` | 138.58 ms | 93.69 ms | 0.676 | 0.695 |
| `pitch 1s st +3 st` | 173.56 ms | 135.19 ms | 0.779 | 0.770 |
| `rt pitch +3 st 512` | 1.773 ms | 1.382 ms | 0.779 | 0.783 |
| `rt stretch 1.25 512` | 1.289 ms | 0.868 ms | 0.674 | 0.709 |
| `stretch 1s st locked` | 138.27 ms | 93.11 ms | 0.673 | 0.692 |
| `rt stretch lock 512` | 1.285 ms | 0.849 ms | 0.661 | 0.691 |
| `stretch 1s st trans` | 142.32 ms | 100.04 ms | 0.703 | 0.717 |
| `rt stretch trans 512` | 1.302 ms | 0.900 ms | 0.691 | 0.729 |
| `pitch 1s st formants` | 273.62 ms | 188.28 ms | 0.688 | 0.707 |
| `rt pitch formants` | 2.716 ms | 1.862 ms | 0.686 | 0.721 |
| `mbcomp 3b st 512` (untouched) | 220.74 µs | 208.34 µs | 0.944 | 0.991 |
| `denoise stereo 512` (untouched) | 439.53 µs | 440.12 µs | 1.001 | 0.995 |

- **The vocoder is 22–33% faster**, every round: the transforms are about 40% of a frame's
  work and now take half the time. The pitch rows gain less, as their sinc read-back is
  unchanged.
- **Transients on** cost 3.6% (real time) to 6.8% (offline) on steady input, against 0.4–2.4%
  in 2.10.1: the detector's maximum filter and the frames' bookkeeping. **Formants on** cost
  39% over the plain pitch shift (58% in 2.10.2), their two transforms now real too.

## 2.10.2 — formant preservation (A/B, two new rows)

The engine's pump gained the formant step, behind `set_formants`. Off, the output is
2.10.1's bit for bit. The A/B runs the vocoder rows (the transient rows now in both files),
with two untouched controls, alone: the 2.10.1 bundle (the release) against 2.10.2's, six
rounds alternating which goes first, at a load average of 1.9–3.1. Each cell is the
minimum over the rounds; the last column is the median of the per-round ratios.

| row | 2.10.1 | 2.10.2 | min ratio | median ratio |
|-----|------:|------:|------:|------:|
| `stretch 1s st 1.25x` | 138.35 ms | 138.13 ms | 0.998 | 0.998 |
| `pitch 1s st +3 st` | 173.22 ms | 172.69 ms | 0.997 | 0.999 |
| `rt pitch +3 st 512` | 1.752 ms | 1.768 ms | 1.009 | 1.006 |
| `rt stretch 1.25 512` | 1.288 ms | 1.281 ms | 0.995 | 0.995 |
| `stretch 1s st locked` | 138.31 ms | 138.07 ms | 0.998 | 0.997 |
| `rt stretch lock 512` | 1.280 ms | 1.282 ms | 1.002 | 1.002 |
| `stretch 1s st trans` | 141.80 ms | 141.79 ms | 1.000 | 0.999 |
| `rt stretch trans 512` | 1.299 ms | 1.300 ms | 1.001 | 1.000 |
| `mbcomp 3b st 512` (untouched) | 220.02 µs | 220.06 µs | 1.000 | 1.002 |
| `denoise stereo 512` (untouched) | 428.93 µs | 439.64 µs | 1.025 | 1.005 |

- **Off, it costs nothing measurable:** every vocoder row within −0.5% .. +0.9%, the
  rounds' signs mixed, as the controls' (+0.0% and +2.5%).
- **On, the formants cost 54–58%:** two complex FFTs a channel a frame (the cepstrum and
  back), as many as the analysis and synthesis take, and a log and an exp per bin. Every
  one of those transforms is a complex FFT of real input; a real-input transform would
  halve them all, for the whole vocoder, which is a change of its own.

| row | 2.10.2 | off |
|-----|------:|------:|
| `pitch 1s st formants` (offline +3 st, 1 s stereo, `DH_PV_OPT_FORMANTS`) | 272.42 ms | 172.69 ms |
| `rt pitch formants` (real time +3 st, `process()` of 512 stereo, `set_formants(1)`) | 2.714 ms | 1.768 ms |

## 2.10.1 — transients (A/B, two new rows)

The engine's pump gained the transient detector, the onset's two looks, the hold and its
payback, all behind `set_transients`. Off, the output is 2.10.0's bit for bit. The A/B runs
the vocoder rows, with two untouched controls, alone: the 2.10.0 bundle (the release)
against 2.10.1's, six rounds alternating which goes first, at a load average of 1.6–2.3.
Each cell is the minimum over the rounds; the last column is the median of the per-round
ratios.

| row | 2.10.0 | 2.10.1 | min ratio | median ratio |
|-----|------:|------:|------:|------:|
| `stretch 1s st 1.25x` | 131.73 ms | 131.25 ms | 1.00 | 0.99 |
| `pitch 1s st +3 st` | 171.67 ms | 164.09 ms | 0.96 | 0.99 |
| `rt pitch +3 st 512` | 1.690 ms | 1.666 ms | 0.99 | 0.99 |
| `rt stretch 1.25 512` | 1.230 ms | 1.213 ms | 0.99 | 1.00 |
| `stretch 1s st locked` | 136.39 ms | 130.30 ms | 0.96 | 1.00 |
| `rt stretch lock 512` | 1.223 ms | 1.201 ms | 0.98 | 1.00 |
| `mbcomp 3b st 512` (untouched) | 207.41 µs | 206.06 µs | 0.99 | 0.99 |
| `denoise stereo 512` (untouched) | 426.19 µs | 413.88 µs | 0.97 | 0.98 |

- **Off, it costs nothing measurable.** The first A/B did not show that. The pump summed
  the magnitudes and ran the detector on every frame, transients on or off, and every
  vocoder row came out 0.7–1.2% slower than 2.10.0, the locked offline row 2.9%, in every
  round, at a load of 1.1–1.8. The detector now runs only while transients are on, and the
  magnitudes are summed only for it or for the lock across channels.
- **On, the detector costs 0.4–2.4% on steady input.** It sums the channels' magnitudes and
  scores each frame. An attack adds three FFTs per channel (the frame centred on it, the
  risen bins back in time, the moved frame), which these rows do not reach:

| row | 2.10.1 | off |
|-----|------:|------:|
| `stretch 1s st trans` (offline 1.25x, 1 s stereo, `DH_PV_OPT_TRANSIENTS`) | 134.45 ms | 131.25 ms |
| `rt stretch trans 512` (real time 1.25, push 512 and pull, `set_transients(1)`) | 1.218 ms | 1.213 ms |

## 2.10.0 — the stereo phase lock (A/B, two new rows)

The vocoder's frame code was split (analysis, phase step, resynthesis) and the engine's
pump gained the locked path. The default (unlocked) output is 2.9.5's bit for bit. The A/B
runs the vocoder rows, with two untouched controls, alone: the 2.9.5 bundle (the release)
against 2.10.0's, six rounds alternating which goes first, at a load average of 3.4–4.5.
Each cell is the minimum over the rounds; the last column is the median of the per-round
ratios.

| row | 2.9.5 | 2.10.0 | min ratio | median ratio |
|-----|------:|------:|------:|------:|
| `stretch 1s st 1.25x` | 142.36 ms | 141.80 ms | 1.00 | 1.00 |
| `pitch 1s st +3 st` | 178.12 ms | 177.60 ms | 1.00 | 1.00 |
| `rt pitch +3 st 512` | 1.817 ms | 1.817 ms | 1.00 | 1.00 |
| `rt stretch 1.25 512` | 1.318 ms | 1.321 ms | 1.00 | 1.00 |
| `mbcomp 3b st 512` (untouched) | 224.75 µs | 224.78 µs | 1.00 | 1.01 |
| `denoise stereo 512` (untouched) | 447.37 µs | 450.71 µs | 1.01 | 1.00 |

- **The split costs nothing measurable.**
- **The lock costs nothing either.** Each peak's phase is propagated once for all the
  channels instead of once per channel, which pays for summing the magnitudes:

| row | 2.10.0 | unlocked |
|-----|------:|------:|
| `stretch 1s st locked` (offline 1.25x, 1 s stereo, `time_stretch_locked_win`) | 141.68 ms | 141.80 ms |
| `rt stretch lock 512` (real time 1.25, push 512 and pull, `set_channel_lock(1)`) | 1.313 ms | 1.321 ms |

## 2.9.5 — the 2.9.x close-out sweep (A/B, no new rows)

The sweep changed paths that eight existing rows take: the SMF reader's event count, the
quarter-frame and clock generators' message count, the UMP assembler's SysEx7 interruption
rule, and the MPE receiver's Mode 4 note-on. The A/B runs 2.9.4's bench file on the 2.9.4
bundle (the release) and on 2.9.5's, alternating which goes first each round.

**The first full-file A/B found four costs, and each was removed before release:**
- the new block-count checks in the clock (+21%) and reverse quarter-frame (+15%)
  generators ran on every block. They now run only for a block long enough to pass the
  cap, and the reverse walk keeps its hoisted products;
- the SysEx7 interruption search walked the slots for every 128-bit packet (+11% SysEx8,
  +5% data set). A group mask now skips it unless that group may have a SysEx7 open;
- the Mode 4 walk looked for an idle voice during legato too (+12%), which needs none;
- the SMF reader's new count nested a call per event (+8%); it is inline now.

**After the fixes,** the MIDI rows were run alone, six rounds, at a load average of 11–17
(other jobs on the box). Each cell is the minimum over the rounds; the last column is the
median of the per-round ratios.

| row | 2.9.4 | 2.9.5 | min ratio | median ratio |
|-----|------:|------:|------:|------:|
| `midi clock ticks 512` | 82 ns | 78 ns | 0.95 | 0.99 |
| `mtc qf 512 (29.97df)` | 176 ns | 173 ns | 0.98 | 1.01 |
| `mtc qf rev 512 29.97` | 126 ns | 124 ns | 0.98 | 1.00 |
| `mtc qf 512 ump 29.97` | 219 ns | 207 ns | 0.95 | 1.01 |
| `ump sysex8 1 KB rt` | 24.282 µs | 23.442 µs | 0.97 | (noisy) |
| `ump mds 64 KB rt` | 1.499 ms | 1.453 ms | 0.97 | 1.00 |
| `ci discovery read` | 206 ns | 206 ns | 1.00 | 1.01 |
| `ci mpe respond` | 374 ns | 370 ns | 0.99 | 1.00 |
| `mpe mode 4 64 notes` | 23.337 µs | 13.344 µs | **0.57** | **0.61** |
| `mpe legato 64 notes` | 9.002 µs | 8.887 µs | 0.99 | (noisy) |
| `sysex 1.0 rx 1 KB` (untouched) | 10.404 µs | 9.962 µs | 0.96 | 0.99 |

The SMF rows, alone with an untouched control, eight rounds (load 16 falling to 6):

| row | 2.9.4 | 2.9.5 | min ratio | median ratio |
|-----|------:|------:|------:|------:|
| `smf parse 10k events` | 785.7 µs | 803.3 µs | 1.02 | 1.02 |
| `smf write 10k events` | 590.2 µs | 585.5 µs | 0.99 | 0.99 |
| `smf to_clip 10k ev` | 1.792 ms | 1.765 ms | 0.98 | 0.96 |
| `smf lenient 10k ev` | 795.1 µs | 806.6 µs | 1.01 | 1.01 |
| `smf salvage 10k ev` | 794.6 µs | 810.1 µs | 1.02 | 1.01 |
| `sysex 1.0 rx 1 KB` (untouched) | 9.613 µs | 9.383 µs | 0.98 | 0.98 |

- **A Mode 4 note-on is about 40% cheaper:** about 210 ns where it was 365. The idle
  voice comes from the walk that stops the held note, instead of a second walk in
  `note_on`.
- **Strict SMF parsing costs about 2% more** (1.8 ns an event): the reader counts the
  events `write()` will emit, which makes every file that parses also write.
- **Everything else is within noise.** Full-file runs at this load moved every row
  together, by −1.5% in one and +2.2% in the next: drift, as in 2.9.4.

**What the sweep's fixes remove** (auditor probes, not bench rows):

| case | 2.9.4 | 2.9.5 |
|------|------:|------:|
| merged tempo map, 2 interleaved tracks × 16,000 tempos | 6.49 s | 16 ms |
| first `to_clip` of a tempo map copied into 8 tracks (1.09 MB) | 1.24 s | 93 ms |
| `track_to_clip` of an empty track (allocated) | 51,184 B | 2,032 B |
| lane-per-track import of 4,096 tracks (allocated) | 209.6 MB | 8.3 MB |
| `clip_merge` of 2 × 16,000 interleaved bends | 2.24 s | 2.1 ms |
| `clip_merge` of 2 × 16,000 appended bends | 1.1 ms | 1.5 ms |

## 2.9.4 — MIDI-CI (A/B, two new rows)

The MPE receiver gained the profile's checks on its RPN, MCM and mode-message paths, which
no bench row takes, and the bundle gained `midi_ci.cyr`. The A/B is three trees on 2.9.3's
bench file, run back to back in each of two rounds:
- the 2.9.3 bundle (commit f4b1157, the release);
- 2.9.4's;
- 2.9.4's without `midi_ci.cyr`, to tell the module's presence from the receiver's changes.

Each cell is the better round's minimum.

| row | 2.9.3 | 2.9.4 | 2.9.4 / 2.9.3 | without `midi_ci` / 2.9.3 |
|-----|------:|------:|------:|------:|
| `mpe rx 64 expr msgs` | 8.472 µs | 8.476 µs | 1.00 | 1.02 |
| `mpe 15-note chord rt` | 13.921 µs | 13.546 µs | 0.97 | 0.99 |
| `mpe rac zone of 15` | 688 ns | 668 ns | 0.97 | 0.99 |
| `mpe mode 4 64 notes` | 21.297 µs | 21.272 µs | 1.00 | 1.01 |
| `mpe legato 64 notes` | 8.143 µs | 8.193 µs | 1.01 | 1.02 |
| `sysex 1.0 rx 1 KB` | 9.558 µs | 9.440 µs | 0.99 | 1.00 |
| `ump sysex8 1 KB rt` | 22.185 µs | 22.301 µs | 1.01 | 1.00 |
| every row, median of 63 | | | 0.99 | 1.01 |

- **No changed path costs anything measurable.**
- **A two-tree A/B showed a uniform shift, which was drift.** The first two-tree A/B, old
  run before new, read every row about 3% slower in 2.9.4: the median over all 63 rows was
  +3.3%, the untouched SMF, stretch and denoise rows included. Reversing the order for two
  more rounds did not move it, and with dead code eliminated it shrank to +1.6%. Run three
  trees back to back per round, it is gone (−0.8%). That is drift between batches, not
  2.9.4.

The two rows below are new in 2.9.4. Each figure is the minimum of one run of the full
file:

| row | 2.9.4 |
|-----|------:|
| `ci discovery read` (a Reply to Discovery read into a `DhCiMsg`) | 190 ns |
| `ci mpe respond` (an MPE Profile details inquiry answered: read, the reply written) | 316 ns |

## 2.9.3 — SysEx content (A/B, two new rows)

The UMP assembler checks for a Mixed Data Set before it reads a SysEx packet; the rest is
new code. The table is an interleaved A/B of the 2.9.2 bundle (commit 473080d, the
release) and 2.9.3's, on 2.9.2's bench file: two rounds each, old first. The load average
rose to about 6 during the first round, so each cell is the better round's minimum.

| row | 2.9.2 | 2.9.3 | 2.9.3 / 2.9.2 |
|-----|------:|------:|------:|
| `sysex 1.0 rx 1 KB` | 9.299 µs | 9.303 µs | 1.00 |
| `ump sysex8 1 KB rt` | 21.83 µs | 21.88 µs | 1.00 |
| `mtc qf 512 ump 29.97` | 193 ns | 192 ns | 0.99 |
| `clock follow ump + bpm` | 55 ns | 55 ns | 1.00 |

- **The SysEx paths cost nothing measurable.** Two G.711 rows, which the release does not
  touch, read 7% faster, inside the 52–68% spread of the disturbed 2.9.2 round.

The two rows below are new in 2.9.3. Each figure is the minimum of one run of the full
file:

| row | 2.9.3 |
|-----|------:|
| `ump mds 64 KB rt` (65,536 bytes, two chunks, encoded and reassembled) | 1.372 ms |
| `sysex identity rt` (an Identity Reply with a 3-byte ID, written and read) | 101 ns |

- **A Mixed Data Set costs about 21 ns a byte,** the same rate as SysEx8 (21.6 µs for
  1 KB): both carry 8-bit data in 128-bit packets, through the same slots.

## 2.9.2 — UMP system messages (A/B, two new rows)

The release adds UMP code beside the byte paths and changes no benchmarked path: the
reader refactor touches no row. The table is an interleaved A/B of the 2.9.1 bundle
(commit 0a3bc29, the release) and 2.9.2's, on 2.9.1's bench file: two rounds each, old
first, at a load average of about 4. Each cell is the better round's minimum.

| row | 2.9.1 | 2.9.2 | 2.9.2 / 2.9.1 |
|-----|------:|------:|------:|
| `midi clock ticks 512` | 72 ns | 74 ns | 1.03 |
| `clock follow F8 + bpm` | 39 ns | 38 ns | 0.97 |
| `mtc qf 512 (29.97df)` | 157 ns | 160 ns | 1.02 |
| `mtc qf rev 512 29.97` | 113 ns | 115 ns | 1.02 |
| `sysex 1.0 rx 1 KB` | 9.250 µs | 9.313 µs | 1.01 |

- **Every row is within its own round-to-round spread** (up to 2.8%). Three rows the
  release does not touch moved 5.6–6% (`moddelay stereo 512`, `rt stretch 1.25 512`,
  `sat 4x os stereo 512`), within their spreads of 5–7%.

The two rows below are new in 2.9.2. Each figure is the minimum of one run of the full
file, with its byte counterpart from the same run:

| row | 2.9.2 | as bytes |
|-----|------:|------:|
| `clock follow ump + bpm` (a timing-clock word on the followed group) | 55 ns | 39 ns |
| `mtc qf 512 ump 29.97` (a block's quarter frames, then their words) | 195 ns | 162 ns |

- **A UMP clock word costs about 16 ns more than the byte:** the word is read and its
  group checked before it goes through the byte path.
- **Turning a block's quarter frames into words costs about 33 ns:** one pass to check the
  bytes, one to write the words, so a refusal changes nothing.

## 2.9.1 — MIDI 1.0 gaps (A/B, three new rows)

The MPE receiver gained a mode branch in its CC dispatch and a Mode 4 check on note-on,
and the MTC follower a direction. The table is an interleaved A/B of the 2.9.0 bundle
(commit 5dedc6c, the release; its dist rebuilt byte for byte) and 2.9.1's, on 2.9.0's
bench file: two rounds each, old first, at a load average of about 4. Each cell is the
better round's minimum, and no other of the file's 56 rows moved more than 5%.

| row | 2.9.0 | 2.9.1 | 2.9.1 / 2.9.0 |
|-----|------:|------:|------:|
| `mpe rx 64 expr msgs` | 8.543 µs | 8.606 µs | 1.01 |
| `mpe 15-note chord rt` | 13.42 µs | 13.60 µs | 1.01 |
| `mpe rac zone of 15` | 668 ns | 672 ns | 1.01 |
| `mtc qf 512 (29.97df)` | 163 ns | 162 ns | 0.99 |
| `midi clock ticks 512` | 75 ns | 74 ns | 0.99 |
| `clock follow F8 + bpm` | 40 ns | 40 ns | 1.00 |

- **No row on a changed path costs anything measurable.** The chord row's 1.3% is inside
  its own round-to-round spread (2.5%).

The three rows below are new in 2.9.1, so they have no A/B. Each figure is the minimum of
one run of the full file:

| row | 2.9.1 |
|-----|------:|
| `mtc qf rev 512 29.97` (a block played in reverse) | 118 ns |
| `mpe mode 4 64 notes` (15 Mode 4 members, a 16-voice pool) | 21.52 µs |
| `mpe legato 64 notes` (the same with legato on) | 8.321 µs |

- **Reverse quarter frames cost less than forward ones** (118 ns against 162 ns). The
  reverse form finds its first quarter frame with one division. The forward form makes an
  estimate, then checks it against the quarter frames on either side.
- **A Mode 4 note-on costs about 340 ns.** It walks the 16-voice pool to stop the held note,
  then allocates a voice, which steals the oldest once the pool is full.
- **A legato note-on costs about 130 ns,** one walk of the pool, with no allocation.

## 2.9.0 — SMF extras (A/B, three new rows)

The reader gained lenient branches at its fault sites, and the tempo lookups go through a
per-track map. `to_clip` was rebuilt to gather each kind of event, then order it by one
stable sort. The table is an interleaved A/B of the 2.8.3 bundle (commit c21b0f4) and
2.9.0's: five rounds, alternating which goes first. The load average was 8–11 from other
sessions' jobs, so each cell is the best of the five rounds' minimums. The last three
rows are control rows the release does not touch.

| row | 2.8.3 | 2.9.0 | 2.9.0 / 2.8.3 |
|-----|------:|------:|------:|
| `smf parse 10k events` | 834.7 µs | 806.4 µs | 0.97 |
| `smf write 10k events` | 627.1 µs | 603.8 µs | 0.96 |
| `smf to_clip 10k ev` (new row; runs on both) | 1.698 ms | 1.848 ms | 1.09 |
| `midi clock ticks 512` | 81 ns | 77 ns | 0.95 |
| `clock follow F8 + bpm` | 42 ns | 42 ns | 1.00 |
| `sysex 1.0 rx 1 KB` | 10.06 µs | 9.89 µs | 0.98 |

- **Parse and write show no cost.** Their 3–4% gain is no larger than the untouched
  control rows' spread under this load.
- **`to_clip` costs 8% more on one track.**
  - The `to_clip` row was measured in a separate five-round A/B, and the five rounds'
    ratios ran 1.05 to 1.12, with a median of 1.08.
  - That is about 30 ns a note: the build makes a second pass, gathering every event,
    then adding it in order, where 2.8.3 added each note as it closed.
  - The second pass is what keeps several tracks linear. 16 tracks × 3,000 notes and CCs
    went from 38 s to 0.14 s (`tests/smf.tcyr` asserts under 1 s).
  - Two cuts brought the cost down from 13%: fetching each track's tempo map once, not
    per event, and skipping the order vec when a list is already sorted.

The two lenient rows are new in 2.9.0, so they have no A/B. Each figure is the minimum of
two runs at a load average of about 1.5:

| row | 2.9.0 |
|-----|------:|
| `smf lenient 10k ev` (a valid file) | 721 µs |
| `smf salvage 10k ev` (a velocity byte of 0xE4 at the first note) | 725 µs |

- **A valid file reads leniently at the cost of a plain parse,** in one strict pass. A
  first version checked strictly and then parsed, at 1.10 ms.
- **A broken file costs one more pass,** but its strict attempt stops at the fault. Here
  that is the first note, so the cost is about one parse.

## 2.8.3 — the 2.8.x close-out sweep (A/B, no new rows)

The sweep put code on two hot paths:
- the stretcher's read-back checks for a glide on every output frame;
- the low-latency resampler's allpass branches tested their outputs for overflow, two
  tests a sample. That first scheme has since been replaced by one entry test; see the
  second round below.

The resampler's `process()` also gained an up-front check, once a call. The table below is
an interleaved A/B of the 2.8.2 and 2.8.3 bundles over the rows that run these paths:
three rounds, alternating which goes first, at a load average of 5–6. Each cell is the
best of the three rounds' minimums.

| row | 2.8.2 | 2.8.3 | 2.8.3 / 2.8.2 |
|-----|------:|------:|------:|
| `stretch 1s st 1.25x` | 149.4 ms | 145.3 ms | 0.97 |
| `pitch 1s st +3 st` | 185.5 ms | 182.5 ms | 0.98 |
| `rt pitch +3 st 512` | 1.876 ms | 1.854 ms | 0.99 |
| `rt stretch 1.25 512` | 1.374 ms | 1.343 ms | 0.98 |
| `rs rt 512 st 48k` | 909.7 µs | 909.9 µs | 1.00 |
| `rs rt 1s st 48k` | 79.6 ms | 79.5 ms | 1.00 |
| `rs rt 768k->44.1k 4096` | 621.1 µs | 623.8 µs | 1.00 |
| `rs mp 512 st 48k` | 488.7 µs | 490.6 µs | 1.00 |
| `rs mp 768k->44.1k 4096` | 439.9 µs | 448.2 µs | 1.02 |

- **No cost shows above the noise.** Each row's own three rounds spread 3–5%.
- The stretcher rows coming out 1–3% faster is layout, not the change, which only adds a
  branch (2.7.1 measured ±5% layout shifts on untouched rows).
- The stage FIFOs' smaller sizes cut memory, not time, at these rates.

**Second round: the bypass rule and the IIR entry screen.** Two later A/Bs of the final
bundle against 2.8.2, at a load average of 0.6–0.9, three rounds each:
- the rows the bypass work touches;
- the rows the IIR screen touches.

The table gives each row's ratio of best minimums. Its absolute times moved between the
two sessions with the machine, but each A/B was interleaved within itself.

| row | 2.8.3 / 2.8.2 | spread, 2.8.2's own rounds |
|-----|------:|------:|
| `svf lp stereo 512` | 1.000 | 1.011 |
| `delay stereo 512` | 1.002 | 1.011 |
| `moddelay stereo 512` | 0.987 | 1.006 |
| `reverb stereo 512` | 1.011 | 1.005 |
| `eq 3-band stereo 512` | 1.000 | 1.011 |
| `comp stereo 512` | 0.991 | 1.010 |
| `mbcomp 3b st 512` | 0.992 | 1.005 |
| `mbcomp ld4095 st 512` | 0.980 | 1.005 |
| `biquad per-sample` / `svf per-sample` (hotpath) | 1.000 / 1.000 | 1.125 / 1.036 |
| `biquad stereo 256f` (hotpath) | 1.003 | 1.008 |
| `rs rt 512 st 48k` | 1.005 | 1.012 |
| `rs mp 512 st 48k` | 1.002 | 1.005 |
| `rs mp 768k->44.1k 4096` | 1.010 | 1.003 |
| `sat 2x os stereo 512` (linear) | 1.000 | 1.002 |
| `sat 2x mp stereo 512` | **1.026** | 1.002 |
| `sat 4x mp stereo 512` | **1.044** | 1.002 |

- **The bypass rule costs nothing a block.** The parametric EQ checks each band's
  remembered flag and the graphic EQ one flag; neither shows.
- **The minimum-phase oversampler pays 2.6% at 2× and 4.4% at 4×** for its IIR entry
  screens: one integer test per input sample, and one per top-rate sample the stage hands
  back.
  - The IIR itself is cheap, so those tests show.
  - The first 2.8.3 scheme, which tested every branch output and cleared the state per
    sample, cost 8.7% and 12.5% on the same rows (and 1.8–1.9% on the `rs mp` rows),
    before the bound on the entry made it unnecessary.

## 2.8.2 — graph-node forms (new rows)

Two new `bench_dsp.bcyr` rows. They do the same work, through the graph and directly, each
with its own processors. Both come from two full-file audit runs at a load average near 6.

| row | what | 1st run | 2nd run |
|-----|------|--------:|--------:|
| `graph 4 nodes st 512` | one graph cycle: a source node, then compressor, limiter, 2× minimum-phase saturator and denoiser nodes, 512 stereo frames | 1.108 ms | 1.026 ms |
| `direct 4 procs st 512` | the source's copy, then the same four processors called directly | 1.082 ms | 1.013 ms |

- **The graph costs 13–26 µs a cycle over the direct calls**, 1.3–2.4%. That is the node
  dispatch, each node's copy of input 0 into its output, and the processor zeroing each
  output first.
- A cycle allocates nothing (`tests/graph_nodes.tcyr` measures a chain of every node).
- The four processors dominate: the 2× saturator is about 0.22 ms and the denoiser about
  0.5 ms of the 1 ms.

## 2.8.1 — low-latency filter options (new rows)

Five new `bench_dsp.bcyr` rows, each set against the linear-phase row for the same work.
The first four come from the full-file audit run at a load average near 3; the crossover
row comes from a later full-file run at a load average near 6.

| work | linear phase | low latency |
|------|-------------:|------------:|
| one 512-frame stereo block, 44.1 → 48 kHz GOOD, primed (`rs rt` / `rs mp 512 st 48k`) | 0.910 ms | 0.488 ms |
| one 4,096-frame mono block, 768 → 44.1 kHz GOOD (`rs rt` / `rs mp 768k->44.1k 4096`) | 0.628 ms | 0.437 ms |
| 512 stereo frames, saturator inside 2× GOOD (`sat 2x os` / `sat 2x mp`) | 0.426 ms | 0.210 ms |
| the same at 4× (`sat 4x os` / `sat 4x mp`) | 0.657 ms | 0.391 ms |
| 512 stereo frames, 3 bands (200 / 2,000 Hz), 4,095-tap FIR crossover (`mbcomp lp4095` / `mbcomp ld4095 st 512`, delay 255) | 1.733 ms | 1.685 ms |

- **The low-delay crossover costs the same as the linear-phase one.** Its convolutions are
  the same length; only the top band's delay line is shorter. Its latency is 511 frames
  against 2,303.
- **The linear-phase crossover did not slow down.** `lp4095` read 1.45 ms in 2.4.3 and
  1.73 ms in this audit run. A separate A/B ran the 2.8.0 module (compiled beside 2.8.1's
  under other names) and the two 2.8.1 forms, each on its own block, alternated for three
  rounds at a load average near 4. Every row read 1.55–1.58 ms: 2.8.0 linear phase, 2.8.1
  linear phase, and 2.8.1 low delay. The rise is the machine's load.
- **The low-latency resampler and oversampler cost 30–51% less.**
  - The oversampler's halfbands are 10 allpass sections against 40 FIR taps a side.
  - The resampler's fractional kernel shrinks from about 80 taps a side to 8, and its IIR
    halfbands run at rates near the source.
- A 512-frame stereo block at 44.1 → 48 kHz now costs 4% of the 11.6 ms it carries.
- **Rows filtered out of the full file read differently.** Every row works in place on
  one shared input buffer, so a filtered run hands each row a different signal. One
  filtered run had `sat 1x` at 108 µs against 13 µs in the full file. Compare rows from
  the same run only.

## 2.8.0 — the streaming resampler (new rows)

Three new `bench_dsp.bcyr` rows for `DhResampler`, each primed, so `process()` runs its
fixed schedule. They ran three times, alternating with the offline row on the same second
of audio, at a load average of 4–6 (another session's tests); ranges over the runs.

| row | what | time |
|-----|------|-----:|
| `rs rt 512 st 48k` | one 512-frame stereo block, 44.1 → 48 kHz GOOD | 0.910–0.939 ms |
| `rs rt 1s st 48k` | 86 such blocks (1 s) | 79.4–81.4 ms |
| `rs hq 1s st 48k` | the offline call on 1 s of the same rate pair (control) | 98.5–103.4 ms |
| `rs rt 768k->44.1k 4096` | one 4,096-frame mono block, GOOD | 0.625–0.633 ms |

- **Real-time share:**
  - a 512-frame stereo block carries 11.6 ms of audio, so its 0.91 ms is 8%;
  - a 4,096-frame block at 768 kHz carries 5.3 ms, so 0.63 ms is 12%.
- **Streamed costs less than offline** for the same second, by about 20%. The arithmetic
  is the same; the offline call also allocates and fills an output-long buffer per stage.
- The per-frame code goes through FIFO accessors (`dh_rsr_fifo_at`) on every tap read in
  the edge loop, and once per frame in the interior loop. That is the first place to look
  if a lower cost is ever needed. Nothing asks for one yet. (2.12.8: a film's sound did, and it was the weights
  that cost most. See that release's section.)

## 2.7.2 — hardening guards (A/B against 2.7.1)

The 2.7.2 bundle against the 2.7.1 bundle, in alternating order, on every row whose code
gained a guard, plus untouched rows as controls. Four new `hotpath.bcyr` rows cover guarded
paths no row timed: the triangle oscillator, the LFO tick, the gain-smoother step and a
biquad redesign. Another session's test runs loaded the box for the first passes (load
average 8–10), which doubled some rounds. The table is from a later pass at load 3, six
rounds per side, giving each side's minimum and median.

| row | guard | 2.7.1 min / med | 2.7.2 min / med |
|-----|-------|----------------:|----------------:|
| `osc_sample sine` | non-finite phase → 0 (first form; wrap below) | 47 / 51 ns | 47 / 52 ns |
| `osc_sample triangle` (new) | phase, integrator (first form) | 39 / 40 ns | 38 / 41 ns |
| `lfo tick sine` (new) | non-finite phase → 0 (first form) | 48 / 51 ns | 49 / 52 ns |
| `gain smoother step` (new) | non-finite target skipped | 10 / 11 ns | 10 / 11 ns |
| `biquad set_params` (new) | coefficient-sum test | 126 / 135 ns | 132 / 142 ns |
| `moddelay stereo 512` | per-block increment test | 63.8 / 65.3 µs | 63.3 / 64.1 µs |
| `conv 4k-ir st 512` | per-sample input test | 557.0 / 564.2 µs | 556.4 / 562.7 µs |
| `biquad per-sample` (control) | — | 24 / 26 ns | 25 / 26 ns |
| `svf lp stereo 512` (control) | — | 15.0 / 15.2 µs | 14.9 / 15.2 µs |
| `delay stereo 512` (control) | — | 15.5 / 15.7 µs | 15.6 / 15.7 µs |
| `eq 3-band stereo 512` (control) | — | 23.6 / 23.9 µs | 24.2 / 24.6 µs |

- **Per-sample and per-block guards cost within noise:** ±1 ns per sample, under 1% per
  block. The untouched control rows moved by as much (up to +2.3%).
- **A biquad redesign costs 6 ns more (+5%)**, for the five-coefficient sum. It is paid per
  `set_params`, not per sample.
- **The finiteness tests read the exponent bits.** `(x & 0x7FF0000000000000) ==
  0x7FF0000000000000` is true for a NaN or ±Inf. The first build used
  `f64_lt(f64_abs(x), +Inf)`, and the triangle oscillator measured 40 → 44–45 ns. The bit
  test brought it back to 2.7.1's figure.
- **The oscillator and LFO phase wrap** (added after the table, at load 3–4, six rounds):
  `osc_sample sine` 51 / 51 ns, `osc_sample triangle` 40 / 40 ns, `lfo tick sine` 52 / 51 ns
  (2.7.1 / 2.7.2 minimums). The wrap's test is one integer compare of the sign and
  exponent bits, `(phase >> 52) >= 0x3FF`. A first form, two float compares (≥ 1, then
  < 0), cost both 2 ns a sample (40 → 42 ns, 51 → 53 ns).
- `bench_compare.bcyr` (loaded box, six rounds): `r128 stereo_1s` +1.0%,
  `dynamics mono_1s` −0.7%, `biquad_lp stereo_1s` +1.6% on minimums, all inside that
  run's noise.

## 2.7.1 — the untaken refactors (isolated A/Bs, then against 2.7.0)

Each refactor was measured on its own: the bundle just before it against the bundle with
it, four runs per side in alternating order. Only the rows its code runs were measured,
along with untouched rows as controls. Against 2.7.0 as a whole, rows whose code did not
change moved by up to ±5% (code layout), so a gain that small is only believed when the
isolated pair shows it. The table gives each kept change's isolated result, per-run
minimums.

| change | row | before | after |
|--------|-----|-------:|------:|
| stretcher accessor hoist | `pitch 1s st +3 st` | 181.2–182.4 ms | 177.8–179.6 ms |
| | `rt stretch 1.25 512` | 1.30 ms | 1.27–1.28 ms |
| halfband decimator split | `rs hq 768k->44.1k 1s` | 121.3–125.6 ms | 96.7–103.4 ms |
| halfband interpolator split | `rs hq 44.1k->768k 1s` | 114.0–116.9 ms | 103.9–106.4 ms |
| denoiser locals | `denoise stereo 512` | 452.7–455.2 µs | 442.5–455.5 µs |
| clock-follower running sum | `clock follow F8 + bpm` (new) | 168–169 ns | 38–39 ns |
| single-pass MPE Reset All Controllers | `mpe rac zone of 15` (new) | 3.41–3.63 µs | 0.66–0.68 µs |
| direct G.711 i16 loops | `g711 alaw i16 rt 4096` (new) | 91.6–92.5 µs | 85.5–86.3 µs |

**Dropped: the multiband FIR single scrub.** Against 2.7.0 it looked 1.5–2.3% faster on
`mbcomp lp4095 st 512`. In isolation it gave 1.448 / 1.447 / 1.450 / 1.536 ms before and
1.530 / 1.441 / 1.452 / 1.526 ms after, which is no win. The convolution dominates that
row.

**The vocoder against 2.6.3.** 2.7.0 had made the offline calls 3–5% slower. Three runs of
each bundle, minimums:

| row | 2.6.3 | 2.7.0 | 2.7.1 |
|-----|------:|------:|------:|
| `stretch 1s st 1.25x` | 144.1 / 141.6 / 141.0 ms | 148.9 / 146.7 / 145.4 ms | 142.2 / 139.0 / 137.9 ms |
| `pitch 1s st +3 st` | 179.1 / 176.6 / 179.1 ms | 185.6 / 182.1 / 180.8 ms | 178.0 / 174.3 / 171.9 ms |

The 2.7.0 trial hoisted only the input read and recovered about half. With the hop's
FIFO writes hoisted too, the offline vocoder is now 1–4% faster than 2.6.3.

**Every row, 2.7.0 against 2.7.1** (four runs, load 1.7–2.5; ratios 2.7.0 / 2.7.1, so above 1
means 2.7.1 is faster):
- **The changed rows:**
  - `rs hq 768k->44.1k` 1.20–1.21;
  - `rs hq 44.1k->768k` 1.05–1.14;
  - `rt stretch` 1.06–1.10;
  - `rt pitch` 1.05–1.06;
  - `stretch` / `pitch 1s` 1.00–1.05;
  - `denoise 1s stereo` 1.03–1.06;
  - `g711 alaw i16` 1.06–1.09;
  - the follower 4.2–4.5;
  - MPE Reset All Controllers 5.4–5.7.
- **`waveform 1s stereo` is 0.92–0.97, 3–8% slower in every run.** Its code and
  everything it calls (`dh_imin`, `dh_vec_data`) are unchanged, so this is the bundle's
  layout, as the FFT rows were in 2.6.3.
- **Every other row** is 0.92–1.05, in no direction.

## 2.7.0 — the offline vocoder on the streaming engine (A/B against 2.6.3)

The same `tests/bench_dsp.bcyr`, run against the committed 2.6.3 bundle and the 2.7.0
one. There were four runs per side: two with 2.7.0 first and two with 2.6.3 first, at a load
average of 2.1–2.4. Each ratio is 2.6.3 / 2.7.0 per run, so below 1 means 2.7.0 is
slower.

| row | runs 1 / 2 / 3 / 4 | why |
|-----|-------------------:|-----|
| `stretch 1s st 1.25x` | 1.00 / 0.95 / 0.97 / 0.95 | the offline calls now run the engine (below) |
| `pitch 1s st +3 st` | 0.97 / 0.97 / 0.96 / 0.96 | the same |
| `rt pitch` / `rt stretch` | 0.98–1.04 | the engine itself is unchanged |
| every other row | 0.94–1.08, no direction | untouched code; noise at this load |

**The offline vocoder is 3–5% slower** (146 → 151 ms for the 1.25× stretch, 181 → 187 ms
for the pitch shift). That pays for scratch that no longer grows with the length: for 2 s
of stereo at ×4, 0.6 MB in place of 11.4 MB (ADR 008, *Amended in 2.7.0*).
- **About half is the engine's input read.** `dh_str_pump` reads each windowed sample
  through `dh_str_in_at`, a call plus four accessor loads, where the old loop did one
  load.
  - Hoisting it out of the loop is 2.7.1's "stretcher accessor hoist".
  - A trial on a scratch copy of the bundle (same bits) ran 1.5–2% behind 2.6.3, against
    3–5% without it.
  - Three runs each, minimums: stretch 141.0 / 143.6 / 141.8 ms on 2.6.3, 149.3 / 148.6
    / 145.9 on 2.7.0, and 146.0 / 144.5 / 143.7 hoisted.
- **The rest is the engine's own bookkeeping.** It copies the input into its FIFO, slides
  the window-sized accumulators each hop, and returns the output one frame per call.

## 2.6.3 — the close-out sweep (A/B against 2.6.2)

The same `tests/bench_dsp.bcyr` and `tests/hotpath.bcyr`, run against the committed
2.6.2 bundle and the 2.6.3 one. There were four runs per side: two with 2.6.3 first, two
with 2.6.2 first. The load average was about 1.9 for the first three pairs and rose to 5
in the last, which is left out of the ratios below. Each ratio is 2.6.2 / 2.6.3 per run,
so above 1 means 2.6.3 is faster.

| row | runs 1 / 2 / 3 | why |
|-----|---------------:|-----|
| `comp stereo 512` | 1.65 / 1.61 / 1.65 | below the knee the gain is exactly +0 dB, so the `exp` is skipped (same bits) |
| `mbcomp 3b st 512` | 1.31 / 1.27 / 1.30 | each band's compressor |
| `mbcomp keyed st 512` | 1.20 / 1.15 / 1.22 | the same |
| `smf write 10k events` | 1.37 / 1.32 / 1.36 | each track is sized once, not twice |
| `denoise stereo 512` | 0.95 / 0.91 / 0.95 | see the FFT rows below |
| `onsets` / `tempo 1s` | 0.95–0.97 | see below |
| `stretch 1s st 1.25x` / `rt stretch 1.25 512` | 0.94–0.96 | see below; the stretcher also clears non-finite phases |
| `fft spectrum 1024` (hotpath) | 0.94 / 0.97 / 0.98 | `fft.cyr` is identical in both bundles |
| `mtc qf 512 (29.97df)` | 0.94 / 0.98 / 0.97 | two new bound checks on a 150 ns call |
| every other row | 0.96–1.04 | untouched, or the change is per call |

**The FFT-heavy rows run 2–8% slower, and the FFT itself is one of them.** Its code is
the same in both bundles, so this is the layout of the larger bundle, not a change to the
work. The denoiser sits at the bottom of that band, and its own change is one branch a
frame.

## 2.6.2 — the oversampler (new rows)

`src/oversample.cyr` is new in 2.6.2. Three runs were taken in one session (two bench runs
and the audit's) at a load average of 3–4. The table gives the minimums' range.

| per call (`tests/bench_dsp.bcyr`), 512 stereo frames, tanh at drive 4 | minimum |
|----------|------:|
| `sat 1x stereo 512`: the saturator alone | 12.3–13.2 µs |
| `sat 2x os stereo 512`: inside the 2× oversampler, GOOD | 397–421 µs |
| `sat 4x os stereo 512`: inside the 4× oversampler, GOOD | 617–653 µs |

The filters are the cost. At 2× GOOD each base sample of each channel takes one 40-tap
interpolation and one 40-pair decimation, about 80 multiply-adds. 0.4 ms per 512 frames is
about 4% of one core at 48 kHz. The inner 4× pair is short (8 taps), so 4× costs about
1.5× what 2× does, not 2×. All rows allocate nothing.

## 2.6.1 — multi-stage resampling (new rows, against the sinc path)

`src/resample_hq.cyr` is new in 2.6.1. Three runs were taken in one session (two bench
runs and the audit's) at a load average of 7, so the table gives the range. Each row is
one timed batch, the bench's mean over its iterations.

| per call (`tests/bench_dsp.bcyr`) | multistage, GOOD | sinc path, GOOD |
|----------|------:|------:|
| 1 s mono, 768 → 44.1 kHz | 125–132 ms (`rs hq 768k->44.1k 1s`) | 2.49–2.94 s (`rs sinc 768k->44.1k 1s`) |
| 1 s stereo, 44.1 → 48 kHz | 98–121 ms (`rs hq 1s st 48k`) | 162–267 ms (`resample 1s st 48k`) |
| 1 s mono, 44.1 → 768 kHz | 118–120 ms (`rs hq 44.1k->768k 1s`) | — |

At 768 → 44.1 kHz the multistage path is about 20× faster, and it meets a 100 dB spec where
the sinc path's alias rejection is about 31 dB (ADR 017). The sinc path's cost grows with
the ratio; the multistage path's is set by the fractional stage at the low rate.

## 2.6.0 — G.711 (new rows, no A/B)

`src/g711.cyr` is new in 2.6.0. Two runs were taken in one session while another job held
the box at a load average of 9–10, so read the minimums. The audit's bench pass, run a
little later, was about 8% faster (121.6 / 122.0 µs).

| per call | minimum (runs 1 / 2) | per sample |
|----------|------:|------:|
| `g711 alaw rt 4096` (`bench_dsp`): 4096 floats (a 440 Hz sine at 8 kHz) to A-law, then back | 131.6 / 133.8 µs | ~32 ns |
| `g711 ulaw rt 4096` (`bench_dsp`): the same through µ-law | 135.5 / 136.2 µs | ~33 ns |
| for scale: `simd f32->i16 512` + `simd i16->f32 512` (`hotpath`, same session) | 2.93 + 2.49 µs | ~10.6 ns |

A G.711 round trip costs about 3× the i16 converters, since it is computed per sample with
no tables. One second of 8 kHz telephony takes about 0.26 ms. Both rows allocate nothing.

## 2.5.3 — MPE (new rows, no A/B)

`src/mpe.cyr` is new in 2.5.3. Two runs were taken in one session at a load average near
2.4; the audit's bench pass agrees within 2%.

| per call (`tests/bench_dsp.bcyr`) | minimum (runs 1 / 2) | per unit |
|----------|------:|------:|
| `mpe rx 64 expr msgs`: 64 bend / pressure / CC74 messages over the 15 member channels of a lower zone, each written into the voice held on its channel (16-voice pool) | 8.42 / 8.30 µs | ~130 ns a message |
| `mpe 15-note chord rt`: 15 notes through the sender's allocator and `note_on_write` (11 bytes each), the 60 messages into the receiver, then 15 note-offs both sides | 13.26 / 13.10 µs | ~0.9 µs a note |

A message walks the voice pool once to find the voices on its channel, so its cost scales
with the pool size. Both rows allocate nothing.

## 2.5.2 — SysEx (new rows, no A/B)

`src/sysex.cyr` is new in 2.5.2. Two runs were taken in one session. Another job had the
box at a load average near 10, so the minimums are the figures to read, and they agree
with the means within 2%.

| per call (`tests/bench_dsp.bcyr`) | minimum (runs 1 / 2) | per byte |
|----------|------:|------:|
| `sysex 1.0 rx 1 KB`: F0, 1024 data bytes, F7 through the receiver | 9.55 / 9.41 µs | ~9 ns |
| `ump sysex8 1 KB rt`: 1024 bytes encoded to 79 SysEx8 packets, then reassembled | 22.30 / 21.98 µs | ~22 ns |

Both allocate nothing per byte or packet.

## 2.5.1 — MIDI sync (new rows, no A/B)

`src/midi_sync.cyr` is new in 2.5.1. Two runs in one session gave the same numbers.

| per call (`tests/bench_dsp.bcyr`) | mean (runs 1 / 2) |
|----------|------:|
| `midi clock ticks 512`: ticks in the next 512 samples at 133 BPM, 48 kHz, then advance | 71 / 71 ns |
| `mtc qf 512 (29.97df)`: quarter frames in the next 512 samples | 154 / 155 ns |

A 512-frame block holds 0 or 1 tick at 133 BPM (902 samples a tick) and 1 or 2 quarter
frames at 29.97 fps (400.4 samples each). Both rows allocate nothing.

## 2.5.0 — Standard MIDI Files (new rows, no A/B)

`src/smf.cyr` is new in 2.5.0. The rows are two runs in one session. The file is format 1,
480 ppq: one tempo meta and 10,000 note events on one track, 40,033 bytes. The status
alternates between note-on and note-off, so running status saves nothing; each pair is 8
bytes.

| per call (`tests/bench_dsp.bcyr`) | mean (runs 1 / 2) | minimum | per event |
|----------|------:|------:|------:|
| `smf parse 10k events` (check + build the event list) | 799 / 809 µs | 777 / 780 µs | ~80 ns |
| `smf write 10k events` (size pass + fill pass) | 805 / 818 µs | 798 / 804 µs | ~80 ns |

Neither is a real-time path: both allocate their result.

## 2.4.3 — the multiband extras (same box, one session, interleaved)

The 2.4.2 tag against the working tree, in the order 2.4.2 → new → 2.4.2 → new (load
average about 2). Each cell is the row's minimum.

| per call (`tests/bench_dsp.bcyr`), minimum | 2.4.2 | new | change |
|----------|------:|------:|--------:|
| `comp stereo 512` (the loop now keyed by its own buffer) | 42.8 / 41.7 µs | 42.2 / 41.4 µs | none |
| `mbcomp 3b st 512` (IIR, now through the splitter) | 211.8 / 211.4 µs | 217.4 / 209.6 µs | within noise |
| `mbcomp 3b 1s stereo` | 23.63 / 23.65 ms | 23.35 / 23.33 ms | −1.2% |
| `eq 3-band stereo 512` (untouched) | 23.3 / 22.7 µs | 22.8 / 22.9 µs | none |

New rows:

| per call | minimum | × real time at 44.1 kHz |
|----------|------:|------:|
| `mbcomp lp4095 st 512`: linear phase, 3 bands, 4095 taps | **1.45 ms** | 12.5% of one core |
| `mbcomp keyed st 512`: IIR, 3 bands, keyed by a sidechain | **285 µs** | 2.5% |

- **The linear-phase crossover** runs two partitioned convolutions (one per crossover) of
  16 partitions each, per channel. The keyed path adds a second IIR split, about 35% over
  the 211 µs unkeyed.

## 2.4.2 — the noise suppressor (new rows, no A/B)

`src/denoise.cyr` is new in 2.4.2. The rows below are two runs of `tests/bench_dsp.bcyr` in
one session (load average 3; the other rows matched earlier sessions, e.g. eq 3-band 24.2 µs
minimum). The input is a stereo sine at 44.1 kHz, window 1024, reduction 20 dB.

| per call | mean (runs 1 / 2) | minimum | × real time |
|----------|------:|------:|------:|
| `denoise stereo 512` | 476.8 / 477.4 µs | 455.6 / 454.0 µs | 4.1% of one core (a block is 11.6 ms) |
| `denoise 1s stereo` | 41.03 / 41.06 ms | 40.93 / 40.91 ms | 4.1% |

- **Per frame** (one every 512 samples), each channel does a 1024-point FFT and an inverse.
  The 513 bins do the minimum search (8 compares), the decision-directed gain (a few
  divides) and the gain multiply.
- **Allocation.** It allocates nothing per call (`tests/denoise.tcyr`).

## 2.4.1 — the real-time stretcher and the table read-back (same box, one session, interleaved)

The 2.4.0 tag against the working tree, run in the order 2.4.0 → new → 2.4.0 → new.
- **Noise.** Another job held about two cores for part of the session (load average 6).
  That inflated some runs' means: eq 3-band read 41–48 µs in two runs whose minimum was
  24.2 µs. An isolation run put the same binary at 25.4 and then 49.0 µs.
- **So the table gives per-row minimums**, which are robust to that. The vocoder rows run
  5 iterations each, so their minimum is their mean.

| per call (`tests/bench_dsp.bcyr`), minimum | 2.4.0 | new | change |
|----------|------:|------:|--------:|
| `pitch 1s st +3 st` (offline) | 482.6 / 596.3 ms | **181.5 / 182.8 ms** | 2.6–3.3× faster |
| `stretch 1s st 1.25x` (offline) | 154.2 / 196.2 ms | 145.2 / 145.7 ms | same code (bit-identical output); the 2.4.0 runs caught the noise |
| `eq 3-band stereo 512` | 24.2 / 24.0 µs | 24.2 / 25.7 µs | untouched |
| `conv 4k-ir st 512` | 560.9 / 560.6 µs | 562.5 / 562.0 µs | untouched |
| `mbcomp 3b st 512` | 225.4 / 225.1 µs | 224.7 / 224.5 µs | untouched |

New rows (the two minimums):

| per call | minimum | × real time |
|----------|------:|------:|
| `rt pitch +3 st 512`: `process()` of 512 stereo frames, primed | **1.53 ms** | 13% of one core (a block is 11.6 ms) |
| `rt stretch 1.25 512`: push 512 stereo frames, pull up to 1,024 | **1.03 ms** | 9% |

- **The offline pitch shift.** It was 70% read-back in 2.4.0. With the table kernel, a tap
  is two loads and a multiply-add instead of a sin and three cos.
- **The streaming rows** do the offline vocoder's arithmetic plus the FIFO copies, and
  allocate nothing.

## 2.4.0 — time stretch and pitch shift (new rows, no A/B)

`src/stretch.cyr` is new in 2.4.0 and offline (buffer to buffer), so its rows are
absolute numbers. Each cell is the mean of two runs of `tests/bench_dsp.bcyr` in one
session, on one second of stereo sine at 44.1 kHz with the default 2048-sample window.

| per call (`tests/bench_dsp.bcyr`) | mean | × real time |
|----------|------:|------:|
| `stretch 1s st 1.25x` (55,125 output frames) | **137 ms** | 7.3× faster |
| `pitch 1s st +3 st` (a 1.19× stretch, then the read-back) | **454 ms** | 2.2× faster |

- **The stretch.** Per frame it does two 2048-point FFTs, plus one hypot, atan2, cos and sin
  per bin, for 1,025 bins.
- **The pitch shift.** It is the stretch plus a windowed-sinc read-back. The read-back is
  about 70% of the time: 41 taps per output frame at +3 semitones, each with a fresh
  Blackman-Harris weight (one sin and three cos).
  - A precomputed polyphase kernel table would cut most of that.
  - It is deferred to 2.4.1, whose real-time form needs one anyway, rather than trading
    away the exact weights now.
- **The AVX2 gate change** costs nothing per call: the probe runs once and is cached in
  `dh_simd_wide`. The other rows moved only with the box's drift between runs.

## 2.3.4 — the multiband compressor (new rows, no A/B)

`src/multiband.cyr` is new in 2.3.4, so there is no older tree to A/B it against. The rows
put it next to the lone compressor it is built from, on the same 512-frame stereo sine
block at 44.1 kHz. Both run on the default compressor params, and the multiband
compressor has 3 bands at 200 / 2000 Hz. Two runs of `tests/bench_dsp.bcyr` in one session;
each cell is their mean.

| per call (`tests/bench_dsp.bcyr`) | mean | ratio |
|----------|------:|------:|
| `comp stereo 512` (one compressor) | 41.9 µs | 1× |
| `mbcomp 3b st 512` (3 bands) | **216 µs** | 5.2× |
| `mbcomp 3b 1s stereo` (44,100 frames) | **23.2 ms** | — |

- **Where the time goes.** Three compressors account for about 60% of it, and nine
  biquad passes for about a third. The nine passes are four per crossover plus one
  compensation allpass, all on the stereo fast path.
- **Real time.** One second of stereo takes 23.2 ms, 2.3% of one core.
- **Memory.** It allocates nothing per call (`tests/multiband.tcyr` asserts 0 bytes).
- **Existing paths.** The only other code change since the flux A/B below is MIDI
  translation, which runs per event and has no bench row. So the existing rows have no new
  A/B for 2.3.4. They ran in both sessions here, and moved only with the box's drift
  between runs (about 5%, all rows together).

## 2.3.4 — the streamed spectral flux (same box, one session, interleaved)

The 2.3.3 tag against the working tree, each run twice in the order 2.3.3 → new → 2.3.3 →
new; every cell is the mean of its two runs. The two rows were added to
`tests/bench_dsp.bcyr` for this change, and their calls exist with the same signatures in
2.3.3, so the same file runs on both trees. The output is bit-identical (the tests compare
the stream against the spectrogram path).

| per call (`tests/bench_dsp.bcyr`, 1 s stereo at 44.1 kHz) | 2.3.3 | new | change |
|----------|------:|------:|--------:|
| `detect_onsets`, 2048/512 | 17.23 ms | **16.97 ms** | −1.5 % |
| `detect_tempo`, 60–200 BPM | 17.28 ms | **16.98 ms** | −1.8 % |

The point of the change is memory, not time: the per-frame magnitude vecs are gone.

| allocated per call (`alloc_used()` delta, 10 s mono, 2048/512, 858 frames) | bytes |
|----------|------:|
| `dhvani_stft` (the spectrogram the old path built) | 7,114,872 |
| `dhvani_spectral_flux_from_buffer` | **72,544** |

The other rows of the file did not move: conv 527.9 → 527.2 µs, waveform 422.4 →
417.7 µs, resample 147.8 → 148.7 ms (one 10-iteration sample each run).

## 2.3.3 — the P(-1) sweep (same box, one session, interleaved)

2.3.2 (the tagged tree) against 2.3.3, each run twice in the order 2.3.2 → 2.3.3 → 2.3.2
→ 2.3.3; every cell is the mean of its two runs. `tests/bench_dsp.bcyr` is new in 2.3.3.
It times the per-block DSP paths the sweep rewrote, through calls whose signatures 2.3.2
shares, so the same file runs on both trees.

Every rewrite below is bit-identical to the code it replaced: the tests compare against
kept reference implementations or golden checksums.

| per block (`tests/bench_dsp.bcyr`) | 2.3.2 | 2.3.3 | speedup |
|----------|------:|------:|--------:|
| `pan_process`, stereo 512 | 10.66 µs | **1.57 µs** | 6.8× |
| `noise_reducer_process`, stereo 4096 | 24.0 ms | **3.94 ms** | 6.1× |
| `conv_process`, 4096-tap IR, stereo 512 | 3.03 ms | **547 µs** | 5.5× (the one-block-latency stream; the zero-latency form measured 558 µs) |
| `reverb_process`, stereo 512 | 178.6 µs | **67.4 µs** | 2.7× |
| `delay_process`, stereo 512 | 39.2 µs | **15.6 µs** | 2.5× |
| `svf_process` (lowpass), stereo 512 | 33.5 µs | **15.0 µs** | 2.2× |
| `moddelay_process`, stereo 512 | 81.6 µs | 73.0 µs | 1.12× |
| `eq_process`, 3 bands, stereo 512 | 23.5 µs | 24.0 µs | 0.98× (noise) |
| `waveform_compute`, 1 s stereo | 1.20 ms | **447 µs** | 2.7× (see below) |
| `resample_sinc` 44.1 → 48 kHz, 1 s stereo | 153 ms | 156 ms | 0.98× (noise) |

| per second of audio (`tests/bench_compare.bcyr`) | 2.3.2 | 2.3.3 | speedup |
|----------|------:|------:|--------:|
| fft 4096 mono | 3.22 ms | **768 µs** | 4.2× |
| dynamics mono_1s | 4.72 ms | **2.88 ms** | 1.64× |
| limiter stereo_1s | 4.90 ms | **3.58 ms** | 1.37× |
| r128 stereo_1s | 4.98 ms | **3.69 ms** | 1.35× |
| compressor stereo_1s | 6.80 ms | **5.28 ms** | 1.29× |
| gain / peak / biquad_lp stereo_1s | — | — | each within ±1 % |

| hot path (`tests/hotpath.bcyr`) | 2.3.2 | 2.3.3 | speedup |
|----------|------:|------:|--------:|
| `fft_spectrum` (1024) | 669 µs | **155 µs** | 4.3× |
| per-sample osc / biquad / svf, the 512-block simd kernels, the stereo biquad | — | — | each within ±3 % |

- **Waveform:** the first A/B showed it 15 % *slower*. The new NaN-safe fold called
  `dh_min_ignore_nan` → `f64_min`, four calls per sample. Both folds are now inline, with
  exactly the helpers' selection rule (a test checks the bits, signed zeros included).
  The row is from a second interleaved A/B of `bench_dsp` run after that fix, which
  reproduced the other rows within 3 %.
- **FFT:** the twiddle table is cached per size and the butterflies walk raw storage. At
  1024 points the transform alone is 6.2× faster, and `fft_spectrum` adds its magnitude
  pass on top of that. Convolution and noise reduction gain mostly through the FFT, the
  rest from walked loops.
- **Graph and meter** are not in a bench file. The repair agent measured them with
  same-harness probes:
  - 32 no-op nodes, 2ch × 512: 209 → 48 µs per cycle.
  - 200 nodes, 1ch × 64: 298 → 33 µs per cycle.
  - meter block, 2ch × 512: 31.7 → 10.1 µs.
- **R128's LRA** sort was O(n²): it went from 1.2 s to 2 ms on 30 min of blocks, which
  this 1 s bench cannot show.
- **Memory:** `dh_vec_zeros` / `dhvani_buffer_clone` now allocate exactly. STFT, tempo
  and R128 halve their per-call footprint (R128 on 10 s stereo: 16.8 → 7.1 MB). Every
  steady-state RT path in the CHANGELOG's table now allocates 0 bytes.

## 2.3.2 — the packed kernels (same box, one session, interleaved)

Three trees, each run twice in the order 2.3.1 → deps → 2.3.2 → 2.3.1 → deps → 2.3.2, with
every cell the mean of its two runs:

- **2.3.1**: a clean `git archive` of 2.3.1.
- **deps**: 2.3.2's dependency bump with 2.3.1's kernels.
- **2.3.2**: the bump plus the packed kernels, the biquad stereo fast path and the
  resampler's default path.

All three ran the same two bench files, which 2.3.2 changes in two ways:

- **Eight new rows** (`add`, `sum_sq`, `clamp`, `gate`, `wsum`, `f32->i16`, the stereo
  biquad kernel, and a stereo biquad's `process`).
- **A fixture fix.** `dhvani_osc_new`, `dhvani_biquad_new` and `dhvani_svf_new` take an
  INTEGER sample rate. Both bench files passed `f64_from(44100)`, whose bit pattern is a
  ~4.7e18 Hz rate. That made the oscillator sit at phase ≈ 0 (13.5 ns at 2.3.1; 50 ns for
  a real 440 Hz sine) and the "1 kHz lowpass" a near-passthrough. The rows below are the
  fixed fixtures, so compare them only with each other.

**The dependency bump moved nothing**: every row within ±3.8 % of 2.3.1, inside run-to-run
spread (2.3.2's own two compressor runs differ by 4.9 %). The box ran ~25 % slower than in
the 2.3.1 session (the unchanged compressor: 5.05 → 6.52 ms), so read the ratios, not the
absolute times.

| hot path (`tests/hotpath.bcyr`) | 2.3.1 | deps | 2.3.2 | vs deps |
|----------|------:|-----:|------:|--------:|
| `osc_sample` (sine, per-sample) | 50 ns | 50 ns | 50 ns | 1.00× |
| `biquad_process_sample` (per-sample) | 25 ns | 25 ns | 25 ns | 1.00× |
| `svf_process_sample` (per-sample) | 28 ns | 28 ns | 28 ns | 1.00× |
| `simd_add_buffers` (512) | 7.34 µs | 7.38 µs | **127 ns** | **58×** |
| `simd_apply_gain` (512) | 5.12 µs | 5.18 µs | **85 ns** | **61×** |
| `simd_sum_of_squares` (512) | 2.84 µs | 2.84 µs | **194 ns** | **14.7×** |
| `simd_weighted_sum` (512) | 5.48 µs | 5.28 µs | **417 ns** | **12.7×** |
| `simd_peak_abs` (512) | 5.90 µs | 5.91 µs | **1.04 µs** | 5.7× |
| `simd_i16_to_f32` (512) | 5.11 µs | 5.22 µs | **1.04 µs** | 5.0× |
| `simd_clamp` (512) | 7.54 µs | 7.33 µs | **1.68 µs** | 4.4× |
| `simd_biquad_stereo` (256 frames) | 17.6 µs | 17.2 µs | **3.99 µs** | 4.3× |
| `biquad_process`, stereo full wet (256 frames) | 15.6 µs | 15.4 µs | **4.01 µs** | 3.8× |
| `simd_f32_to_i16` (512) | 7.84 µs | 7.62 µs | **2.71 µs** | 2.8× |
| `simd_noise_gate` (512) | 2.82 µs | 2.71 µs | **1.04 µs** | 2.6× |
| `fft_spectrum` (1024-radix-2) | 684 µs | 665 µs | 664 µs | 1.00× |

| per second of audio (`tests/bench_compare.bcyr`) | 2.3.1 | deps | 2.3.2 | vs deps |
|----------|------:|-----:|------:|--------:|
| gain stereo_1s | 879 µs | 878 µs | **16.3 µs** | **54×** |
| peak stereo_1s | 1.02 ms | 1.02 ms | **173 µs** | 5.9× |
| biquad_lp stereo_1s | 2.56 ms | 2.58 ms | **669 µs** | 3.85× |
| r128 stereo_1s | 8.72 ms | 8.87 ms | **4.87 ms** | 1.82× |
| compressor stereo_1s | 6.52 ms | 6.61 ms | 6.57 ms | 1.01× |
| limiter stereo_1s | 4.77 ms | 4.83 ms | 4.77 ms | 1.01× |
| dynamics mono_1s | 4.55 ms | 4.67 ms | 4.60 ms | 1.02× |
| fft 4096 mono | 3.10 ms | 3.22 ms | 3.17 ms | 1.02× |

- `add`, `gain`, `sum_sq` and `wsum` are packed (`f64v_*` / `f64v256_*`). `peak`, `clamp`,
  `gate` and the conversions have no packed verb and are walked over the element storage.
  The stereo biquad is one 2-lane vector per frame.
- r128 gains through its K-weighting, which runs `biquad_process` on the stereo buffer at
  full wet and so takes the fast path. The compressor, limiter, dynamics and FFT do not
  touch the kernels and are flat.
- The per-sample rows and the FFT are dhvani's own scalar code, unchanged, and flat.

Notes:
- Per-sample DSP (osc/biquad/svf) benched with `bench_run_batch` (200k calls,
  batched to amortize the ~240 ns/pair `clock_gettime` overhead).
- The FFT is the scalar radix-2 Cooley-Tukey; a per-block analysis cost, not a
  per-sample hot path. Room for a real-FFT / split-radix optimization later.
- All these paths are alloc-free per sample (the free-less bump allocator requires
  it); `fft_spectrum` allocates its output `Spectrum` per block by design.
