let choices: array<SettingSelect.choice> = LanguagePreferences.displays->Array.map(language => {
  let (value, label) = switch language {
  | Korean => ("ko", "한국어")
  | English => ("en", "English")
  }
  {SettingSelect.value, label, lang: value}
})
