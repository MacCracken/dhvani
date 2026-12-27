# ADR 022: Ambisonics is AmbiX (ACN / SN3D) at orders 0–7, with property-checked encode, rotate and decode

## Status
**Accepted** (2026-12-04, 2.11.1). This is the second item of the 2.11.x "Formats and spatial
audio" line (`roadmap.md`). rust-old has no ambisonics of its own: it re-exported goonj's IR
types, which dhvani's `acoustics.cyr` still wraps. So there is no oracle. The references:
- **The format:** Nachbar, Zotter, Deleflie and Sontacchi, "ambiX – A Suggested Ambisonics
  Format" (Ambisonics Symposium 2011). It defines ACN channel order and SN3D normalization
  without the Condon–Shortley phase.
- **Decoding:** Zotter and Frank, *Ambisonics* (Springer Topics in Signal Processing 19, 2019,
  open access):
  - the sampling decoder, eq. 4.36;
  - its energy on t-designs, §4.9.3;
  - max-rE weights, appendix A, eqs. A.46–A.47: a_n = P_n(r_E), with r_E the largest zero of
    P_(N+1);
  - the rotation matrix, §5.2.2.
- **Rotation:** Ivanic and Ruedenberg, "Rotation Matrices for Real Spherical Harmonics.
  Direct Determination by Recursion", J. Phys. Chem. 100 (1996) 6342, with the corrections
  of 102 (1998) 9099.

Two implementations are the cross-checks:
- goonj's closed forms for orders 0–3, which `tests/acoustics.tcyr` compares directly;
- Google's Resonance Audio (Apache 2.0): its ACN / SN3D utilities, its Legendre generator,
  and its rotator, which applies the same recursion to ACN / SN3D signals.

## Context

The roadmap asks for ambisonic channel layouts for game audio: ACN order with SN3D
normalization, and first-order encode, decode and rotation, "with higher orders on the same
layout". kiran, the game-audio consumer, has no code to check yet. (Corrected 2026-12-26:
`kiran/src/audio.rs` holds a dhvani `Graph` and an `AudioClock`, and pans in stereo.)

dhvani's only ambisonics was `dhvani_acoustics_decode_bformat_stereo`, behind the goonj
feature. It decodes goonj's B-Format IR to stereo. A core module cannot depend on goonj.

## Decision

1. **One layout: AmbiX.**
   - **Frame and angles:** x front, y left, z up. Azimuth is counterclockwise from the
     front, so left is positive. Elevation is up from the horizontal plane. Both are in
     radians.
   - **Channels:** a signal of order N has (N + 1)² channels. Channel ACN = n² + n + m holds
     the harmonic of order n and degree m.
   - **Normalization:** SN3D, √((2 − δ_m)(n − |m|)! / (n + |m|)!), without the
     Condon–Shortley phase. A unit source gives W = 1, and Y, Z, X equal to its direction
     cosines.
   - **Signals** are ordinary interleaved AudioBuffers, one channel per ACN.
   - **Conversions** in place: SN3D ↔ N3D (× √(2n + 1)) at any order, and first-order
     FuMa ↔ AmbiX. FuMa is W X Y Z with W at 1/√2, the convention IEM's `ambix_converter`
     maps.
2. **Orders 0–7 throughout.** "Higher orders on the same layout" is read as part of this
   release. The harmonics, the rotation recursion and the sampling decoder are general in the
   order by construction, and each has an exact identity to test at every order. That costs
   no more code than first order alone would. Order 7 means 64 channels; the cap bounds the
   factorials, which stay exact in f64, and the per-object tables.
3. **The harmonics take no trigonometry.**
   - For each degree m, (x + iy)^m gives cos^m(el)·cos(m·az) and its sine.
   - The associated Legendre function, divided by cos^m(el), runs up the orders by the
     three-term recurrence from (2m − 1)!!.
   - Nothing divides by cos(el), so the poles are exact: (0, 0, 1) gives exactly 1 on every
     m = 0 channel and exactly 0 elsewhere.
   - `dhvani_ambi_sh` takes angles and `dhvani_ambi_sh_xyz` takes a vector of any length but 0.
