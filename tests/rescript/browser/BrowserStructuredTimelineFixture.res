%%raw(`import "#src/ui/styles.css";`)
module Browser = BrowserFixture
@module("$project/tests/fixtures/ambiguous-timeline.kdl?raw") external ambiguous: string = "default"
@module("$project/tests/fixtures/status-timeline.kdl?raw") external statuses: string = "default"

let query = Browser.query()
let fixture = StructuredEncounterFixture.fixture
let alternate = Browser.get(query, "alternate") == Some("true")
let openingOnly =
  fixture.encounter.timelineTriggers->Array.filter(trigger =>
    trigger.entryId == "opening/main/opening"
  )
let live = if Browser.has(query, "status") {
  {
    ...fixture.encounter,
    timeline: statuses,
    timelineTriggers: openingOnly->Array.map(trigger => {...trigger, entryId: "opening"}),
  }
} else if Browser.has(query, "ambiguous") {
  {...fixture.encounter, timeline: ambiguous, timelineTriggers: openingOnly}
} else {
  fixture.encounter
}
let live = if Browser.has(query, "branch") || alternate {
  {
    ...live,
    timelineTriggers: live.timelineTriggers->Array.concat([
      {
        entryId: "opening/main/order/left/left",
        beforeMs: 0.0,
        outputId: "branch-notice",
        messageKey: "branchNotice",
        speechKey: "branchNotice",
      },
    ]),
  }
} else {
  live
}
let addNotice = (catalog: ContentCatalog.catalog, text) => {
  let messages = catalog.messages->Dict.copy
  messages->Dict.set("branchNotice", ContentCatalog.Text(text))
  {...catalog, messages}
}
let catalogs = ContentCatalog.readCatalogs(fixture.catalogs)
let getI18n = ContentRuntime.lazyI18n("en", () => {
  {
    en: addNotice(catalogs.en, "Branch scope active"),
    ko: addNotice(catalogs.ko, "분기 범위 활성"),
  }
})
let live = BrowserAppFixture.encounter(live)
let entry = (id, encounter): Runtime.contentEntry => {
  route: EncounterRegistry.lazyRoute(id, None, () => encounter),
  getI18n,
}
let entries = if alternate {
  [entry("primary", BrowserAppFixture.encounter({"zoneId": "124"})), entry("alternate", live)]
} else {
  [entry("primary", live)]
}
let () = await BrowserAppFixture.mount(entries)
