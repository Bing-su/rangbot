// Load the ACT palette after the component defaults.
%%raw(`
import "./ui/styles.css";
import "./settings/act-theme.css";
`)

type liveContent = {
  id: string,
  zoneIds: array<string>,
  getI18n: unit => Runtime.i18n,
}
type encounterGetter = {
  get: unit => EncounterRegistry.encounter,
  enumerable: bool,
  configurable: bool,
}
@val @scope("Object")
external bindEncounter: (liveContent, @as("encounter") _, encounterGetter) => Runtime.contentEntry =
  "defineProperty"

@get external id: EncounterRegistry.registration => string = "id"
@get external zoneIds: EncounterRegistry.registration => array<string> = "zoneIds"
@get external catalogs: EncounterRegistry.registration => EncounterAssets.catalogs = "catalogs"
@get external encounter: EncounterRegistry.registration => EncounterRegistry.encounter = "encounter"

@module("#src/settings/LanguagePreferences.res.js") @scope("languagePreferences")
external fromBrowser: array<string> => string = "fromBrowser"
@val @scope("navigator") external languages: array<string> = "languages"

let liveContents = systemLanguage =>
  EncounterRegistry.registry->Array.map(entry =>
    bindEncounter(
      {
        id: id(entry),
        zoneIds: zoneIds(entry),
        getI18n: ContentRuntime.lazyI18n(systemLanguage, () => catalogs(entry)),
      },
      {get: () => encounter(entry), enumerable: true, configurable: true},
    )
  )

let mount = async () => {
  let target = switch ReactDOM.querySelector("#app") {
  | Some(target) => target
  | None => JsError.throwWithMessage("Application root not found")
  }
  let systemLanguage = fromBrowser(languages)
  let liveContents = liveContents(systemLanguage)
  let i18n = await AppI18n.createI18n(systemLanguage, None)
  // Let the browser handle pending layout and input before mounting the settings UI.
  await BrowserTask.yieldToBrowser()
  ReactDOM.Client.Root.render(
    ReactDOM.Client.createRoot(target),
    <App options={{i18n, liveContents}} />,
  )
}
let () = await mount()
