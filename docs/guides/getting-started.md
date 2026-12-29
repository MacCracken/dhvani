# Getting started with dhvani

## Build

```sh
cyrius deps                              # resolve dependencies
cyrius build src/main.cyr build/dhvani    # compile the smoke binary (the tests compile the modules)
cyrius test                              # run every suite under tests/
```

## Layout

- `src/<module>.cyr` — the engine, one flat file per module. `[lib].modules` in `cyrius.cyml` orders them.
- `src/main.cyr` — a smoke binary: it prints "dhvani ready" and includes no module.
- `tests/` — test suite (`.tcyr` files, auto-discovered by `cyrius test`).
- `rust-old/` — original Rust source preserved for parity checks. Do not modify; it's the reference oracle.

## Adding a feature

1. Add `src/<module>.cyr`, list it in `[lib].modules` and `[lib.core].modules` in `cyrius.cyml` in dependency
   order (only in the first if it calls a sibling other than abaco), and run `cyrius distlib --all`. After a change
   to an existing module, only the `cyrius distlib --all`.
2. Cross-check parity against `rust-old/`.
3. Add `tests/<module>.tcyr`, or a group to the module's suite.
4. Run `cyrius test`.
5. Add a CHANGELOG entry. Maintainers bump `VERSION` ([CONTRIBUTING.md](../../CONTRIBUTING.md)).

## Usage example

The dist bundle (`dist/dhvani.cyr`, rebuilt with `cyrius distlib --all`) exposes a
flat `dhvani_*` surface. A program without the synthesis stack takes `dist/dhvani-core.cyr`, after abaco: everything
on this page is in it. A few reads and writes exist only as the structs' derived
accessors: `DhSpectrum_magnitude_db`, `DhSpectrum_peak_magnitude_db`, `DhSpectrum_fft_size`,
`DhSpectrum_sample_rate`, `DhCompressorParams_set_ratio`. A minimal buffer + DSP pass:

```cyr
# 1 second of stereo silence at 48 kHz
var buf = dhvani_buffer_silence(2, 48000, 48000);

# apply -6 dB of gain, then clamp to [-1, 1]
dhvani_buffer_apply_gain(buf, 0.5);
dhvani_buffer_clamp(buf);

# read back levels
var peak = dhvani_buffer_peak(buf);
var rms  = dhvani_buffer_rms(buf);
```

Wrapping an existing interleaved f64 block (no `Result`: the answer is a buffer or 0):

```cyr
var buf = dhvani_buffer_from_interleaved(samples, 2, 48000);
if (buf == 0) { return 0 - 1; }   # 0 for channels, a rate or a length it cannot use
```

Mixing in a render loop (2.12.0). `dhvani_buffer_mix` and `dhvani_buffer_clone` make a new buffer, which
nothing frees, so a loop mixes into one it made before it started:

```cyr
# before the loop: the output, the sources' buffers, and two gains for each
var out = dhvani_buffer_silence(2, 512, 48000);
var sources = vec_new();   # a buffer handle for each source
var last = vec_new();      # the gain each ended the last block on
var next = vec_new();      # the gain each moves to in this one

# every block: 0 bytes, and a fader that moves does not click
if (dhvani_buffer_mix_into_ramp(out, sources, last, next) != DHVANI_ERR_NONE) { return 0 - 1; }
var i = 0;
while (i < vec_len(last)) { vec_set(last, i, vec_get(next, i)); i = i + 1; }
```

One send onto a bus is `dhvani_buffer_add_into(bus, track, level)`, after `dhvani_buffer_clear(bus)` at the
start of the block.

Or let a graph do it (2.12.1). Each source is a chain of nodes into a mixer, and a gain or a pan that is set
moves across the next block:

```cyr
# before the loop: one source through a gain, a reverb and a pan into a mixer
var g = dhvani_graph_new();
var mic = dhvani_input_graph_node(2, 48000, 2048);   # room for two graph blocks and the source's longest, or more
var fader = dhvani_gain_graph_node(0.8);
var room = dhvani_reverb_new(dhvani_reverbparams_default(), 48000);
var pan = dhvani_pan_new(0.0);
dhvani_graph_add_node(g, 1, mic);
dhvani_graph_add_node(g, 2, fader);
dhvani_graph_add_node(g, 3, dhvani_reverb_graph_node(room));
dhvani_graph_add_node(g, 4, dhvani_pan_graph_node(pan));
dhvani_graph_add_node(g, 5, dhvani_mixer_graph_node(1));
dhvani_graph_connect(g, 1, 2);
dhvani_graph_connect(g, 2, 3);
dhvani_graph_connect(g, 3, 4);
dhvani_graph_connect(g, 4, 5);
var proc = dhvani_graph_proc_new(2, 48000, 512);
dhvani_swap_handle_swap(dhvani_graph_proc_swap_handle(proc), dhvani_graph_compile(g));

# right before a live source's first block: silence for one block of the graph's, or blocks of another length
# leave holes at first. (Where the source's blocks vary, add the longest less the first one.)
dhvani_input_graph_node_push(mic, dhvani_buffer_silence(2, 512, 48000));

# every block: `captured` of any length up to the room left. push answers how many frames it took, and
# dhvani_input_graph_node_push_from(mic, captured, took) takes the rest after the next cycle
dhvani_input_graph_node_push(mic, captured);
dhvani_gain_graph_node_set_gain(fader, 0.5);
dhvani_pan_set_pan(pan, 0.3);
var out = dhvani_graph_proc_process(proc);    # the processor's own buffer, good until the next call
```

A node that is late, such as the denoiser, puts its path behind the others. One call lines them up (2.12.3), at
the price of an output as late as the latest path:

```cyr
var swap = dhvani_graph_proc_swap_handle(proc);
var plan = dhvani_graph_compile(g);           # keep hold of the plan that plays
dhvani_graph_proc_set_compensation(proc, 1);
dhvani_swap_handle_swap(swap, plan);

# now and then: a setting may have moved a latency since
if (dhvani_plan_is_stale(plan) == 1) {
    plan = dhvani_graph_compile(g);          # off the render path
    dhvani_swap_handle_swap(swap, plan);     # between two cycles, on the thread that runs them
}
```

A microphone usually wants a gate (2.12.2), early in its chain, so that the room is not heard between the
words. This one opens at −45 dB, closes at −51 after 200 ms of quiet, and turns down by 30 dB:

```cyr
var params = dhvani_gateparams_new(f64_neg(45.0), 6.0, 30.0, 2.0, 200.0, 150.0);
var gate = dhvani_gate_new(params, 48000);      # dhvani_gate_process(gate, buf) runs it alone
```

No call takes a connection out, so a graph whose wiring changes is built again, from the nodes it had. Keep them:
their gains, and what a compensated path holds, go on from where they were.

```cyr
var with_gate = dhvani_graph_new();
dhvani_graph_add_node(with_gate, 1, mic);
dhvani_graph_add_node(with_gate, 6, dhvani_gate_graph_node(gate));
dhvani_graph_add_node(with_gate, 2, fader);
# ... the reverb, the pan and the mixer as before, then the connections, the gate's in place of 1 -> 2
dhvani_graph_connect(with_gate, 1, 6);
dhvani_graph_connect(with_gate, 6, 2);
```

When a non-trivial design choice deserves an ADR, add it to [`docs/decisions/`](../decisions/);
[`../adr/template.md`](../adr/template.md) lists the sections.
