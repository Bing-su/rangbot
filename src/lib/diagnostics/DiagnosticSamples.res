open DiagnosticEvidence

type dimension = SurfacePosition.size
type sizes = SurfacePosition.surfaces<dimension>
type input = {
  elapsedMs: float,
  kind: string,
  sequence: float,
  sourceId: string,
  imported?: bool,
  line?: string,
  zoneId?: string,
}

@get external id: EncounterRegistry.registration => string = "id"
@get external encounter: EncounterRegistry.registration => SessionFrame.encounter = "encounter"
@get external kind: SettingsStore.loadResult => string = "kind"
@get external rawSettings: SettingsStore.loadResult => string = "raw"
@get external value: SettingsStore.loadResult => SettingsStore.saved = "value"
@get external surfaceSizes: OverlayPreview.frame => sizes = "surfaceSizes"

let size = (dimensions: dimension): values =>
  dict{
    "width": number(dimensions.width),
    "height": number(dimensions.height),
  }

let sample = (testId, fixtureId, expected, measure) => {
  let start = now()
  let result: DiagnosticEvidence.result = {
    testId,
    fixtureId,
    expected: json(expected),
    mode: "sample",
    status: "failed",
    code: "SAMPLE_ERROR",
    durationMs: 0.0,
  }
  try {
    let actual = measure()
    let passed =
      expected
      ->Dict.toArray
      ->Array.every(((key, value)) =>
        actual->Dict.get(key)->Option.mapOr(false, observed => observed === value)
      )
    {
      ...result,
      actual: json(actual),
      code: passed ? "MATCH" : "SAMPLE_MISMATCH",
      status: passed ? "passed" : "failed",
      durationMs: elapsed(start),
    }
  } catch {
  | _ => // Exception text can contain private source data.
    {...result, durationMs: elapsed(start)}
  }
}

let timeline = () => {
  let registration = EncounterRegistry.registry->Array.find(entry => id(entry) == "summerford")
  let encounter = switch registration {
  | Some(entry) => encounter(entry)
  | None => JsError.throwWithMessage("Missing diagnostic encounter")
  }
  let sourceId = "diagnostic-summerford"
  let inputs = [
    {elapsedMs: 0.0, kind: "zoneSnapshot", sequence: 1.0, sourceId, zoneId: "86"},
    {
      elapsedMs: 0.0,
      imported: false,
      kind: "log",
      line: "[12:00:00.000] ChatLog 00:0038::rangbot start",
      sequence: 2.0,
      sourceId,
    },
    {elapsedMs: 1000.0, kind: "tick", sequence: 3.0, sourceId},
    {elapsedMs: 1100.0, kind: "sourceLost", sequence: 4.0, sourceId},
  ]
  let run = Replay.runOrdered(Replay.raw(encounter), sourceId, inputs, Some({logLanguage: "en"}))
  let alerted =
    run.frames
    ->Array.get(2)
    ->Option.mapOr(false, frame =>
      frame.state.session.alerts->Array.some(alert => alert.messageKey == "gatherAtCenter")
    )
  dict{
    "alerted": flag(alerted),
    "cleared": flag(run.current.session.cleared),
    "remainingAlerts": number(Float.fromInt(run.current.session.alerts->Array.length)),
  }
}

let sourceLoss = () =>
  sample(
    "overlay.timeline",
    "summerford.source-loss",
    dict{
      "alerted": flag(true),
      "cleared": flag(true),
      "remainingAlerts": number(0.0),
    },
    timeline,
  )

let roundTrip = () => {
  let baseline = SettingsStore.decode(None)
  if kind(baseline) != "missing" {
    JsError.throwWithMessage("Missing settings defaults")
  }
  let baseline = value(baseline)
  let stored = ref(Nullable.null)
  let save = SettingsStore.save(() => {
    {setItem: (_key, value) => stored := Nullable.make(value)}
  }, {...baseline, contentLanguage: "ko", logLanguage: "followPlugin", uiLanguage: "en"})
  let restored = SettingsStore.load(() => {{getItem: _ => stored.contents}})
  let denied = SettingsStore.save(() => JsError.throwWithMessage("Storage unavailable"), baseline)
  let legacyRaw = "version = 1\nuiLanguage = \"ko\""
  let legacy = SettingsStore.decode(Some(legacyRaw))
  let languages =
    kind(restored) == "loaded" && {
        let restored = value(restored)
        restored.uiLanguage == "en" &&
        restored.contentLanguage == "ko" &&
        restored.logLanguage == "followPlugin"
      }
  dict{
    "denied": flag(denied),
    "unsupportedPreserved": flag(kind(legacy) == "unsupported" && rawSettings(legacy) == legacyRaw),
    "languagesIndependent": flag(languages),
    "save": flag(save),
  }
}
let settings = () =>
  sample(
    "settings.round-trip",
    "settings.isolated",
    dict{
      "denied": flag(false),
      "languagesIndependent": flag(true),
      "unsupportedPreserved": flag(true),
      "save": flag(true),
    },
    roundTrip,
  )

let canvas: OverlayPreview.frame => promise<DiagnosticEvidence.result> = async frame => {
  let start = now()
  try {
    let rendered = OverlayCanvas.createCanvas()->OverlayCanvas.drawingCanvas
    let _ = await DrawOverlay.drawOverlay(rendered, frame, None, None)
    let result = sample(
      "overlay.canvas",
      "overlay.preview",
      size(surfaceSizes(frame).timeline),
      () =>
        dict{
          "height": number(OverlayCanvas.height(rendered)),
          "width": number(OverlayCanvas.width(rendered)),
        },
    )
    {...result, durationMs: elapsed(start)}
  } catch {
  | _ => {
      testId: "overlay.canvas",
      fixtureId: "overlay.preview",
      mode: "sample",
      code: "CANVAS_ERROR",
      status: "failed",
      durationMs: elapsed(start),
    }
  }
}
