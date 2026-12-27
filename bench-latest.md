# Rust 1.x benchmark results (criterion, 2026-03-29)

These are the criterion results of the Rust crate, from three runs on 2026-03-29, kept as a
record. Current numbers are in [`BENCHMARKS.md`](BENCHMARKS.md).

| Benchmark | 26-03-29 (f3edb73) | 26-03-29 (c43575e) | 26-03-29 (c43575e) |
|-----------|------|------|------|
| fft_4096_mono | 380.24 µs | 530.23 µs | 613.17 µs |
| dft_4096_mono | 124.05 ms | 132.82 ms | 195.38 ms |
| stft_2048_512_mono_1s | 12.41 ms | 12.38 ms | 20.51 ms |
| r128_stereo_1s | 451.27 µs | 450.18 µs | 830.11 µs |
| dynamics_mono_1s | 372.06 µs | 366.55 µs | 546.11 µs |
| chromagram_4096_mono | 399.23 µs | 399.16 µs | 650.87 µs |
| onset_2048_512_mono_1s | 12.72 ms | 12.66 ms | 20.77 ms |
| i16_f32_roundtrip_stereo_1s | 35.12 µs | 35.01 µs | 59.99 µs |
| interleaved_to_planar_stereo_1s | 218.10 µs | 219.77 µs | 259.61 µs |
| mono_to_stereo_1s | 63.42 µs | 61.34 µs | 101.99 µs |
| stereo_to_mono_1s | 48.56 µs | 47.52 µs | 105.43 µs |
| noise_gate_stereo_1s | 5.99 µs | 6.06 µs | 9.45 µs |
| compress_stereo_1s | 840.17 µs | 746.20 µs | 1.31 ms |
| normalize_stereo_1s | 8.47 µs | 8.77 µs | 9.66 µs |
| biquad_lp_stereo_1s | 145.30 µs | 144.74 µs | 149.69 µs |
| parametric_eq_3band_stereo_1s | 434.68 µs | 435.39 µs | 459.60 µs |
| parametric_eq_10band_stereo_1s | 1.45 ms | 1.49 ms | 1.54 ms |
| compressor_stereo_1s | 1.01 ms | 996.59 µs | 1.12 ms |
| reverb_stereo_1s | 905.53 µs | 795.03 µs | 1.13 ms |
| panner_stereo_1s | 23.63 µs | 23.39 µs | 26.06 µs |
| limiter_stereo_1s | 600.31 µs | 599.11 µs | 642.01 µs |
| mix_2_stereo_1s | 20.19 µs | 20.08 µs | 20.86 µs |
| mix_8_stereo_1s | 61.53 µs | 68.31 µs | 86.31 µs |
| resample_linear_44100_48000_mono_1s | 347.23 µs | 344.38 µs | 626.64 µs |
| resample_linear_48000_44100_stereo_1s | 391.82 µs | 391.16 µs | 589.51 µs |
| resample_sinc_draft_stereo_1s | 9.55 ms | 9.50 ms | 15.54 ms |
| resample_sinc_good_stereo_1s | 35.12 ms | 35.12 ms | 58.38 ms |
| resample_sinc_best_stereo_1s | 135.60 ms | 135.62 ms | 152.05 ms |
| simd_apply_gain_stereo_1s | 6.24 µs | 5.73 µs | 6.06 µs |
| simd_clamp_stereo_1s | 6.08 µs | 6.28 µs | 6.23 µs |
| simd_peak_stereo_1s | 3.77 µs | 3.57 µs | 3.80 µs |
| simd_rms_stereo_1s | 7.90 µs | 9.03 µs | 8.78 µs |
| simd_mix_2_stereo_1s | 19.73 µs | 22.56 µs | 20.11 µs |
| simd_noise_gate_stereo_1s | 6.58 µs | 7.73 µs | 6.55 µs |
| simd_i16_to_f32_stereo_1s | 9.61 µs | 9.02 µs | 10.54 µs |
| simd_f32_to_i16_stereo_1s | 25.61 µs | 26.52 µs | 28.56 µs |
| simd_i24_to_f32_stereo_1s | 11.73 µs | 15.75 µs | 13.08 µs |
| simd_u8_to_f32_stereo_1s | 9.30 µs | 13.61 µs | 10.03 µs |
| simd_sinc_resample_good_stereo_1s | 36.11 ms | 55.53 ms | 36.72 ms |
| gain_buffer_sizes/64 | 5.51 ns | 5.72 ns | 7.74 ns |
| gain_buffer_sizes/256 | 17.27 ns | 20.88 ns | 22.20 ns |
| gain_buffer_sizes/4096 | 358.40 ns | 363.62 ns | 285.72 ns |
| gain_buffer_sizes/65536 | 6.58 µs | 9.22 µs | 9.37 µs |
| peak_buffer_sizes/64 | 5.22 ns | 8.08 ns | 5.28 ns |
| peak_buffer_sizes/256 | 15.31 ns | 22.04 ns | 15.25 ns |
| peak_buffer_sizes/4096 | 265.50 ns | 401.49 ns | 291.58 ns |
| peak_buffer_sizes/65536 | 5.13 µs | 7.79 µs | 5.84 µs |
| gain_channels/1 | 1.75 µs | 4.69 µs | 2.74 µs |
| gain_channels/2 | 3.90 µs | 8.30 µs | 5.99 µs |
| gain_channels/6 | 14.43 µs | 27.15 µs | 20.13 µs |
| gain_channels/8 | 25.76 µs | 34.89 µs | 26.66 µs |

_Point estimates, written by the Rust crate's `scripts/bench-history.sh`._
