external encounter: 'value => EncounterRegistry.encounter = "%identity"
let mount = async liveContents => {
  let i18n = await AppI18n.createI18n("en", None)
  BrowserFixture.mount(<App options={{i18n, liveContents}} />)
}
