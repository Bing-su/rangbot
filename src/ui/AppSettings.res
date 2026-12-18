type displayNames
type displayOptions = {@as("type") kind: string}
type detection = {language: string}

let languageChoices = LanguageOptions.choices

@new @scope("Intl") external displayNames: (string, displayOptions) => displayNames = "DisplayNames"
@send external ofLocale: (displayNames, string) => option<string> = "of"
@send
external formatDetection: (LocalizedText.t, Nullable.t<unit>, string, detection) => string = "call"

let languageName = (locale, language) => {
  let code = switch language {
  | "cn" => "zh-Hans"
  | "tc" => "zh-Hant"
  | other => other
  }
  displayNames(locale, {kind: "language"})->ofLocale(code)
}

let detectedLanguage = (translate, locale, detected: option<LiveConnection.language>) =>
  switch detected->Option.flatMap(language => languageName(locale, (language :> string))) {
  | Some(language) =>
    formatDetection(translate, Nullable.null, "language.detected", {language: language})
  | None => LocalizedText.text(translate, "language.unspecified")
  }

@react.component
let make = (
  ~runtime: Runtime.t,
  ~translate: LocalizedText.t,
  ~uiLanguage: string,
  ~detected: option<LiveConnection.language>,
) => {
  let preferences = runtime.preferences
  let snapshot = preferences.state
  let text = key => LocalizedText.text(translate, key)
  let withDefault = (value, key) =>
    Array.concat([{SettingSelect.value, label: text(key)}], languageChoices)
  let changeUi = ValidatedChoice.change(LanguagePreferences.interfaceLanguage, uiLanguage =>
    preferences.savePreferences({uiLanguage: (uiLanguage :> string)})->ignore
  )
  let changeLog = ValidatedChoice.change(
    LanguagePreferences.logLanguage,
    preferences.selectLogLanguage,
  )
  <>
    <h2 className="mb-2 font-semibold"> {React.string(text("navigation.appSettings"))} </h2>
    <SettingSelect.Row
      id="ui-language"
      label={text("language.interface")}
      value={snapshot.uiLanguage}
      choices={withDefault("system", "language.system")}
      change=changeUi
    />
    <SettingSelect.Row
      id="log-language"
      label={text("language.gameLog")}
      value={(snapshot.logLanguage :> string)}
      choices={withDefault("followPlugin", "language.followPlugin")}
      change=changeLog
    />
    {snapshot.logLanguage == FollowPlugin
      ? <p role="status" className="mt-2 text-sm text-muted-foreground">
          {React.string(detectedLanguage(translate, uiLanguage, detected))}
        </p>
      : React.null}
    {snapshot.settingsApplyFailed
      ? <p role="alert" className="mt-2 text-sm">
          {React.string(text("combatSettings.applyFailed"))}
        </p>
      : React.null}
  </>
}
