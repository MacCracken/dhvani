# FFI Usage Guide

## Status: FFI is a non-goal in the Cyrius port

The Rust dhvani shipped a C-compatible FFI (`src/ffi.rs`) with opaque handles
and create/free lifecycle management, for calling from C, Python, and other
languages. **The Cyrius port does not provide a C-ABI.** FFI is a deliberate
post-port non-goal, for two reasons:

- **No C boundary in Cyrius.** There is no `extern "C"` / `#[no_mangle]` /
  raw-pointer handle story. The consumer that has ported (jalwa) links the
  in-language bundle directly; shruti, aethersafta and kiran, which are still
  Rust, will when they port.
- **The free-less bump allocator breaks `*_free`.** The Rust FFI's
  `nada_buffer_free` / `nada_free_string` contract has no meaning under a
  bump allocator that never frees, so the create/free handle model can't be
  ported as-is.

See `docs/development/roadmap.md` ("Not planned") — if a C boundary is ever
needed it would be re-architected as an in-language handle table, not the old
`extern "C"` surface.

## Consuming dhvani from Cyrius (the FFI replacement)

There is no shared library to `dlopen`. A Cyrius consumer links the dist bundle
`dist/dhvani.cyr` (rebuild with `cyrius distlib`) and calls the flat `dhvani_*`
surface directly — the same operations the Rust FFI wrapped, minus the handle
lifecycle:

```cyr
# Create 1 second of stereo silence at 44.1 kHz (0 for sizes it cannot make;
# no NULL handle, no free)
var buf = dhvani_buffer_silence(2, 44100, 44100);

# Apply gain, clamp, read level — all in place, alloc-free
dhvani_buffer_apply_gain(buf, 0.5);
dhvani_buffer_clamp(buf);
var rms = dhvani_buffer_rms(buf);

# Access the raw sample vec + its length
var samples = dhvani_buffer_samples(buf);
var len = dhvani_buffer_total_samples(buf);
```

Notes for anyone porting off the old C API:

- Constructors return a **0 sentinel** instead of a `NULL` handle: check `== 0`.
  What they refuse differs:
  - `dhvani_buffer_from_interleaved()` returns 0 for zero channels, a rate outside
    1 .. 768,000, or a length that is no multiple of the channels.
  - `dhvani_buffer_silence()` returns 0 for a negative count or rate, a rate past 768,000,
    or a size past the vec limit. It takes 0 channels and a rate of 0.
  - Both return 0 past 1,024 channels (`DH_MAX_CHANNELS`, 2.11.7), as every constructor
    that takes a channel count does, and for a refused allocation (2.11.5).
- There is **no `_free`**: the bump allocator reclaims nothing during a render,
  so buffers are not individually released. Size the workload accordingly (see
  `rt-safety.md`).
- Values that were error-typed in Rust come back as sentinels (negative code /
  NaN / 0), not `Result` — there is no unwinding.

## Cross-language (C / Python) consumers

Not supported. Wrap dhvani from another Cyrius unit; there is no `.so`/`.dylib`
to bind via `gcc -ldhvani` or `ctypes.CDLL`.
