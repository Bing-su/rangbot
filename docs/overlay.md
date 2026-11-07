# Game overlays

| Surface  | Presentation                                                                                                          | Ownership                                                                            |
| -------- | --------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------ |
| Timeline | Fight title/time, decimal countdowns, two emphasized imminent events, dense subsequent rows                           | Independent position; comfortable/compact density; rows bounded by available height  |
| Alerts   | Arrival order; natural-width background; centered text and optional mechanic icon; each diagram below its own message | Independent position; white information, yellow warning, coral alarm; overflow count |

Both surfaces use the same renderers for settings samples and live output. Positioning displays a sample instead of an empty gray rectangle. Cancel restores the original position. An explicit preview lasts four seconds. Light/dark themes belong to the game overlays; ACT remains light. Palette fields in `src/lib/overlay/overlay-presentation.ts` drive both renderers.

Explicit previews and positioning always show sample content, including when live visibility is off. They do not change either visibility preference.

| Presentation boundary | Responsibility                                                                                                                                                                                 |
| --------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `overlay-model.ts`    | Translates content-owned alerts and timeline rows, formats ACT diagnostics, and builds the game frame from explicit state, language and display options; no Svelte state, timers or host calls |
| `draw-alerts.ts`      | Caches at most 64 text layouts per Canvas context, keyed by font, translated text and icon space; expiration and overflow are still evaluated on every draw                                    |

Text layout uses logical pixels. Theme colors and canvas scaling apply on each draw, so changing theme or scale can reuse measurements without retaining old presentation settings. Changed language text or icon presence selects a different layout. Old contexts and their caches can be collected together.

## Timeline projection

| Evidence                                                               | Display                                                                   |
| ---------------------------------------------------------------------- | ------------------------------------------------------------------------- |
| Authored, eligible branch options before their selection window closes | Equal-strength candidate groups; offsets labeled “After selection”        |
| Selected branch                                                        | Only the selected option's executable rows                                |
| Authored merge without an observed merge signal                        | Relative offsets labeled “After merge”; no guessed absolute merge time    |
| Observed merge                                                         | Normal countdowns from the actual merge clock                             |
| Loop                                                                   | Current iteration number; current/next-body rows from the runtime preview |
| Internal phase/option IDs                                              | Hidden; no fabricated A/B or P2 labels                                    |

`timeline-display.ts` is a pure projection. It applies visibility and audience filters without creating scopes or delivering cues. The ACT diagnostic timeline continues to use `upcoming`. Changing screen density or animation time cannot change combat behavior.

## Icons

Timeline KDL events and TypeScript alerts accept the same optional semantic `icon` ID. Omit it to show text alone. For example:

```kdl
event "spread" 8 name="Spread" icon="mechanic.spread"
```

```typescript
alert: { messageKey: "stack", severity: "alert", icon: "mechanic.stack" }
```

| IDs                                                         | Intended use                                  |
| ----------------------------------------------------------- | --------------------------------------------- |
| `mechanic.spread`, `mechanic.stack`                         | Separate / gather                             |
| `mechanic.tankbuster`, `mechanic.raidwide`, `mechanic.move` | Heavy target attack / party damage / movement |
| `status.info`, `status.warning`                             | General information / warning                 |
| `structure.choice`, `structure.merge`, `structure.loop`     | Structural timeline markers                   |

`src/engine/icon.ts` validates IDs independently of the renderer. `overlay-icons.ts` imports only selected nodes from the `lucide` library, creates SVGs, and caches decoded images by ID/color. Icons are not decoded per frame. A mechanic icon occupies the single icon slot; no extra severity icon is added. A failed icon or diagram is omitted while text remains visible and the failure is reported.

The package includes the [Lucide ISC and Feather MIT notices](licenses/lucide-isc-and-feather-mit.txt), which the Windows packager copies with the other license notices.

To add repository-owned artwork, add a semantic ID to the schema, import a trusted SVG using `?raw`, and register that string in `sources`. Use `currentColor` for theme coloring and retain the artwork's license. Encounter content references IDs rather than file paths or URLs.

## Animation and transport

| Boundary                   | Contract                                                                                                                                                          |
| -------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Input → engine             | Only authoritative observations advance combat state                                                                                                              |
| Engine checkpoint → Canvas | Target 60 Hz display interpolation; source silence beyond three seconds clears live output                                                                        |
| Canvas → WebView2          | Two reusable 5,760,000-byte RGBA buffers; metadata-only messages; no image compression or base64                                                                  |
| Producer → native copy     | One in-flight frame per surface; drawing waits for acknowledgement instead of producing discarded frames; a missing acknowledgement stops and clears that surface |
| Native validation          | Known surface, ≤900×1600 pixels, bounded buffer size, valid source/sequence/frame and expiry                                                                      |
| Native presentation        | Reused top-down DIB, premultiplied BGRA, `UpdateLayeredWindow`; per-pixel alpha rather than a color key                                                           |

These are timing targets, not a measured game FPS guarantee. Browser tests exercise real Canvas pixels with a simulated copy/ack boundary; the .NET Framework smoke test checks descriptor validation, alpha conversion, positioning and byte-loaded plugin discovery. Actual WebView2 shared memory, occluded ACT animation, game readability and multi-monitor/DPI behavior need Windows acceptance.

## Summerford verification

Follow the [Summerford sequence](windows-act-plugin.md#summerford-test). Leave the branch unselected to inspect both candidates; select left/right on separate pulls; merge and enter the loop to inspect observed timing and the current iteration.

| Command                                              | Expected output                                                                                            |
| ---------------------------------------------------- | ---------------------------------------------------------------------------------------------------------- |
| `/echo rangbot overlay` or `/echo 여름여울 오버레이` | Three simultaneous severities/icons; stack diagram under its own alert; independent 6/8/10-second expiries |
| Start without immediately finishing                  | Additional distant mechanic rows and a text-only row; viewport-dependent row count                         |
| Reset / source loss                                  | Both live surfaces clear; pending combat work is cancelled                                                 |
