# Game client updates

Use this checklist after a game patch, including a hotfix. Game installation date, launcher patch number and executable `FileVersion` are not the host's build key. The exact game build and packet region select the decoder; UI and log locales do not select a region.

## Identify before editing

Run in PowerShell 7.4 or later from the repository root. Keep generated reports under ignored `target/`, and keep game executables and player captures out of Git.

```powershell
$client = 'C:\Nexon\FINAL FANTASY XIV - KOREA\game\ffxiv_dx11.exe'
$gameDirectory = Split-Path -LiteralPath $client
Get-Content -LiteralPath (Join-Path $gameDirectory 'ffxivgame.ver')
Get-FileHash -LiteralPath $client -Algorithm SHA256
New-Item -ItemType Directory target -Force | Out-Null
cargo run -p rangbot-util -- opcode-compare -c $client > target/opcode-correspondence.json
# Inspect $LASTEXITCODE: unresolved comparisons still write JSON and exit unsuccessfully.
```

Confirm that ACT's subscribed FFXIV plugin reports the same build and region in Rangbot diagnostics. A neighboring `.ver` file identifies the installed tree, but does not alone bind a copied executable to that build. Preserve the pre-patch reference in Git history and save the comparison **before** updating it. Comparing a newly generated reference with its own executable checks consistency, not cross-patch compatibility.

Check upstream as well as any local checkout: a local copy can still contain the preceding patch's tables. Pin the upstream revision used for the comparison. When upstream confirms that regions share an exact build and opcode map, update those regional mappings together, while preserving region-specific layout decisions. Matching game version labels alone are not evidence for every future patch.

## Inspect the affected boundaries

| Boundary          | What to verify                                                                                                        | Files to change when needed                                                                                                                                                                                          |
| ----------------- | --------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Packet identity   | Compare all named packets against the previous reference; inspect every unresolved result                             | [Regional profiles](../dotnet/Rangbot.Host/Ffxiv/Packets/ffxiv-opcodes.toml), [client identities](../crates/rangbot-util/data/opcode-baselines.toml), [reference](../crates/rangbot-util/data/opcode-reference.json) |
| Packet layout     | Confirm consumed offsets, types, slot counts, packing and countdown prefix; forwarded size is not a wire-length proof | [Layout catalog](../dotnet/Rangbot.Host/Ffxiv/Packets/FfxivOpcodeProfiles.cs), [decoder](../dotnet/Rangbot.Host/Ffxiv/Packets/FfxivPacketLogs.cs), host/replay fixtures                                              |
| Memory references | Require unique signature matches and valid image ranges using the host's actual resolvers                             | [Memory layout](../dotnet/Rangbot.Host/Ffxiv/Memory/FfxivMemoryLayout.cs) and matching reader/tests                                                                                                                  |
| Memory fields     | Verify object sizes, offsets and values separately from finding their root addresses                                  | [Memory readers](../dotnet/Rangbot.Host/Ffxiv/Memory), [ACT adapters](../dotnet/Rangbot.ActPlugin)                                                                                                                   |
| ACT dependency    | Verify build/region metadata, packet callback framing, GroupManager service and reconnect/process replacement         | [Subscription](../dotnet/Rangbot.Host/Ffxiv/FfxivSubscription.cs), [snapshot adapter](../dotnet/Rangbot.Host/Ffxiv/Memory/FfxivSnapshot.cs), ACT checks                                                              |
| Game data/content | Check changed jobs, territory/action IDs, translations, timeline timings and trigger semantics                        | `src/resources/ffxiv`, affected `src/content`, fixtures and provenance                                                                                                                                               |

