# Settings storage and format

This reference covers persisted settings and version handling. See the [settings UI](ui-settings.md) for configuration and [profile handling](windows-act-plugin.md#upgrades-settings-and-rollback) for backup and recovery.

## Format

Settings are versioned TOML stored under `rangbot.settings` in the plugin's WebView2 profile. The codec in [settings.ts](../src/settings/settings.ts) defines the current version, accepted fields, defaults and validation. Treat its decoded value as the source of truth; a hand-written partial document is not necessarily a valid settings file.

| Fields                                         | Meaning                                                       | Constraint source                                                                          |
| ---------------------------------------------- | ------------------------------------------------------------- | ------------------------------------------------------------------------------------------ |
| `version`                                      | Persisted schema version, not plugin or game version          | Settings codec                                                                             |
| `uiLanguage`, `contentLanguage`, `logLanguage` | Independent management, combat-content and game-log languages | Settings codec                                                                             |
| `alertOutput`                                  | Combat alert channels                                         | [Alert output schema](../src/settings/alert-output.ts)                                     |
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

The accepted `alertOutput` values are `textAndSound`, `sound`, `text` and `none`. If an existing version 12 profile omits the field, it defaults to `textAndSound` and its saved speech, effect and overlay preferences still apply.

## Decode and version handling

| Result        | Meaning                          | Required behavior                                 |
| ------------- | -------------------------------- | ------------------------------------------------- |
| `missing`     | No saved data                    | Use defaults                                      |
| `loaded`      | Supported data passed validation | Use the validated value                           |
| `invalid`     | Malformed or schema-invalid data | Preserve the original text and report the failure |
| `unsupported` | Unknown schema version           | Preserve the original text and report the version |

Only the current version is supported; older prerelease and newer versions are reported as unsupported. Invalid/unsupported data is not overwritten automatically; changes may remain only in memory until recovery and reload. Storage failures must stay visible to the user. Back up the profile before editing or replacing saved data.

The own trigger-option key `__proto__` is rejected instead of silently discarded; keys such as `constructor` remain valid. Geometry failures preserve saved positions and are reported separately for each surface. See [placement problems](ui-settings.md#placement-problems) for recovery.

## Changing the format

Change the versioned codec and its tests together. Preserve existing data and reject unsupported versions without rewriting them. Any future migration needs an explicit compatibility requirement. Update this field reference when semantics change. Put default values and numeric limits in their owning schemas so UI and validation continue to use the same definitions.