4. **The encoder ramps.**
   - `dhvani_ambi_enc_set_dir` / `_set_xyz` set a target. The next block moves each gain
     linearly from the last block's to the target's, (1 − t)·g0 + t·g1 with
     t = (f + 1) / frames. It is exact at the block's last frame. So a moving source does not
     click.
   - The first block after `new` or `reset` starts on the target.
   - `_process` overwrites the bus and `_mix` adds to it, so many sources can share one bus.
5. **The rotator: Ivanic–Ruedenberg bands, ramped the same way.**
   - Band 1 is the 3 × 3 rotation in ACN row order (Y, Z, X). Each higher band is built by
     the recursion. The m < 0 case of V takes the corrected form
     P(1, m + 1)(1 − d) + P(−1, −m − 1)·√(1 + d), as Resonance Audio derives it.
   - The bands rotate SN3D signals unchanged: SN3D differs from orthonormal harmonics by one
     constant per order.
   - **Setters:**
     - `_set_matrix` takes any rotation. It refuses a matrix more than 1e-6 from
       orthonormal, or one with determinant −1 (a reflection).
     - `_set_ypr` takes R = Rz(yaw)·Ry(pitch)·Rx(roll). Positive yaw turns a source in
       front to the left, positive pitch lifts it, and positive roll lifts a source on the
       left. The y matrix is §5.2.2's.
     - `_set_head` takes Rᵀ, the compensation for a listener's head turned by those angles.
   - **A change ramps the matrix entries** across the next block: a crossfade of the two
     rotated fields, exact at the block's end. Midway, a first-order source dips by
     cos(α/2), where α is the angle between its old and new places. That is 0.03 dB for a 10°
     step and 3 dB for 90°. Resonance instead re-slerps the rotation every 32 frames, which
     keeps the field a true rotation, at a matrix rebuild per chunk. Head tracking moves a
     few degrees per block, where the crossfade is inaudible. A larger jump can be split over
     blocks, or taken with `reset`.
6. **The decoder: the sampling decoder, with three weightings.**
   - Loudspeaker s gets (1/L)·(2n + 1)·a_n·Y_n,m(s) of channel (n, m). The (2n + 1) is there
     because the input is SN3D.
   - **Weightings:**
     - basic: a_n = 1;
     - max-rE: a_n = P_n(r_E), with r_E found by Newton's method;
     - in-phase: a_n = N!(N + 1)! / ((N + n + 1)!(N − n)!). Its pattern is
       ((1 + cos γ)/2)^N, with no rear lobe.
   - On a t-design with t ≥ N, a source's gains sum to 1 from any direction. With t ≥ 2N its
     energy is the same from any direction.
   - **Stereo:** speakers at ±90° with in-phase weights give the cardioids
     L = (W + Y)/2, R = (W − Y)/2. That is half of `dhvani_acoustics_decode_bformat_stereo`.
   - **Not AllRAD:** on uneven layouts such as 5.1 the sampling decoder's loudness varies
     with direction. That is stated, not hidden.
