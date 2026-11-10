# Executable opcode comparison

`rangbot-util` compares the installed client's packet-handling code with a bundled named reference. It reads the supplied executable without running or modifying it. An old executable or external decompiler installation is not required.

This guide owns executable-analysis usage and interpretation. Use [opcode maintenance](opcode-updates.md) to change host profiles; [JSON formats](opcode-json.md) defines saved output.

## Commands

Run from the repository root. Replace the quoted client path with the installed `ffxiv_dx11.exe`:

```powershell
cargo run -p rangbot-util -- opcode-compare -c "path/to/game/ffxiv_dx11.exe" > correspondence.json
```

| Subcommand                                      | Use                                                                                        |
| ----------------------------------------------- | ------------------------------------------------------------------------------------------ |
| `opcodes -c <client>`                           | Extract opcode inventory; seed names require a registered exact client identity            |
| `opcode-compare -c <client>`                    | Compare every named bundled packet; success requires one unique match per name             |
| `opcode-inspect -c <client> --opcode <decimal>` | Inspect one case, including unnamed candidates and explicit unavailable reasons            |
| `opcode-snapshot -c <verified-client>`          | Export a verified named reference for maintenance; unknown/incomplete sources are rejected |

Inspect a candidate using its numeric opcode from the inventory, rather than copying a value from another game build. An absent opcode fails without JSON. Unsupported code in an existing case retains an unavailable reason instead of an invented signature.

## Interpret correspondence

| Status        | Meaning                                                                                      |
| ------------- | -------------------------------------------------------------------------------------------- |
| `matched`     | Exactly one candidate matches the required fingerprints and the baseline name is unambiguous |
| `ambiguous`   | Several candidates or baseline names share the signature; no fallback to old address/opcode  |
| `missing`     | No candidate matches; compiler or layout changes can require renewed investigation           |
| `unsupported` | No usable baseline signature                                                                 |

Unresolved comparisons still write their report, then exit unsuccessfully and emit diagnostics to stderr. Invalid inputs fail before JSON output. See the CLI's help for current arguments; stdout for analysis commands contains machine-readable output.

Fingerprints normalize relocation-dependent instruction values while retaining relevant constants and control flow. A forwarded byte count describes a native call, not received wire length or field meaning. Unsupported flow remains explicit. The bounded comparison is not a proof of complete semantic equivalence: callees, global data and compiler changes may alter behavior beyond a fingerprint.

An unknown client hash may still yield code matches, but unknown provenance stays unknown. Known cross-region mismatches are rejected. Verify candidate region, exact build and packet meaning separately before updating a host profile.

## Maintain the bundled reference

The tool embeds [opcode-reference.json](../crates/rangbot-util/data/opcode-reference.json); [opcode-baselines.toml](../crates/rangbot-util/data/opcode-baselines.toml) records registered source identities. These files own the named packet set and baseline values, so this guide does not duplicate a packet count or build list.

1. Independently verify the new client identity and named host packets.
2. Register consistent naming/profile provenance and export into a temporary file.
3. Review the exported identity, complete signatures and unavailable states before replacing the embedded resource.
4. Run Rust checks and relevant real-client regressions. Cross-patch claims require independently released clients; synthetic opcode remapping alone is insufficient.

```powershell
New-Item -ItemType Directory target -Force | Out-Null
cargo run -p rangbot-util -- opcode-snapshot -c "path/to/verified/ffxiv_dx11.exe" > target/opcode-reference.next.json
# Review the export before replacing a resource that Cargo embeds at compile time.
Copy-Item target/opcode-reference.next.json crates/rangbot-util/data/opcode-reference.json
cargo test --workspace
```

The snapshot stores code fingerprints and provenance, not executable bytes. Keep client executables, full disassemblies and local investigation results outside version control. Change [serializers and parser](../crates/rangbot-util/src/opcode_snapshot.rs), fixtures and the format reference together if snapshot semantics change.

Compare against the previous bundled reference before replacing it. The identity registry resolves names through the current regional host profile; when its build changes, retire the old regional identity instead of retaining an entry that can no longer resolve its profile. See the [game-patch checklist](client-updates.md) for the full update order and memory checks.
