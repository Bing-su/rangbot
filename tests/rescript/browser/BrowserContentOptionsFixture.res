// Render the unrelated fixtures with the same settings styling as the application.
%%raw(`import "#src/ui/styles.css";`)
module Browser = BrowserFixture
@send
external addResources: (I18nextRuntime.instance, string, string, dict<string>) => unit =
  "addResourceBundle"
@send external translateFor: (I18nextRuntime.instance, string) => LocalizedText.t = "getFixedT"
@module("lucide") external chevron: ShellIcon.icon = "ChevronRight"
@module("lucide") external crosshair: ShellIcon.icon = "Crosshair"
@module("lucide") external list: ShellIcon.icon = "List"
@module("lucide") external search: ShellIcon.icon = "Search"
@module("lucide") external clear: ShellIcon.icon = "X"
external settings: EncounterSettings.definition => unknown = "%identity"
let registrations = ["first", "second"]->Array.map(id => {
  let catalog = `[settings]
title="${id}"
strategy="Strategy"
long="Choose the direction used by your group. This deliberately long description tests wrapping without changing the renderer or controller."
north="North"
south="South"
west="West"
unavailable="Not available in this content."
enabled="Enable reminder"`
  let definition: EncounterSettings.definition = {
    titleKey: "title",
    groups: [{id: "ungrouped", labelKey: "title"}],
    options: [
      Select({
        id: "strategy",
        groupId: "ungrouped",
        labelKey: "strategy",
        descriptionKey: "long",
        defaultValue: "south",
        choices: [
          {value: "north", labelKey: "north"},
          {value: "south", labelKey: "south"},
          {value: "west", labelKey: "west", unavailableReasonKey: "unavailable"},
        ],
      }),
      Toggle({id: "enabled", labelKey: "enabled", defaultValue: true}),
    ],
  }
  EncounterCompiler.compileEncounter(
    {id, zoneId: One("123"), settings: settings(definition)},
    None,
    {en: catalog, ko: catalog},
  )
})

let i18n = await AppI18n.createI18n("en", None)
registrations->Array.forEach(entry =>
  addResources(i18n, "en", "content:" ++ entry.id, entry.catalogs.en.settings)
)
let preferences = SettingsController.create({
  diagnostic: _ => (),
  hasHost: () => false,
  hasInput: () => false,
  setContext: _ => (),
})
preferences.load()
let translate = translateFor(i18n, "en")
let icons: EncounterStrategies.icons = {
  chevron: ShellIcon.shellIcon(chevron),
  current: ShellIcon.shellIcon(crosshair),
  list: ShellIcon.shellIcon(list),
  search: ShellIcon.shellIcon(search),
  clear: ShellIcon.shellIcon(clear),
}
module Fixture = {
  @react.component
  let make = () => {
    let state = React.useSyncExternalStore(
      ~subscribe=preferences.subscribe,
      ~getSnapshot=preferences.getSnapshot,
    )
    <EncounterStrategies
      state={(state :> EncounterStrategies.state)}
      currentEncounterId={None}
      change={(id, option, value) => preferences.selectContentOption(id, option, value)->ignore}
      text={key => LocalizedText.text(translate, key)}
      translate
      registrations={registrations->Array.map((entry): EncounterRegistry.registration => {
        id: entry.id,
        zoneIds: entry.zoneIds,
        settings: ?entry.settings,
        catalogs: entry.catalogs,
        encounter: entry.encounter,
        navigationPath: [],
      })}
      icons
    />
  }
}
Browser.mount(<Fixture />)
