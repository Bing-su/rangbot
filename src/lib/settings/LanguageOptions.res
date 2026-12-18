type language = | @as("ko") Korean | @as("en") English
type schema = {options: array<language>}
@module("#src/settings/LanguagePreferences.res.js") @scope("languagePreferences")
external displayLanguage: schema = "displayLanguage"

let choices: array<SettingSelect.choice> = displayLanguage.options->Array.map(language => {
  let (value, label) = switch language {
  | Korean => ("ko", "한국어")
  | English => ("en", "English")
  }
  {SettingSelect.value, label, lang: value}
})
