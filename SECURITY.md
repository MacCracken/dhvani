# Security Policy

## Supported Versions

| Version | Supported |
|---------|-----------|
| 2.x, the newest release | Yes |
| 1.x and older (the Rust crate, frozen in `rust-old/`) | No |

## Reporting a Vulnerability

If you discover a security vulnerability in dhvani:

1. **Do not** open a public GitHub issue
2. Use [GitHub Security Advisories](https://github.com/MacCracken/dhvani/security/advisories/new) to report privately
3. Include: description, steps to reproduce, impact assessment
4. **Response SLA**: acknowledgement within 72 hours, fix within 14 days for critical issues
5. We will coordinate disclosure timing with you

## Scope

Dhvani is an audio processing library in Cyrius, with no FFI. Memory access is by raw
address: the length checks below are the bounds checks. Security-relevant areas include:

| Area | Risk | Mitigation |
|------|------|-----------|
| Samples from outside | NaN / Inf in, garbage or a latched state out | Effects sanitize or refuse them; the rule is that no filter, ring or meter keeps one past the block it came in ([ADR 005](docs/decisions/005-hardening-divergences.md)) |
| Parameters | NaN or out-of-range values | Range checks that a NaN fails (`dh_in_range`) |
| Integer overflow | Frame count / sample rate calculations | Validated at construction time |
| Parsers | Damaged Standard MIDI Files, SysEx, MIDI-CI, DoP frames | Every length checked against the bytes that are there; what is malformed is refused with an error code (the lenient SMF reader repairs it and records each repair) |
| SIMD kernels | A write past the row, or an instruction the CPU has not | Row helpers that pass whole lanes only; the 256-bit path opens only where CPUID and XCR0 allow it |
| Device I/O (vani, `/dev/snd`) | A transfer sized for another format | Sized from the device's negotiated format; a mismatch is refused before any transfer |

## Security Practices

- Property tests drive each invariant with fixed representative inputs (`tests/proptest.tcyr`);
  the Standard MIDI File and SysEx suites add seeded random input, damaged files included. Each
  fault that is repaired gets a regression test
- A seeded fuzz harness (`tests/dhvani.fcyr`, `cyrius fuzz`) gives the parsers malformed bytes, the
  processors samples and settings from the edges of f64, and the buffer functions headers that
  claim more than they hold
- Dependencies are pinned by tag and hash-locked in `cyrius.lock`; `lib/` is committed, so an
  upgrade shows as a diff
- A bad argument returns an error code, 0 or NaN; no public function is meant to end the
  process (ADR 005)

## Threat Model

See [docs/development/threat-model.md](docs/development/threat-model.md) for the full threat model including attack surface analysis and mitigations table.
