# Settings storage and format

This reference covers persisted settings and version handling. See the [settings UI](ui-settings.md) for configuration and [profile handling](windows-act-plugin.md#upgrades-settings-and-rollback) for backup and recovery.

## Format

Settings are versioned TOML stored under `rangbot.settings` in the plugin's WebView2 profile. The codec in [SettingsCodec.res](../src/settings/SettingsCodec.res) defines the current version, accepted fields, defaults and validation. Treat its decoded value as the source of truth; a hand-written partial document is not necessarily a valid settings file.

The persisted version belongs to the settings schema. Coordinates are signed so that a window can sit on a monitor left of or above the primary display. Each surface has its own geometry and visibility preferences. Encounter strategies are stored as [encounter-qualified string values](../src/settings/ContentOptions.res).

For example, an existing decoded document may contain the following position table. This is an excerpt, not a complete settings file:

```toml
[overlayPosition]
left = -1200
top = 45
```

New settings use `uiLanguage = "system"` and `contentLanguage = "followUi"`. Explicit English and Korean choices stay fixed. Game-log language defaults to `logLanguage = "followPlugin"`. The only manual choices are `ko` and `en`. The previous version 12 default `unknown` is normalized to `followPlugin` on read. The live context uses `unknown` until the active source reports a locale. A saved or detected language does not establish regional packet support. Hiding a game overlay does not stop the ACT tab or combat audio from receiving live output.

A supported profile without `alertOutput` uses the [alert output default](../src/settings/AlertOutput.res) and retains its saved speech, effect and overlay preferences.

Version 12 profiles saved before timeline preferences were added load without migration. Missing timeline preferences use the [timeline defaults](../src/settings/TimelinePreferences.res). Invalid values still fail validation.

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

Change the versioned codec and its tests together. Preserve existing data and reject unsupported versions without rewriting them. Any future migration needs an explicit compatibility requirement. Document changes to persistence, recovery or profile compatibility here. Keep field lists, defaults and numeric limits in the codec and its schemas.
