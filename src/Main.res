// Load the ACT palette after the component defaults.
%%raw(`
import "./ui/styles.css";
import "./settings/act-theme.css";
`)

let liveContents = systemLanguage =>
  EncounterRegistry.registry->Array.map((entry): Runtime.contentEntry => {
    route: EncounterRegistry.route(entry),
    getI18n: ContentRuntime.lazyI18n(systemLanguage, () => entry.catalogs),
  })

let mount = async () => {
  let target = switch ReactDOM.querySelector("#app") {
  | Some(target) => target
  | None => JsError.throwWithMessage("Application root not found")
  }
  let systemLanguage = LanguagePreferences.browserLanguage()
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
