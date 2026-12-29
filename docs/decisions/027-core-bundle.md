# ADR 027: A core bundle that needs no sibling but abaco

## Status
**Accepted** (2026-12-29, 2.12.5). `[lib.core]` in `cyrius.cyml`, `dist/dhvani-core.cyr`. It amends ADR 006, point 3.

## Context

In the Rust crate the synthesis stack was optional: `synthesis`, `voice`, `creature`, `environment`, `mechanical`, `sampler`,
`acoustics` and `g2p` were features, and the default was `simd`, `dsp`, `analysis`, `midi` and `graph`. The port put every
module into one bundle and left the calls into a sibling that a program lacks to the compiler, which warns of each.

A program with abaco alone gets 50 of those warnings from `dist/dhvani.cyr`, 29 if it has the stdlib's vani. One with a game's libraries (vani, hisab,
goonj, naad, shravan, ghurni, garjan) gets 11, for svara, prani, shabda and nidhi. kiran, which is being ported, allows none. jalwa's
roadmap asks for a core as well.

## Decision

1. **`dist/dhvani-core.cyr` is dhvani with the Rust crate's default features:** 65 of the 74 modules, those of `[lib]` in
   the same order, less `synthesis`, `sampler`, `voice_synth`, `g2p`, `creature`, `environment`, `mechanical`, `acoustics` and
   `playback`. It calls abaco and the stdlib, and nothing else.
2. **`dist/dhvani.cyr` stays as it is.** Nobody has to change. A program includes one of the two, never both.
3. **`scripts/bundle-gate.sh` holds it to that,** in CI too: the two lists agree, each module has the same text in both
   bundles, and a program outside this repo compiles with abaco alone, on x86_64, aarch64 and Windows, without a warning, and
   passes the checks that the full bundle passes (`tests/bundle_surface.cyr`). `cyrius test` can't show it, because here it
   puts every `[deps]` bundle in front of a suite.

## Consequences

- **Positive:** no warning, and a program that never reaches the voices can't be told apart from one that forgot a library.
- **Negative:** a new module goes into two lists. The gate says so when one is forgotten.
- **Neutral, and measured:** the core itself saves little source. The wrappers are thin:

  | bundle | source | needs |
  |---|---|---|
  | `dhvani.cyr` | 1.38 MB | a sibling for each feature that is used |
  | without the voices and the sampler | 1.36 MB | abaco 0.53, hisab 4.43, goonj, garjan, ghurni, vani |
  | **`dhvani-core.cyr`** | **1.31 MB** | **abaco 0.53** |
  | error, simd, clock, buffer and graph | 0.13 MB | nothing |

- **`cyrius deps` still brings all of dhvani's `[deps]`.** It vendors them for whichever bundle a consumer names, and a build
  compiles them all. A program with abaco and the core gets 18.9 MB of source into `lib/`, of the 24 MiB that a program may
  have, and the siblings' own warnings: `detect_format`, defined by sankoch and by shravan, and on Windows shravan's
  `is_err` and a relocation table that is three quarters full. So the core is free of warnings, and a program that takes it
  this way is not. On cyrius 6.7.24 a consumer can't refuse them: `modules = []`, `optional`, `scope = "test"` and `target` in its own
  `[deps.X]` were tried, and dhvani's entry is resolved in its place. See the alternatives.

## Alternatives considered

- **A bundle without the four modules that kiran's warnings name,** and with the others. It is one more bundle to keep, needs
  six libraries, and nobody calls what it has over the core. kiran's Rust crate took dhvani with its default features.
- **A bundle of the clock and the graph,** which is all that kiran's own code calls. It is as easy, and would save a program
  1.72 MB against the core and abaco. But a game that wants an effect in kiran's graph needs the core. Not built until
  kiran asks: it is five lines in `cyrius.cyml`.
- **`optional = true` on the siblings in dhvani's `[deps]`,** behind a feature that is on by default, as hoosh has it. A
  consumer's resolve leaves optional dependencies out, so `lib/` falls to 4.8 MB with the core and abaco, and from 17.7 to
  13.5 MB with a game's libraries, and no warning is left on any target but shravan's `is_err` in the game on Windows. But a program that takes the full bundle and trusts dhvani to bring the siblings would get
  50 warnings of undefined functions, and would have to declare those it uses. That breaks consumers, so it isn't for a patch
  release. It stays on the roadmap.
