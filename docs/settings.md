# Settings data

Settings are versioned TOML. Version 1 keeps management UI, content display, and game-log language as separate fields; `unknown` means that the log language has not been established. Supported management and content languages are currently `en` and `ko`. A log-language value is recorded without claiming that a parser for it exists.

| Decode result | Meaning                                            | Required caller behavior                                       |
| ------------- | -------------------------------------------------- | -------------------------------------------------------------- |
| `missing`     | No settings file exists.                           | Defaults may be used.                                          |
| `loaded`      | Version 1 settings passed validation.              | Use the validated values.                                      |
| `invalid`     | The file is malformed or does not match version 1. | Preserve the original text and report the failure.             |
| `unsupported` | The version is not understood.                     | Preserve the original text and report the unsupported version. |

For example:

```toml
version = 1
uiLanguage = "ko"
contentLanguage = "en"
logLanguage = "unknown"
```

`src/settings.ts` provides a pure codec. It performs no file I/O and never overwrites a file. Actual storage, atomic writes, recovery controls, migration, and ACT integration remain to be implemented and verified on the chosen host.
