# Settings data

Settings are versioned TOML. Version 9 keeps management UI, content display, and game-log language as separate fields, alongside sound, speech, overlay visibility and optional overlay position; `unknown` means that the log language has not been established. Supported management and content languages are currently `en` and `ko`. A log-language value is recorded without claiming that a parser for it exists. Versions 1 through 8 are migrated in memory and saved in the new form only after a preference changes.

| Decode result | Meaning                                              | Required caller behavior                                       |
| ------------- | ---------------------------------------------------- | -------------------------------------------------------------- |
| `missing`     | No settings file exists.                             | Defaults may be used.                                          |
| `loaded`      | A supported settings version passed validation.      | Use the validated or migrated values.                          |
| `invalid`     | The data is malformed or does not match its version. | Preserve the original text and report the failure.             |
| `unsupported` | The version is not understood.                       | Preserve the original text and report the unsupported version. |

For example:

```toml
version = 9
uiLanguage = "ko"
contentLanguage = "en"
logLanguage = "unknown"
speechEnabled = true
soundEnabled = true
overlayAlerts = true
overlayTimeline = true
overlayScale = 100
overlayStyle = "light"
timelineDensity = "comfortable"

[overlayPosition]
left = -1200
top = 45

[triggerOptions]
"summerford.testTriggerOutput" = "Hello"
```

`src/settings.ts` provides a pure codec. The experimental tab stores this TOML under `cactbot3.settings` in its WebView browser profile. A single storage operation writes a validated value; failures are reported in the tab. Invalid or unsupported data is never overwritten automatically, and preference changes remain in memory until the problem is resolved and the tab is reloaded. On restore, the host requires a 32×32 portion of the overlay to be visible in a current monitor's working area; unavailable positions are retained and reported. Game-log language is selected independently and defaults to unknown; changes apply to subsequent events without reconnecting. The storage location, persistence across ACT restarts, monitor behavior, and recovery workflow still require Windows verification.

Overlay timeline and alert visibility are independent. Hiding either section affects the game overlay; the ACT tab and audio continue to receive the live session.

The overlay timeline offers comfortable and compact vertical rows. Compact rows leave more room for alerts; the ACT tab's live timeline remains unchanged.

The light and dark overlay styles use the same vertical layout and content. The ACT tab previews the selected style, visibility, size and density with synthetic content. Earlier settings migrate to the original light style. This preview is not a substitute for checking readability over the game on Windows.

Overlay size can be set to 75%, 100%, 125%, or 150%. The host refuses a size if less than 32×32 pixels of the resulting window would be visible; the requested preference is retained and the error is shown. The frame is rendered at the selected size; embedded raster images can still look softer when enlarged. DPI and multi-monitor behavior require Windows verification.

Trigger options are bounded string values keyed by encounter-qualified IDs. The Summerford test option is editable in its ACT tab and defaults to `Unset Option` until edited. Values are applied to subsequent events without restarting the input session.
