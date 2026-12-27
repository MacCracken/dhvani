# Benchmark baseline: dhvani 2.11.4 on cyrius 6.7.24

All 106 rows, for the next line to measure against. Taken 2026-12-26 on a Ryzen 7 5800H that
other work kept busy (load average 19 to 40 on 16 threads), so each row was timed by the CPU's
own counters, for the benchmark's process in user space alone. Every row ran its usual number
of calls, in up to 100 windows; five rounds.

- **Instructions are the baseline to compare with.** They came out the same in all five
  rounds, on every row. A change in one is a change in the code.
- **Cycles are a guide.** A row's best window moved by 21 % between rounds in the middle row,
  and by up to 116 %, because another program shared the core. Compare cycles only in an
  alternating A/B run, as `BENCHMARKS.md` does.

The programs are `tests/*.bcyr` with `bench_*` replaced by `probes/pbn.cyr`, which reads the
counters through `perf_event_open`. They were built with `--no-deps`, except the rows from
`bench_compare.bcyr`.

| row | cycles, median round | cycles, best | instructions |
|-----|------:|------:|------:|
| `osc_sample sine` | 157 | 155 | 389 |
| `biquad per-sample` | 88 | 87 | 208 |
| `svf per-sample` | 112 | 112 | 252 |
| `osc_sample triangle` | 164 | 162 | 438 |
| `lfo tick sine` | 106 | 102 | 251 |
| `gain smoother step` | 40 | 36 | 122 |
| `biquad set_params` | 523 | 521 | 835 |
| `simd peak_abs 512` | 4,462 | 4,151 | 12.9 k |
| `simd apply_gain 512` | 693 | 645 | 1,317 |
| `simd i16->f32 512` | 4,476 | 3,724 | 13.4 k |
| `simd add 512` | 720 | 694 | 1,608 |
| `simd sum_sq 512` | 1,244 | 1,154 | 2,676 |
| `simd clamp 512` | 7,930 | 7,425 | 18.0 k |
| `simd gate 512` | 5,158 | 4,504 | 13.4 k |
| `simd wsum 512` | 2,832 | 2,791 | 6,134 |
| `simd f32->i16 512` | 10.9 k | 10.4 k | 30.8 k |
| `simd bq_stereo 256f` | 25.5 k | 24.7 k | 57.9 k |
| `biquad stereo 256f` | 26.2 k | 25.2 k | 58.1 k |
| `fft spectrum 1024` | 647.0 k | 534.0 k | 1.44 M |
| `gain stereo_1s` | 80.4 k | 74.6 k | 198.6 k |
| `peak stereo_1s` | 874.4 k | 851.2 k | 2.21 M |
| `biquad_lp stereo_1s` | 4.60 M | 4.59 M | 9.92 M |
| `compressor stereo_1s` | 15.58 M | 11.69 M | 20.72 M |
| `limiter stereo_1s` | 15.02 M | 12.03 M | 21.17 M |
| `r128 stereo_1s` | 19.18 M | 18.46 M | 43.24 M |
| `dynamics mono_1s` | 10.34 M | 7.80 M | 20.07 M |
| `fft 4096 mono` | 3.26 M | 3.19 M | 6.57 M |
| `svf lp stereo 512` | 58.1 k | 57.6 k | 110.1 k |
| `delay stereo 512` | 70.0 k | 66.9 k | 156.1 k |
| `moddelay stereo 512` | 221.8 k | 213.6 k | 384.6 k |
| `reverb stereo 512` | 283.8 k | 201.7 k | 772.3 k |
| `eq 3-band stereo 512` | 151.9 k | 91.3 k | 347.8 k |
| `conv 4k-ir st 512` | 2.55 M | 2.43 M | 5.72 M |
| `noise_red st 4096` | 18.15 M | 16.48 M | 39.51 M |
| `pan stereo 512` | 6,027 | 4,708 | 20.6 k |
| `waveform 1s stereo` | 2.01 M | 1.12 M | 4.50 M |
| `resample 1s st 48k` | 542 M | 535 M | 1145 M |
| `onsets 1s 2048/512` | 80.68 M | 79.58 M | 180 M |
| `tempo 1s` | 80.74 M | 78.36 M | 180 M |
| `comp stereo 512` | 106.5 k | 84.7 k | 231.0 k |
| `mbcomp 3b st 512` | 879.8 k | 540.9 k | 1.95 M |
| `mbcomp 3b 1s stereo` | 94.41 M | 82.41 M | 171 M |
| `stretch 1s st 1.25x` | 434 M | 406 M | 874 M |
| `pitch 1s st +3 st` | 596 M | 551 M | 1231 M |
| `rt pitch +3 st 512` | 5.00 M | 3.53 M | 12.10 M |
| `rt stretch 1.25 512` | 2.79 M | 2.55 M | 7.45 M |
| `stretch 1s st locked` | 436 M | 416 M | 867 M |
| `rt stretch lock 512` | 3.18 M | 2.92 M | 7.47 M |
| `stretch 1s st trans` | 475 M | 449 M | 948 M |
| `rt stretch trans 512` | 2.80 M | 2.36 M | 7.36 M |
| `pitch 1s st formants` | 881 M | 861 M | 1764 M |
| `rt pitch formants` | 3.72 M | 3.45 M | 12.22 M |
| `denoise stereo 512` | 2.12 M | 1.45 M | 4.57 M |
| `denoise 1s stereo` | 174 M | 146 M | 414 M |
| `mbcomp lp4095 st 512` | 6.11 M | 4.45 M | 15.30 M |
| `mbcomp ld4095 st 512` | 5.47 M | 4.99 M | 15.30 M |
| `mbcomp keyed st 512` | 1.35 M | 1.05 M | 3.09 M |
| `smf parse 10k events` | 3.15 M | 3.01 M | 6.78 M |
| `smf write 10k events` | 2.29 M | 2.20 M | 5.22 M |
| `smf to_clip 10k ev` | 7.19 M | 4.80 M | 14.36 M |
| `smf lenient 10k ev` | 3.09 M | 2.14 M | 6.78 M |
| `smf salvage 10k ev` | 3.11 M | 3.08 M | 6.79 M |
| `midi clock ticks 512` | 258 | 244 | 517 |
| `clock follow F8 + bpm` | 142 | 126 | 325 |
| `clock follow ump + bpm` | 207 | 185 | 470 |
| `mtc qf 512 (29.97df)` | 726 | 687 | 1,462 |
| `mtc qf rev 512 29.97` | 519 | 493 | 1,003 |
| `mtc qf 512 ump 29.97` | 904 | 813 | 1,749 |
| `sysex 1.0 rx 1 KB` | 40.6 k | 37.0 k | 89.2 k |
| `ump sysex8 1 KB rt` | 96.8 k | 82.8 k | 220.6 k |
| `ump mds 64 KB rt` | 5.89 M | 5.40 M | 13.61 M |
| `sysex identity rt` | 455 | 433 | 1,002 |
| `ci discovery read` | 794 | 758 | 1,971 |
| `ci mpe respond` | 1,264 | 732 | 2,995 |
| `mpe rx 64 expr msgs` | 30.5 k | 24.1 k | 82.5 k |
| `mpe 15-note chord rt` | 59.3 k | 36.1 k | 131.4 k |
| `mpe rac zone of 15` | 2,808 | 1,687 | 5,766 |
| `mpe mode 4 64 notes` | 55.2 k | 34.2 k | 119.2 k |
| `mpe legato 64 notes` | 38.8 k | 20.7 k | 85.8 k |
| `g711 alaw rt 4096` | 465.8 k | 398.6 k | 1.15 M |
| `g711 ulaw rt 4096` | 526.9 k | 278.3 k | 1.38 M |
| `g711 alaw i16 rt 4096` | 324.2 k | 179.2 k | 876.8 k |
| `g711 mu-A-mu 4096` | 337.9 k | 185.7 k | 656.8 k |
| `g711 plc good 80` | 5,618 | 2,915 | 16.1 k |
| `g711 plc lost+good 160` | 61.4 k | 49.1 k | 183.5 k |
| `dop pack 1s dsd64 st` | 23.65 M | 21.00 M | 54.68 M |
| `dop unpack 1s dsd64 st` | 23.71 M | 21.02 M | 58.04 M |
| `ambi enc o3 moving 512` | 221.2 k | 202.8 k | 539.4 k |
| `ambi rot o3 head 512` | 1.40 M | 833.3 k | 3.46 M |
| `ambi dec o2 12 spk 512` | 799.5 k | 666.0 k | 2.15 M |
| `rs hq 1s st 48k` | 434 M | 418 M | 1165 M |
| `rs hq 768k->44.1k 1s` | 449 M | 416 M | 1163 M |
| `rs sinc 768k->44.1k 1s` | 7858 M | 7415 M | 16578 M |
| `rs hq 44.1k->768k 1s` | 474 M | 404 M | 1213 M |
| `rs rt 512 st 48k` | 4.03 M | 3.69 M | 11.71 M |
| `rs rt 1s st 48k` | 338 M | 306 M | 1017 M |
| `rs rt 768k->44.1k 4096` | 2.22 M | 1.95 M | 6.42 M |
| `rs mp 512 st 48k` | 1.65 M | 1.39 M | 5.14 M |
| `rs mp 768k->44.1k 4096` | 1.72 M | 1.26 M | 4.04 M |
| `sat 1x stereo 512` | 312.7 k | 258.5 k | 482.3 k |
| `sat 2x os stereo 512` | 2.26 M | 2.03 M | 6.38 M |
| `sat 4x os stereo 512` | 3.97 M | 3.16 M | 10.07 M |
| `sat 2x mp stereo 512` | 1.17 M | 946.1 k | 2.87 M |
| `sat 4x mp stereo 512` | 2.56 M | 1.96 M | 5.54 M |
| `graph 4 nodes st 512` | 3.93 M | 3.31 M | 8.09 M |
| `direct 4 procs st 512` | 3.74 M | 3.11 M | 7.90 M |
