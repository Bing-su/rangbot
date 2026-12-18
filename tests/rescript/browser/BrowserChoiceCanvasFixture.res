module Browser = BrowserFixture
module Router = EncounterRouter
module Model = OverlayModel
type dimensions = {width: float, height: float}
type surfaces = {timeline: dimensions, alerts: dimensions}
type timestamp = {renderAtMs: float}
external raw: 'value => unknown = "%identity"
external sizes: surfaces => Model.sizes = "%identity"
external opacity: SurfacePosition.surfaces<SurfaceOptions.opacity> => Model.opacity = "%identity"
@new @scope("Intl") external numbers: string => Model.numberFormat = "NumberFormat"
@send external translateFor: (I18nextRuntime.instance, string) => LocalizedText.t = "getFixedT"
@val @scope("JSON") external stringify: 'value => string = "stringify"
@val @scope("Object")
external timestamp: (dict<unit>, OverlayPreview.frame, timestamp) => OverlayPreview.frame = "assign"
@get external dataset: Dom.element => dict<string> = "dataset"

let query = Browser.query()
let width = Browser.get(query, "width")->Option.flatMap(Float.fromString)->Option.getOr(320.0)
let encounter =
  EncounterRegistry.registry->Array.find(entry => entry.id == "dt-raid-r12s")->Option.getOrThrow
let sourceId = "r12s-canvas"
let initial = Router.create(
  [{id: encounter.id, zoneIds: encounter.zoneIds, encounter: raw(encounter.encounter)}],
  sourceId,
  None,
)
let entered = RoutedSession.step(
  initial,
  raw({
    "kind": "zoneSnapshot",
    "sourceId": sourceId,
    "sequence": 1,
    "elapsedMs": 0,
    "zoneId": "52F",
  }),
).state
let combat = (state, sequence, active) =>
  RoutedSession.step(
    state,
    raw({
      "kind": "overlayEvent",
      "sourceId": sourceId,
      "sequence": sequence,
      "elapsedMs": 0,
      "imported": false,
      "payload": stringify({"type": "InCombat", "inACTCombat": active, "inGameCombat": active}),
    }),
  ).state
let started = combat(combat(entered, 2, false), 3, true)
let state = RoutedSession.step(
  started,
  raw({"kind": "tick", "sourceId": sourceId, "sequence": 4, "elapsedMs": 340000}),
).state
let state = if Browser.has(query, "selected") {
  RoutedSession.step(
    state,
    raw({
      "kind": "log",
      "sourceId": sourceId,
      "sequence": 5,
      "elapsedMs": 342600,
      "imported": false,
      "line": "[12:00:00.000] ActionEffect 15:40000001:Lindwurm:B4CB:Serpentine Scourge:40000001:Lindwurm:722003:858E0000:1B:B4CB8000:0:0:0:0:0:0:0:0:0:0:0:0:44:44:0:10000:::253.56:-214.08:105.98:-2.43:206712:206712:10000:10000:::245.39:-238.26:111.49:0.42:002118CF:0:1:00::01:B4CB:B4CB:0.600:8D5A",
    }),
  ).state
} else {
  state
}
let (ui, catalog) = await Promise.all2((
  AppI18n.createI18n("en", None),
  ContentRuntime.createI18n("en", encounter.catalogs),
))
let locale: Model.locale = {
  uiLanguage: "en",
  contentLanguage: "en",
  translate: translateFor(ui, "en"),
  numbers: numbers("en"),
  contentFor: _ => catalog,
}
let options: Model.options = {
  overlayTimeline: true,
  overlayAlerts: false,
  alertDurationMs: 4000.0,
  scale: 100.0,
  style: "dark",
  timelineDensity: "comfortable",
  surfaceSizes: sizes({timeline: {width, height: 440.0}, alerts: {width: 320.0, height: 440.0}}),
  surfaceOpacity: opacity(SurfaceOptions.surfaceOpacity.defaults),
}
let frame = Model.create(Some(Router.timelineProjection(state)), [], locale, options).frame
let canvas = Browser.element("canvas", "Missing canvas")
let () = {
  let _ = await DrawOverlay.drawOverlay(
    canvas->OverlayPreview.asCanvas->OverlayCanvas.previewCanvas->OverlayCanvas.drawingCanvas,
    timestamp(Dict.make(), frame, {renderAtMs: 0.0}),
    None,
    None,
  )
  dataset(canvas)->Dict.set("ready", "true")
}
