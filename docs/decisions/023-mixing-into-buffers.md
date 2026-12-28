# ADR 023: Mixing into the caller's buffer, with gains that ramp

## Status
**Accepted** (2026-12-26, 2.12.0). The first of the mixer building blocks (`roadmap.md`, the 2.12.x
line). The calls are in `src/buffer.cyr`, over one new kernel in `src/simd.cyr`.

rust-old has no form of these. The references are:
- for a constant gain, what the calls stand in for: `clone()`, `apply_gain()` and `mix()`, all ports
  with their own oracle tests. The output is the same bits, but for what the 2.12.4 amendment lists;
- for a ramp, the ambisonic encoder's (ADR 022): a line in the gain, exact at the block's last frame.

## Context

`dhvani_buffer_mix()` and `dhvani_buffer_clone()` answer with a new buffer. The allocator never frees,
so a mixer that calls either on every block loses 16.4 KB a time at 1,024 stereo frames. The two
consumers with a mixer do call them, or write the loop by hand (`review-2.11.4/G-parity.md`):
- **aethersafta's** graph nodes clone their input and sum with `mix()` every cycle;
- **shruti's** sends add a track into a bus at a level, sample by sample, and its tracks take a new
  gain at each block's edge. A gain that jumps there is heard as a click, or as a buzz while a
  fader moves.

`dhvani_simd_add_buffers()` adds without allocating. It checks no format, takes no gain, and reads
past the frames that a header claims.

## Decision

| call | dst becomes |
|------|-------------|
| `dhvani_buffer_clear(buf)` | silence |
| `dhvani_buffer_copy_into(dst, src)` | src |
| `dhvani_buffer_add_into(dst, src, gain)` | dst + src · gain |
| `dhvani_buffer_mix_into(dst, buffers, gains)` | the sum of buffers[i] · gains[i] |
| `dhvani_buffer_apply_gain_ramp(buf, from, to)` | buf · a gain moving from → to |
| `dhvani_buffer_add_into_ramp(dst, src, from, to)` | add_into, the gain moving |
| `dhvani_buffer_mix_into_ramp(dst, buffers, from, to)` | mix_into, every gain moving |

1. **None allocates.** The scaled sum takes 256 products at a time in a row on the stack.
2. **dst decides the length.** Its own frames are written, and nothing past them. A longer input is
   cut. A shorter one is followed by silence in a copy and a mix, and leaves dst as it was in an
   add.
3. **Everything is checked before anything is written,** so a refusal leaves dst alone. A null
   buffer, a gain that is not finite and dst among a mix's inputs answer
   `DHVANI_ERR_INVALID_PARAMETER`; another channel count or rate, `DHVANI_ERR_FORMAT_MISMATCH`;
   fewer gains than buffers, `DHVANI_ERR_LENGTH_MISMATCH`.
   - dst among the inputs is found by the samples, not the header: two headers can share one vec. Two
     vecs over one storage are not looked for: every buffer's vec is taken to own its storage.
   - `add_into(dst, dst, g)` is allowed. It has a meaning, dst · (1 + g).
4. **A `gains` of 0 is 1.0 for every buffer,** so a plain sum needs no vec. With no buffers the mix
   is silence, as a mixer with nothing playing should be.
5. **A gain of 0 throughout adds nothing.** A muted input's NaN would otherwise reach the bus, since
   NaN · 0 is NaN. `routing_apply` has the same rule.
6. **The ramp** is (1 − t) · from + t · to at frame f, t = (f + 1) / frames, the same for every channel.
   - It is exactly `to` at the last frame, so a block that starts where the last one ended joins it
     without a step. The caller keeps the last gain: these are functions, with no state.
   - It spans dst's frames. A shorter input gets its part of the ramp, not a steeper one.
   - from == to takes the constant path, and its bits.
7. **The product is rounded, then the sum.** `f64v_fmadd` rounds once and would be faster, but the
   answer would then depend on the CPU, and differ from `apply_gain()` then `mix()`.

## Verification

- **`tests/buffer.tcyr`:**
  - `mix_into` against `mix()`, and against `apply_gain()` on clones and then `mix()`: the same bits
    for 1 to 6 channels at 43 lengths;
  - ramps by hand; the last frame exactly the target at 199 lengths, in all three forms; two blocks
    that meet are one ramp, and a crossfade of a signal with itself is the signal, both within
    1e-15;
  - every refusal, with dst's bits compared after; headers that lie; 0 bytes over 100 blocks.
- **`tests/simd.tcyr`:** the kernel against its scalar form at 33 lengths, with NaN, infinities and
  −0.0, canaries past the end, on 256-bit and on 128-bit lanes.
- **`tests/dhvani.fcyr`:** random forms, formats, lengths, gains and headers against a sum worked out
  one sample at a time, bit for bit, 1,000 a run.
- **Mutation check:** 68 mutants of the buffer, kernel and delay lines this release added: 65 caught, 3
  equivalent. One is a check that the division after it repeats; the others change the speed alone.

## Consequences

- **Positive:** a mixer's block costs no memory, and a fader moves without a click.
- **Negative:** the caller holds a `vec` of gains, and the last gain of each input if it ramps.
- **Neutral:**
  - `mix()` and `clone()` stay the calls for offline work. `mix()` was unchanged until 2.12.4 (below).
  - A ramp costs about 7 times a constant gain in a mix (`BENCHMARKS.md`): it works out a gain a frame and
    is not packed. Four stereo inputs of 512 frames, all moving, take 66,000 cycles, about 0.2 % of the
    block's time at 48 kHz on a 3.2 GHz core. *(2.12.4: 113,000 and 0.3 % were taken on a busy machine.)*
  - The mixer and gain nodes of 2.12.1 are built on these (ADR 024).

## Alternatives considered

- **JUCE's ramp** (`AudioBuffer::applyGainRamp`, `addFromWithRamp`, read at 8.0.4). It starts exactly at
  the first gain and stops one step short of the second, adding a rounded step each frame. Blocks
  join as well, but the block never plays its own target, and dhvani's encoder already ends on it.
- **An exponential ramp,** even in decibels. It cannot reach or leave 0, which a mute does.
- **A mixer object** that keeps its inputs and their last gains. That is the mixer node's job.
- **Refusing an input of another length.** aethersafta's sources come in blocks of any length, and
  `mix()` takes them.

## Amended in 2.12.4 (the 2.12.x close-out sweep)

- **`mix()` reads the frames an input's header claims,** as `mix_into()` always has. It added the whole vec, so
  the old samples behind a short last block were heard. It is `mix_into()` into a buffer of its own now, with
  the bits it had for every sound buffer.
- **A header with a channel count outside 0 .. 1,024, or a rate outside 0 .. 768,000, is refused** by all that make a
  buffer from others' headers, but for `clone()`, which copies a header as it is, and the offline stretch and pitch
  shift, which keep the rate. `mix()` passed them on, and took 134 MB for two buffers of
  100 samples whose channels were −3.
- **Where "the same bits" does not hold:**
  - a gain of 0 leaves its input out, where `apply_gain()` then `mix()` makes a NaN of a NaN (decision 5);
  - `add_into` keeps a −0.0 that is in dst, where `mix()` starts from +0.0;
  - `copy_into` quiets a signalling NaN since 2.12.1, and `clone()` does not.
- **src may be dst itself, but not another part of the same storage.** Two windows of one block that overlap at an
  offset would be read after they were written, by a lane's width that depends on the CPU.
