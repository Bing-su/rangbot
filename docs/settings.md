# Settings storage and format

This reference owns persisted settings and migration behavior. Use [settings UI](ui-settings.md) and [overlay controls](overlay-controls.md) for normal configuration, or [profile handling](windows-act-plugin.md#upgrades-settings-and-rollback) for backup and recovery.

## Format

Settings are versioned TOML stored under `rangbot.settings` in the plugin's WebView2 profile. The codec in [settings.ts](../src/settings/settings.ts) defines the current version, accepted fields, defaults and supported migrations. Treat its decoded value as the source of truth; a hand-written partial document is not necessarily a valid settings file.

| Fields                                         | Meaning                                                       | Constraint source                                                                          |
| ---------------------------------------------- | ------------------------------------------------------------- | ------------------------------------------------------------------------------------------ |
| `version`                                      | Persisted schema version, not plugin or game version          | Settings codec                                                                             |
| `uiLanguage`, `contentLanguage`, `logLanguage` | Independent management, combat-content and game-log languages | Settings codec                                                                             |
| `speechEnabled`, `soundEnabled`                | Independent audio preferences                                 | Settings codec                                                                             |
| `overlayTimeline`, `overlayAlerts`             | Independent live surface visibility                           | Settings codec                                                                             |
| `overlayPosition`, `alertsPosition`            | Signed screen coordinates for each surface                    | Settings codec; negative coordinates support monitors left of or above the primary display |
| `surfaceSizes`                                 | Independent physical width and height                         | [Surface size schema](../src/lib/overlay/surface-size.ts)                                  |
| `overlayScale`                                 | Text/icon scale within the window                             | [Scale schema](../src/lib/overlay/overlay-scale.ts)                                        |
| `surfaceOpacity`                               | Per-surface background/content percentages                    | [Opacity schema](../src/lib/overlay/surface-opacity.ts)                                    |
| `overlayStyle`, `timelineDensity`              | Presentation choices                                          | [Presentation](../src/lib/overlay/overlay-presentation.ts) and settings codec              |
| `triggerOptions`                               | Encounter-qualified string preferences                        | [Trigger-option schema](../src/settings/trigger-options.ts)                                |

For example, an existing decoded document may contain the following position table. This is an excerpt, not a complete settings file:

```toml
[overlayPosition]
left = -1200
top = 45
```

Unknown game-log language remains `unknown`; a saved language does not establish parser or regional support. Hiding a game overlay does not stop the ACT tab or combat audio from receiving live output.

## Decode and migration

| Result        | Meaning                          | Required behavior                                 |
| ------------- | -------------------------------- | ------------------------------------------------- |
| `missing`     | No saved data                    | Use defaults                                      |
| `loaded`      | Supported data passed validation | Use the validated or migrated value               |
| `invalid`     | Malformed or schema-invalid data | Preserve the original text and report the failure |
| `unsupported` | Unknown schema version           | Preserve the original text and report the version |

Supported older versions migrate in memory. Saving a later preference change writes the current form. Invalid/unsupported data is not overwritten automatically; changes may remain only in memory until recovery and reload. Storage failures must stay visible to the user. Back up the profile before editing or replacing saved data.

The own trigger-option key `__proto__` is rejected instead of silently discarded; keys such as `constructor` remain valid. Geometry failures preserve saved positions and are reported separately for each surface. Positioning recovery is covered by [overlay controls](overlay-controls.md#placement-problems).

## Changing the format

Change the versioned codec, migration path and migration tests together. Preserve preferences absent an explicit replacement contract, and reject unknown newer versions without rewriting them. Update this field reference when semantics change. Put default values and numeric limits in their owning schemas so UI, migration and validation continue to use the same definitions.
