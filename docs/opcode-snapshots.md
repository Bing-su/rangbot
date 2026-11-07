# Opcode snapshots and comparison

`rangbot-util` identifies host packet code in the installed client using a bundled
reference for all 21 packets in the registered Korean baseline. Users need only
their current `ffxiv_dx11.exe`. An old executable, a saved baseline, and a Ghidra
installation are not required. This produces correspondence evidence, not a host
profile update.

See [Opcode JSON formats](opcode-json.md) for the shared output contracts.

## Commands

Run this command from the repository root with the currently installed client:

```powershell
cargo run -p rangbot-util -- opcode-compare -c "C:\path\to\game\ffxiv_dx11.exe" > correspondence.json
```

| Command                                         | Output and exit status                                                                                                                                                     |
| ----------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `opcodes -c <client>`                           | JSON inventory with seed names only for registered exact client hashes.                                                                                                    |
| `opcode-compare -c <client>`                    | Analyze the current executable against the bundled reference. JSON correspondence for all 21 packets; exit zero only if every name has one unique match.                   |
| `opcode-inspect -c <client> --opcode <decimal>` | Inspect a single extracted case, including unnamed capture candidates, with call RVAs, code fingerprints, optional forwarding byte count and explicit unavailable reasons. |
| `opcode-snapshot -c <verified-client>`          | Maintainer tool: export only the verified client's named packet reference as JSON. Unknown clients and incomplete references are rejected.                                 |

Every client path is supplied by the caller. The executable is read without being
run or modified. Ghidra and REA are not runtime or build dependencies.

For example, inspect Korean NpcSpawn using the same interface available to unnamed candidates:

```powershell
cargo run -p rangbot-util -- opcode-inspect -c "C:\path\to\game\ffxiv_dx11.exe" --opcode 276
```

The output has kind `opcode_inspection`, client identity, normalization and one `packet` using the snapshot fields below. An absent opcode fails without JSON output. An existing case with unsupported code retains `signature: null` and its `unavailable` reason. This command can inspect unnamed cases that the maintainer's named-reference export intentionally excludes. A forwarded byte count describes a native forwarding call; it does not recover field meanings or prove live packet delivery.

## Bundled reference maintenance

[opcode-reference.json](../crates/rangbot-util/data/opcode-reference.json) is a
runtime resource embedded in the tool. It stores named code fingerprints and
their verified client identity; it contains no executable bytes. An unknown file
hash does not prevent comparison with these fingerprints. No old client is read
at runtime and no external baseline/candidate JSON arguments are accepted.

Maintainers refresh this resource after verifying a new client and its host
packet names. Export it to a temporary file first, inspect the changes, and then
replace the bundled resource and run the Rust checks. Do not redirect Cargo's
output straight into a resource it embeds at compile time.

```powershell
New-Item -ItemType Directory target -Force | Out-Null
cargo run -p rangbot-util -- opcode-snapshot -c "C:\path\to\verified\ffxiv_dx11.exe" > target/opcode-reference.next.json
# Review the new reference before replacing the bundled resource.
Copy-Item target/opcode-reference.next.json crates/rangbot-util/data/opcode-reference.json
cargo test --workspace
```

The registered client identity and host profile must agree before names can be
exported. Routine users run only `opcode-compare -c <client>`; reference updates
ship with the tool. A compiler/layout change can still require a maintainer to
investigate unmatched packets and publish an updated reference.

## Saved evidence

| Field                                                    | Meaning                                                                                                                                 |
| -------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| `format_version`, `normalization`                        | Snapshot schema and code normalization algorithm identity. Incompatible identities are rejected.                                        |
| `client.client_sha256`                                   | Hash of the exact file whose code was inspected.                                                                                        |
| `client.region`, `client.build`, `client.profile_sha256` | Naming provenance when the client matches a registered baseline. Unknown clients use `null`.                                            |
| `packets[].opcode`, `case_rva`, `name`                   | Opcode inventory and optional seed name from the known host profile.                                                                    |
| `signature.call_rvas`                                    | Ordered direct calls observed in the case prefix, retained for investigation. Addresses are not matching keys.                          |
| `signature.route_sha256`                                 | Case prefix with relocation-dependent branch/call/RIP displacements removed. Local branch destinations remain significant.              |
| `signature.wrapper_sha256`                               | Forwarding wrapper code, with the observed opcode argument/selector constants removed. Other constants and behavior remain significant. |
| `signature.forwarded_bytes`                              | Selected fifth argument of the observed forwarding call. This is not a received payload length or a validated decoder layout.           |
| `signature.processing_sha256`                            | Ordered processing function fingerprints, including outbound tail-jump code up to four levels.                                          |
| `unavailable`                                            | Why the case could not be fingerprinted. No placeholder fingerprint is invented.                                                        |

