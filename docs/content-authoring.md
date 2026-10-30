# Content authoring

The example under `src/engine/fixtures` is synthetic and is not a supported game encounter. It demonstrates the current, deliberately limited authoring contract.

| File                                 | Purpose                                                                                               |
| ------------------------------------ | ----------------------------------------------------------------------------------------------------- |
| `example.ts`                         | Zone ID, initial cast anchor, timeline entries, and cast-triggered alerts.                            |
| `example.en.toml`, `example.ko.toml` | Human-authored messages. Timeline entry IDs and alert message keys refer to `[messages]` keys.        |
| `example.replay.toml`                | Ordered synthetic log, tick, and source-loss inputs with explicit elapsed times and sequence numbers. |

To add content, create a TypeScript definition and TOML catalogs following the example. Give each timeline entry an offset in milliseconds; define the initial synchronization cast and any later time-windowed resynchronizations. Add alert triggers with ability IDs, delays, and message keys. For a grid instruction, specify both the display-relative cell and the edge that points north, and write a text message that describes the same destination.

For other diagrams, use `instruction: { kind: "canvasScene", reference: { kind: "screen" }, elements: [...] }`. Elements are drawn in array order using normalized coordinates from 0 to 1, with the origin at the top left. Supported kinds are `rect`, `circle`, `line`, `polygon`, `image`, semantic `marker`, and directional `path`; see [the synthetic scene](../src/engine/fixtures/scene.ts) and [dynamic example](../src/engine/fixtures/dynamic.ts). Markers and paths use the roles `safe`, `danger`, or `neutral`, whose colors are selected by the renderer. Use `{ kind: "arena", north: "top" }` as the reference when the north edge is known; coordinates remain display-relative and are not rotated automatically. Colors are hexadecimal RGB or RGBA. Images must be embedded PNG, JPEG, or WebP data URLs, at most 100,000 characters and 2,048 pixels per side; network URLs are rejected. Scenes contain at most 32 elements. The translated alert must describe the instruction in text, and a missing or undecodable image is reported instead of guessed.

Add a replay fixture and tests that assert the timeline, alerts, and reset behavior for the mechanic. Call `verifyContent.verify` with the definition and catalogs to detect missing English keys; Korean may fall back to English. Run `bun run test` and `bun run check`. Input and translated text must be reviewed against real evidence before content is listed as supported.

An optional synchronous `condition` receives a read-only parsed cast event and must return a boolean. Use it for conditions supported by the cast itself, such as its source or target ID; avoid depending on localized ability names. It runs as project-owned TypeScript, so authors should keep it pure. Exceptions and non-boolean results reject the input.

For example, a trigger may include `condition: (event: { castSeconds: number }) => event.castSeconds >= 3`. Actor instance IDs can change between encounters, so do not assume a captured source ID is permanent.

A trigger may use a synchronous `resolve(event)` instead of a fixed `instruction`. It returns `{ messageKey, instruction }` for a known result or `undefined` for the trigger's default text-only `messageKey`. List all other possible keys in `messageKeys`; the content verifier checks them, and the engine rejects undeclared keys or invalid instructions. Resolution runs once using the matched cast, before any delay, so its result does not track later events. See [the synthetic example](../src/engine/fixtures/dynamic.ts): its durations select directions only to demonstrate the API, not a real game mechanic. Resolvers run as trusted TypeScript and should be pure. Player-specific state, accumulated encounter state and live actor positions are not available to them yet. Live ACT integration, the availability of game data, and existing content migration are not verified.

See [content provenance](content-provenance.md) for partially migrated historical candidates and their limitations.