7. **Hardening (ADR 005's rules).**
   - Every setter refuses a non-finite angle, a zero vector or a non-rotation, and changes
     nothing.
   - Every process call checks its buffers' channel counts, their equal frames, and that the
     storage holds the frames the header claims.
   - The processors hold no signal state: a NaN sample comes out in its own frame and goes
     no further.
   - Processing allocates nothing.

## Verification

The oracles are identities of the harmonics, not the module's algebra. The test-side Legendre,
Gauss-Legendre and 3 × 3 rotation code is written apart from the module's.

- **The addition theorem.** Σ_m Y_n,m(u)·Y_n,m(v) = P_n(u · v), for 40 random pairs at
  orders 0–7, within 2.3e-13. That pins the normalization, the signs and the azimuth order
  of every channel. Each order's channels have unit norm.
- **Exact orthogonality.** An 8-point Gauss-Legendre rule in z by 15 azimuths is exact to
  degree 14. With it, (1/4π)∫Y_a·Y_b = [a = b]/(2n + 1) holds for all 64 × 64 pairs within
  6e-14.
- **Closed forms.** The AmbiX table to order 3 (as goonj writes it) matches for 50 random
  directions within 1.5e-14. Hand values hold at the front, the left and the poles.
- **goonj** (`tests/acoustics.tcyr`): `spherical_harmonics(3)` matches `dhvani_ambi_sh(3)` in
  30 directions. A reflection in goonj's B-Format IR, through
  `dhvani_acoustics_decode_bformat_stereo`, equals twice the new in-phase decode at ±90°.
- **Rotation.** At orders 0–7, with 12 random rotations each, rotating the encoding of d gives
  the encoding of R·d within 3.6e-12, by `_set_ypr` and by `_set_matrix`. `_set_head` undoes
  `_set_ypr`. The meaning of each angle is checked at first order, and W passes bit for bit.
- **Ramps.**
  - The first block starts on the target.
  - A move ends exactly on the new gains or matrix.
  - Frame 1 of 4 is the mean of the two.
  - A second move starts where the first ended.
  - A block of 0 frames does not use up a ramp.
- **Decoding.**
  - max-rE: r_E is a zero of P_(N+1), the largest. It is within 0.01 of the book's
    cos(137.9°/(N + 1.51)), and a_n = P_n(r_E).
  - in-phase: the pattern is ((1 + cos γ)/2)^N at orders 1–7.
  - On the octahedron (order 1) and the icosahedron (order 2), max-rE, from 20 random
    directions each: the gains sum to 1, the energy is (1/L)·Σ(2n + 1)·a_n², and the energy
    vector points at the source with length r_E. These are the properties eqs. A.46–A.47
    derive.
- **Mutation check.** 120 mutants: 115 caught on the first run. Of the 5 that survived:
  - **one exposed a test gap, now closed.** The SN3D ↔ N3D rescale's frame stride had been
    tested on one frame only. It is now tested on three.
  - **two pointed at code that did nothing, now removed:**
    - band 0's stored 1.0, which is never read, since W passes as is;
    - a finiteness loop in the rotation check: a NaN or infinite entry already fails its
      tolerance tests.
  - **two are equivalent:**
    - `dhvani_ambi_channels`'s `order < 0` → `< −1`: order −1 gives (−1 + 1)² = 0 channels
      either way;
    - the band-offset formula: one function sizes the band array, writes it and reads it, so
      any consistent offset works.

  Before the run, four tests were added for paths no test reached: a never-set rotator, a
  shear with determinant 1, and a second consecutive ramp of the encoder and of the rotator.

## Consequences

- **Cost** (`BENCHMARKS.md`, 2.11.1), per 512-frame block at 48 kHz (10.7 ms of audio):
  - encoding a moving source at order 3: about 50 µs (0.5%);
  - rotating an order-3 bus, ramped every block: about 440 µs (4.1%);
  - decoding order 2 to 12 loudspeakers: about 220 µs (2.1%).

  The rotator is the heavy one: 9 + 25 + 49 = 83 matrix entries a frame at order 3, each
  interpolated (W passes as is). At first order it is 9. *(2.11.3 corrected "84".)*
- **Not done, demand-gated:**
  - **AllRAD and energy-preserving decoders** for uneven layouts (5.1, 7.1, hemispheres).
  - **Binaural decoding.** It needs an HRIR set and a convolution per virtual speaker.
  - **Mixed-order and horizontal-only (2D) layouts.**
  - **FuMa above first order.** Its channel order and maxN weights differ per order.
  - **Mirroring** (§5.2.2: sign flips of channel groups) and **zoom / warping** effects.
  - **A slerped rotation** for large jumps within one block (decision 5).

## Amended in 2.11.3 (the 2.11.x close-out sweep)

A read-only audit of the module and this ADR, with every claim proved by a probe on the
2.11.2 bundle. It found these sound:
- the SN3D normalization and the harmonics' recurrences;
- the Ivanic–Ruedenberg terms, against Resonance Audio's;
- the yaw / pitch / roll convention, against the book's §5.2.2;
- max-rE and in-phase weights;
- the conversions and the ramps (a 0-frame block, consecutive moves);
- NaN containment;
- huge angles;
- allocation-free setters at order 7.

It found two defects, both fixed:
- **A direction vector was normalized by its unscaled length.**
  - √(x² + y² + z²) went wrong at both ends of the range:
    - under about 1.5e-154 the squares were subnormal, and the "unit" vector was not unit
      length: X = 1.035 at 2.3e-162, and ACN 63 at order 7 off by ×3.9, which `_set_xyz`
      stored;
    - over about 1.3e154, or under 1e-200, the length overflowed or underflowed to a
      refusal of a valid vector.
  - Decision 3's "any length but 0" was not true.
  - **The fix:** a vector whose largest coordinate is outside [2^-500, 2^500] is first scaled
    by 2^600 or 2^-600. That is exact, so every finite nonzero vector, from 5e-324 to
    1.8e308, gives its unit vector's gains. Inside the range nothing is scaled, so those
    results keep their 2.11.2 bits.
  - Each coordinate is checked finite first.
- **The decoder was not safe in place.** With as many loudspeakers as channels (4, 9 or 16
  at orders 1–3), `dhvani_ambi_dec_process(dec, buf, buf)` was accepted, but it read the
  frame it was overwriting.
  - **The fix:** each frame is copied to a one-frame scratch before it is decoded, when
    source and destination share storage. A decode in place now equals the decode into
    another buffer, bit for bit. The decoder holds the scratch, allocated in `dec_new`; a
    separate destination takes no copy.

**Corrected text:**
- the rotator's entry count above (83, not 84), and in `BENCHMARKS.md`;
- `_set_ypr`'s comment: it turns about the fixed axes by roll, pitch, then yaw;
- the decoder's comment on uneven layouts: a source's loudness and direction vary;
- the 2.11.1 CHANGELOG's "they take no trigonometry and are exact at the poles". That holds
  for `_sh_xyz` and the harmonic recursion. `dhvani_ambi_sh`'s angle form builds its unit
  vector with cos and sin, and cos(π/2) is 6.1e-17 in floating point. Decision 3 already
  says this rightly.

### Verification

`sweep_2_11_3` in `tests/ambisonics.tcyr`:
- **Axis vectors** of 1.5·2^-540, 5e-324, 1.5·2^520, the largest double, 1.5·2^515 (whose
  square overflows) and a full-mantissa 1.6·2^-515 (whose square rounds subnormal), along
  +x, −y and +z: each gives the unit vector's 64 order-7 gains bit for bit.
- **Off-axis:** a tiny and a huge diagonal are each within 1e-15 of (1, 1, 0)'s gains.
- **Refusals still hold:** zero, and NaN or infinity in any coordinate.
- **The encoder** takes tiny and huge vectors.
- **In place:** at order 1 to 4 loudspeakers and order 2 to 9, over 3 frames, an in-place
  decode equals the decode into another buffer.

On 2.11.2 the group fails 9 of its checks.

**Mutation:** 15 mutants of the changed lines, 13 caught. Two are equivalent by design:
- **raising the 2^-500 threshold.** Scaling by a power of two is exact, so a vector scaled
  that need not be gives the same bits;
- **copying every frame, not only in place,** which gives the same arithmetic on the same
  values.

The 2^515 and 2^-515 vectors were added before the run, to pin the thresholds. The first run
still left one more alive, a test gap now closed: the 1.5·2^-515 vector's square is exact
even as a subnormal (9·2^-1032), so it is now a full-mantissa 1.6·2^-515.

