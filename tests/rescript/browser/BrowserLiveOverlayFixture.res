module Browser = BrowserFixture
module Base = WireEncounterFixture
@module("$project/tests/fixtures/synthetic-example/en.toml?raw")
external english: string = "default"
@module("$project/tests/fixtures/synthetic-example/ko.toml?raw") external korean: string = "default"

type alert = {
  messageKey: string,
  instruction?: Instruction.scene,
  durationMs?: float,
  countdownMs?: float,
  icon?: string,
}
type rule = {
  id: string,
  on: Base.selector,
  scope: Base.scope,
  delayMs?: float,
  alert: alert,
}
type encounter = {zoneId: string, timeline: string, encounterLogRules: array<rule>}
type lazyEntry = {id: string, getI18n: unit => Runtime.i18n}
type encounterGetter = {
  get: unit => EncounterRegistry.encounter,
  enumerable: bool,
  configurable: bool,
}
@val @scope("Object")
external bindEncounter: (lazyEntry, @as("encounter") _, encounterGetter) => Runtime.contentEntry =
  "defineProperty"

let query = Browser.query()
let scene = SceneFixture.scene
let movement = (alert): rule => {
  id: Base.movement.id,
  on: Base.movement.on,
  scope: Base.movement.scope,
  delayMs: Base.movement.delayMs,
  alert,
}
let sceneAlert = {messageKey: "sceneDescription", instruction: scene}
let base: encounter = {
  zoneId: Base.example.zoneId,
  timeline: Base.example.timeline,
  encounterLogRules: [movement(sceneAlert)],
}
let crowdedTimeline = () => {
  // Distinct IDs let the density fixture show six simultaneous rows.
  let rows =
    [0, 1, 2, 3, 4, 5]
    ->Array.map(index =>
      `event "incoming${Int.toString(index + 1)}" ${Int.toString(
          10 + index,
        )} name="Incoming attack"`
    )
    ->Array.join("\n")
  `timeline 2 "Crowded example" {
    start "StartsUsing" id="ABCD"
    ${rows}
  }`
}
let primary = if Browser.has(query, "crowded") {
  BrowserAppFixture.encounter({...base, timeline: crowdedTimeline()})
} else if Browser.has(query, "transient") {
  // A long-lived alert stays visible while a short-lived icon decodes during resizing.
  let active = movement({...sceneAlert, durationMs: 10000.0})
  let temporary: rule = {
    id: "temporary",
    scope: Encounter,
    on: {eventKind: StartsUsing, match: {abilityId: "ABCE"}},
    alert: {messageKey: "moveLeft", icon: "mechanic.move", durationMs: 500.0},
  }
  BrowserAppFixture.encounter({...base, encounterLogRules: [active, temporary]})
} else if Browser.has(query, "dynamic") {
  BrowserAppFixture.encounter(DynamicInstructionFixture.dynamic)
} else if Browser.has(query, "countdown") {
  let cue = movement({messageKey: "moveLeft", durationMs: 8000.0, countdownMs: 5100.0})
  BrowserAppFixture.encounter({...base, encounterLogRules: [cue]})
} else {
  BrowserAppFixture.encounter(base)
}
let extend = (catalog: ContentCatalog.catalog, messages) => {
  let localized = Dict.copy(catalog.messages)
  messages->Array.forEach(((key, text)) => localized->Dict.set(key, ContentCatalog.Text(text)))
  {...catalog, messages: localized}
}
let catalogs = ContentCatalog.readCatalogs({en: english, ko: korean})
let liveCatalogs: ContentCatalog.catalogs = {
  en: extend(
    catalogs.en,
    [
      ("sceneDescription", "Center circle; triangle left, image right"),
      ("directionUnknown", "Direction unknown"),
      ("moveLeft", "Move left"),
      ("moveRight", "Move right"),
    ],
  ),
  ko: extend(
    catalogs.ko,
    [
      ("sceneDescription", "중앙 원, 왼쪽 삼각형, 오른쪽 이미지"),
      ("directionUnknown", "방향 알 수 없음"),
      ("moveLeft", "왼쪽으로"),
      ("moveRight", "오른쪽으로"),
    ],
  ),
}
let entry = bindEncounter(
  {id: "primary", getI18n: ContentRuntime.lazyI18n("en", () => liveCatalogs)},
  {
    get: () => {
      if Browser.has(Browser.query(), "invalid-content") {
        JsError.throwWithMessage("Encounter trigger IDs must be nonempty and unique")
      }
      primary
    },
    enumerable: true,
    configurable: true,
  },
)
let entries = if Browser.has(query, "multiple") {
  [
    entry,
    {
      Runtime.id: "field-watcher",
      encounter: BrowserAppFixture.encounter({
        "zoneId": "123",
        "resetOn": [{"eventKind": "gameLog", "match": {"code": "0038", "text": "clearSecondary"}}],
        "encounterLogRules": [
          {
            "id": "field-alert",
            "scope": "encounter",
            "on": {"eventKind": "StartsUsing", "match": {"abilityId": "ABCD"}},
            "alert": {"messageKey": "sceneDescription"},
          },
        ],
      }),
      getI18n: ContentRuntime.lazyI18n("en", () =>
        ContentCatalog.readCatalogs({
          en: "[messages]\nsceneDescription=\"Field watcher: stay clear\"",
          ko: "[messages]\nsceneDescription=\"필드 관측: 떨어지기\"",
        })
      ),
    },
  ]
} else {
  [entry]
}
let () = await BrowserAppFixture.mount(entries)
