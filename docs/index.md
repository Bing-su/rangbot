# Documentation

Use the guide for the task you are performing. Instructions describe the source revision being read; they do not establish compatibility with every ACT or game version.

| Task                                       | Start here                                                  | Reference                                                                                  |
| ------------------------------------------ | ----------------------------------------------------------- | ------------------------------------------------------------------------------------------ |
| Install, upgrade or recover the plugin     | [Windows ACT plugin](windows-act-plugin.md)                 | [Settings storage](settings.md)                                                            |
| Configure the plugin                       | [Settings UI](ui-settings.md)                               | [Overlay controls](ui-settings.md#overlay-controls), [preview](ui-settings.md#preview)     |
| Add or change an encounter                 | [Content authoring](content-authoring.md)                   | [Timeline contract](timeline-contract.md), [translation contract](translation-contract.md) |
| Plan the engine replacement                | [Implementation plan](engine-replacement.md)                | [ECS experiments](encounter-ecs.md)                                                        |
| Evaluate proposed encounter changes        | [API and engine proposal](encounter-api-proposal.md)        | [API experiments](encounter-api-growth.md)                                                 |
| Review an encounter design                 | [Encounter design](encounter-design.md)                     | [Integration review and experiments](encounter-experiments.md#integration-review)          |
| Reason about trigger state and timing      | [Encounter theory](encounter-theory.md)                     | [Mechanic inputs](../src/content/MechanicInput.resi)                                       |
| Build, test or contribute                  | [Development](development.md)                               | [Import workflow](development.md#import-tooling)                                           |
| Adapt to a game patch                      | [Game client updates](client-updates.md)                    | [Bundled profiles](../dotnet/Rangbot.Host/Ffxiv/Packets/ffxiv-opcodes.toml)                |
| Inspect packet captures or update decoding | [Capture and replay](client-updates.md#capture-and-replay)  | [JSON formats](opcode-json.md)                                                             |
| Check third-party attribution              | [Source attributions](licenses/third-party-attributions.md) | [License notices](licenses)                                                                |

Examples marked synthetic use fictional IDs and timings. A passing fixture or sample preview verifies the supplied input; actual game support needs matching live input and observed output.