The forwarding selector follows a bounded subset of integer register operations
and branches. It only knows the incoming opcode argument when the dispatcher
explicitly loads it from the packet header. Otherwise the value must be set by
the wrapper. Unknown runtime conditions explore both paths, and the forwarded
byte count must be unique. In `BattleTalk2`, this distinguishes several opcodes
that share a case and wrapper but select different byte counts.

Some packets, including `RSVData`, call processing directly. If no forwarding
contract can be established, the entire first called function remains part of
the processing fingerprint instead of being discarded. Forwarding fields are
`null` in that case.

Windows unwind metadata bounds ordinary functions. A leaf function without an
unwind record uses the conservative region up to the next recorded function,
bounded to 64 KiB. This retains adjacent padding/data and can therefore reject a
match after an unrelated nearby change. Case extraction uses the prefix up to
the first unconditional transfer; unsupported indirect case flow stays unavailable.
This is a deliberately bounded code comparison, not a general decompiler.

## Match decisions

| Status        | Meaning                                                                                                                                                                        |
| ------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `matched`     | Exactly one candidate matches the route, wrapper, forwarded count and processing fingerprints, and the baseline name does not share that signature with another baseline name. |
| `ambiguous`   | Multiple candidate opcodes or baseline names share the signature; no candidate is chosen by its old opcode or address.                                                         |
| `missing`     | No candidate matches. Code, register allocation, structure or layout changes can require investigation.                                                                        |
| `unsupported` | The named baseline packet has no usable signature.                                                                                                                             |

Unresolved rows are still written to standard output, followed by a diagnostic on
standard error and a nonzero exit status. Invalid reference data fails before a
report is written. The embedded reference parser rejects unknown fields,
duplicate opcodes/names, inconsistent signature states, malformed hashes and
incompatible versions. It requires complete signatures for every named packet.

The comparison does not use names assigned to the current client. That client can have an unknown
hash and region; the report marks that region as unknown. Two explicitly known
different regions are rejected. A code match does not establish the candidate's
game region/build or validate payload meaning. Verify those separately before
changing the bundled host profile. Nested callees, global data
identities and compiler changes can affect semantics beyond these fingerprints;
`matched` is code correspondence evidence, not permission to publish automatically.

## Verification on 2026-11-06

| Check                                                                                                                     | Result                                                                                                 |
| ------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------ |
| Korean build `2026.10.06.0000.0000`, SHA-256 `db9824efac6d5370ab64b02353e882931dda447e160ee1a5d9e5dcba43695728`           | Every one of the 20 host packets has a unique signature among the full 699-opcode inventory.           |
| In-memory client copy with all 20 table opcodes and their forwarding argument/selector constants remapped to unused slots | All 20 names matched their new opcodes; the copied image was never executed.                           |
| Synthetic relocated instructions and snapshots                                                                            | Call/RIP displacement changes, case/call RVA changes and inventory reordering preserve correspondence. |
| Changed field offsets, ordinary constants, local branch topology and forwarding byte counts                               | Changes remain visible; no fuzzy fallback carries names forward.                                       |
| Missing, duplicate and unsupported signatures                                                                             | Explicit unresolved status, with a failing CLI exit status.                                            |

The optional real-client regression reads a locally supplied registered client:

The 2026-11-07 NpcSpawn field-consumer trace extended the same Korean baseline to 21 names. Regenerated reference extraction, direct comparison and the in-memory opcode/forwarding-constant remapping regression all passed with those 21 packets. This extends the earlier 20-packet observation without changing its historical scope.

```powershell
$env:RANGBOT_TEST_CLIENT = "C:\path\to\game\ffxiv_dx11.exe"
cargo test -p rangbot-util all_named_packets_match_after_real_opcode_and_wrapper_constants_are_remapped -- --ignored --nocapture
```

Normal `cargo test --workspace` validates the bundled reference and runs portable
synthetic tests without a game installation. The real-client test modifies only
an in-memory copy and compares it against the embedded reference. Actual
cross-patch validation still requires two independently released client builds;
the remapping regression does not substitute for that evidence. Keep local
executables and full disassemblies out of version control; the compact verified
reference is checked in as a runtime resource.
