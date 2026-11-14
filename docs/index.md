# Documentation

Use the guide for the task you are performing. Instructions describe the source revision being read; they do not establish compatibility with every ACT or game version.

| Task                                   | Start here                                           | Reference                                                                                                                        |
| -------------------------------------- | ---------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| Install, upgrade or recover the plugin | [Windows ACT plugin](windows-act-plugin.md)          | [Settings storage](settings.md)                                                                                                  |
| Configure the plugin                   | [Settings UI](ui-settings.md)                        | [Overlay controls and preview](overlay-controls.md)                                                                              |
| Add or change an encounter             | [Content authoring](content-authoring.md)            | [Timeline format](timeline-contract.md), [translation](translation-contract.md), [checked examples](examples/timeline-authoring) |
| Build, test or contribute              | [Development](development.md)                        | [Documentation maintenance](development.md#documentation-maintenance)                                                            |
| Adapt to a game patch                  | [Game client updates](client-updates.md)             | [Opcode maintenance](opcode-updates.md), [executable comparison](opcode-snapshots.md)                                            |
| Update packet decoding                 | [Opcode maintenance](opcode-updates.md)              | [Executable comparison](opcode-snapshots.md), [JSON formats](opcode-json.md)                                                     |
| Check attribution                      | [Content and data provenance](content-provenance.md) | [Third-party notices](licenses)                                                                                                  |

## Reading the references

For the proposed architecture and staged improvement roadmap, see [Reliable combat assistance](combat-assistance-design.md). It distinguishes planned work from the current contracts below.

| Value                                        | Where to find it                                                                                                        |
| -------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- |
| Toolchain and dependency versions            | Project manifests linked from [development](development.md#requirements)                                                |
| Accepted settings and version handling       | [Settings format and codec](settings.md)                                                                                |
| Supported decoder builds and packet mappings | The [bundled profile](../dotnet/Rangbot.Host/Ffxiv/Packets/ffxiv-opcodes.toml); diagnostics identify the active profile |
| Import commands and source attribution       | [Import workflow](development.md#import-tooling) and [provenance](content-provenance.md)                                |

Examples marked synthetic use fictional IDs and timings. A passing fixture or sample preview verifies the supplied input; actual game support needs matching live input and observed output.
