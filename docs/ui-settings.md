# ACT settings UI

| Area        | Responsibility                                                                      |
| ----------- | ----------------------------------------------------------------------------------- |
| Common      | Interface language; shared settings for future products                             |
| Encounter   | Overlay, combat audio, encounter language and game-log language                     |
| Diagnostics | Connection evidence, full tests, selectable/copyable plugin logs and packet capture |
| Info        | Host and plugin versions                                                            |

ACT settings always use the light palette. The legacy `rangbot.act.theme` entry is ignored and left intact. Game overlay themes are independent and existing saved light/dark selections remain valid.

## Interaction rules

| Control               | Behavior                                                                                                        |
| --------------------- | --------------------------------------------------------------------------------------------------------------- |
| Familiar icon actions | Accessible name and native tooltip; use text when the action needs explanation                                  |
| Log copy              | JSON of the filtered entries, including details even when collapsed; recent alerts have a separate copy action  |
| Packet capture        | Group totals update in fixed-width columns; variant counts open in a popover so rows and controls stay in place |
| Overlay positioning   | Move/finish share one button size and style; cancel reserves its place and restores the original host position  |
| Temporary logo        | `src/assets/rangbot.svg`; replace this asset when final branding is ready                                       |

## Adding an overlay theme

1. Add its ID to `presentation.style` in `src/lib/overlay/overlay-presentation.ts` and provide a palette in the same file. The settings picker uses the schema options automatically.
2. Define background, foreground, muted, border, row, progress, alert background and severity colors. For example, `severity.alert` controls warning text and its icon. The area outside drawn content stays transparent.
3. Add `app.overlayStyle<ID>` to both TOML UI catalogs and the catalog schema in `src/i18n.ts`.
4. Check preview and live output together, including persistence, readable text and transparent pixels.
