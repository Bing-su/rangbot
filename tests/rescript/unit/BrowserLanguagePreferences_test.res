module Language = LanguagePreferences
let cases: array<(array<string>, Language.display)> = [
  (["ko-KR", "en-US"], Korean),
  (["EN-us", "ko"], English),
  (["fr-FR", "ko-KR"], Korean),
  (["ja-JP"], English),
  ([], English),
]
cases->Array.forEach(((locales, expected)) => {
  let title = `browser language preference picks ${EncounterDriver.text(
      expected,
    )} from ${EncounterDriver.json(locales)}`
  Vitest.verify(title, () => LogTest.equal(Language.fromBrowser(locales), expected))
})