For an unresolved opcode, use the [executable inspection commands](opcode-snapshots.md#commands). Read the dispatcher case, wrapper and relevant consumers with an available disassembler. Opcode order or a similar address is only a search hint. Shared cases can represent several packets: distinguish their actual forwarding branches and field meanings. Keep the matcher conservative rather than dropping a failing fingerprint to force a match.

For example, a shared BattleTalk wrapper may forward 40, 48 or 64 bytes depending on opcode. A matching case address cannot select the 40-byte packet by itself. RSVData has no fixed forwarding wrapper: inspect its length, key and value accesses and follow the processing tail. ActorControl and ActorControlSelf share category filters, so a changed filter can invalidate both fingerprints without changing the decoded field prefix.

Run the static memory check against the **new** executable:

```powershell
dotnet run --project tests/host/HostChecks.csproj -- --client-memory $client
```

This prints SHA-256 and resolved RVAs, and fails for missing, ambiguous or out-of-image references. It reads the file without launching or modifying the game. It does not attach to ACT, validate live object layouts or prove pointer stability. GroupManager comes from the FFXIV plugin service and is outside this executable signature check. A table signature alone does not establish field compatibility; the current shared-layout decision also uses the exact build and matching opcode evidence described below.

## Apply a coherent update

1. Change only the affected region's exact build and verified opcodes. Keep the consumed minimum prefix when the fields are unchanged; do not replace it with a wrapper's full copy size. Follow [opcode maintenance](opcode-updates.md) for layout changes and unresolved families.
2. Update tests and synthetic replay fixtures together. A fixture's JSON opcode and the opcode at IPC header byte 18 must agree. Keep historical captures labeled with their original build; obtain fresh captures rather than relabeling them as new evidence.
3. Register the verified executable SHA-256 and matching region/build in `opcode-baselines.toml`. This registry uses the current host profile for names, so remove an old regional identity when that profile's build is replaced. The old snapshot retains its provenance in Git history.
4. Export the new named snapshot into a temporary file and review identity, names, complete signatures and unavailable fields. Replace the bundled reference only after investigating unresolved comparisons; registering a hash does not independently verify its names.

```powershell
cargo run -p rangbot-util -- opcode-snapshot -c $client > target/opcode-reference.next.json
if ($LASTEXITCODE -ne 0) { throw 'Snapshot export failed; keep the bundled reference.' }
# Review the export before replacing Cargo's embedded resource.
Copy-Item target/opcode-reference.next.json crates/rangbot-util/data/opcode-reference.json
```

5. If the patch changes game data, inspect `bun run update:resources` and its sources before running it. It refreshes multiple editions, so review unrelated regional changes and record source provenance. A client hotfix does not automatically require catalog regeneration or encounter rewrites.

## Check and exercise

```powershell
cargo fmt --all -- --check
cargo test --workspace
cargo clippy --workspace --all-targets -- -D warnings
cargo run -p rangbot-util -- opcode-compare -c $client > target/opcode-correspondence-current.json
dotnet run --project tests/host/HostChecks.csproj -- --client-memory $client
bun run check
bun run build
bun run check:dotnet
bun run check:act
```

Run relevant content behavior tests if content or catalogs change. Both C# commands are required because the host and ACT plugin embed the profile separately. Build-only ACT checks do not establish live compatibility.

In ACT, verify the exact region/build, then exercise a controlled cast/action, movement, countdown/cancel, MapEffect and any changed sparse families. Check diagnostics for received, mismatched, rejected and produced records. Verify combat transitions, Content Finder settings and job gauge data against the game, and check party/target/aggro readers where available. Capture a nonempty idle baseline and at least two independent action samples; [capture, coverage and replay](opcode-updates.md#capture-and-replay) use the same decoder as live input. Test reconnect and game process replacement. Do not count synthetic fixtures or reference self-comparison as live evidence.

## Verification boundary for the current Korean profile

The Korean profile installed on 2026-11-10 was checked against the supplied executable and its installed build metadata. Seventeen named packets matched the preceding reference automatically. BattleTalk2, RSVData, ActorControl and ActorControlSelf required additional LLVM inspection; their consumed prefixes were retained. All eight memory signatures resolved uniquely through the host resolvers. Exact identity, build and mappings are owned by the linked manifests rather than duplicated here.

This update establishes static correspondence and synthetic decoder/replay coverage. Live ACT delivery and runtime memory field layouts still require the checks above. The current Global, Chinese and Korean build enables the existing job gauge, combatant, party, target and enmity readers under the shared-layout heuristic below, alongside combat state and Content Finder settings. This is a compatibility assumption, not independent runtime field verification in all three clients.

## Shared Global, Chinese and Korean build

[OverlayPlugin revision `43afdd59`](https://github.com/OverlayPlugin/OverlayPlugin/commit/43afdd5956d06d689eb5cb723f86203b19a3ebae) publishes the same exact build and twelve common packet opcodes for Global, Chinese and Korean 7.58. These agree with the inspected Korean executable. All three regional profiles now use that build. The remaining nine named opcodes in each Global/Chinese profile are transferred from the Korean client under the same-build sharing assumption; they are not independently extracted from Global/Chinese executables. Chinese ActorCast is decoded with the same packed coordinates, heading and 30-byte minimum prefix as Global/Korean for this build. This replaces the earlier capture-only exception; live Chinese field semantics remain unverified.

The host still requires a region for this shared build, even where opcodes agree: packed layouts, memory support and provenance remain regional. Log locale must not resolve that ambiguity. The TC build and existing layouts are unchanged by this opcode update.

The [memory layout policy](../dotnet/Rangbot.Host/Ffxiv/Memory/FfxivMemoryLayout.cs) allows the existing native layout for this exact build in Global, Chinese and Korean. The decision combines the shared build, matching packet opcodes and eight unique signature matches in the inspected Korean executable. Both reader creation and CombatantMemory format registration use this policy. It does not automatically enable TC, unknown regions or future builds; review the evidence when advancing it during another patch.

Each memory reference is resolved independently. Missing or ambiguous signatures leave the affected reader unavailable while other resolved readers continue; dependent outputs still require their own inputs. Existing pointer, range, value, process-lifetime and snapshot consistency checks remain in place. Native reads are read-only. Regional live captures and observations should still check that plausible values have the intended meaning, because these guards cannot detect every incorrect field offset.
