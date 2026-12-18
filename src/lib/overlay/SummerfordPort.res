type options = OverlayModel.options

type catalogs = ContentCatalog.catalogs
type catalog = OverlayModel.catalog
type numberFormat = OverlayModel.numberFormat
type alert = OverlayModel.alert

@scope("Intl") @new external createNumberFormat: string => numberFormat = "NumberFormat"

let host = HostClient.hostClient
@val @scope("performance") external now: unit => float = "now"
let openPainter = PreviewPainter.openPainter

let owner = "summerford-demo"

let announce = (alerts, catalog, language, elapsedMs, speechEnabled, soundEnabled, failed) => {
  let remaining = (alert: alert) =>
    TrainingPlayback.alertRemaining(elapsedMs, alert.dueMs, alert.durationMs)
  let active = alerts->Array.filter(alert => remaining(alert) > 0.0)
  if speechEnabled {
    active->Array.forEach(alert =>
      alert.speechKey->Option.forEach(key => {
        let translated = OverlayModel.translateContent(
          catalog,
          key,
          {language, values: ?alert.values},
        )
        switch translated {
        | ContentRuntime.Translated({text, language}) =>
          Speech.speak(
            text,
            language,
            {
              owner: Some(owner),
              expiresAt: now() +. remaining(alert),
              onError: failed,
            },
          )
        | ContentRuntime.Missing(_) => failed()
        }
      })
    )
  }
  if soundEnabled {
    active
    ->Sound.selectAlert
    ->Option.forEach(selected =>
      Sound.play(selected.cue, failed, Some(owner))
      ->Promise.catch(_ => {
        failed()
        Promise.resolve()
      })
      ->ignore
    )
  }
}

let guidance = frame => {
  let phrases = []
  frame
  ->OverlayVisibility.visibleAlerts
  ->Array.forEach(alert => {
    let text = alert.OverlayFrame.text
    if alert.OverlayFrame.instruction->Option.isSome && !(phrases->Array.includes(text)) {
      phrases->Array.push(text)
    }
  })
  phrases->Array.join(" · ")
}

type presentation = {
  options: options,
  uiLanguage: string,
  contentLanguage: string,
  translate: LocalizedText.t,
  speechEnabled: bool,
  soundEnabled: bool,
  onFrame: option<OverlayPreview.frame> => unit,
  onReleaseFailed: unit => unit,
}

let create = (current: unit => presentation): SummerfordTraining.port => {
  let demo = ref(SummerfordDemo.create(SummerfordScenario.Automatic))
  let catalog = ref(None)
  {
    prepare: async () => {
      let prepared = await ContentRuntime.createI18n("en", demo.contents.registered.catalogs)
      catalog := Some(prepared)
    },
    resetDemo: scene => demo := SummerfordDemo.create(scene),
    project: (sample, shouldAnnounce, failed) => {
      switch catalog.contents {
      | None => JsError.throwWithMessage("Training catalog is unavailable")
      | Some(catalog) =>
        let settings = current()
        let result = demo.contents.advance(sample.elapsedMs)
        let projected = OverlayModel.create(
          Some(EncounterRouter.timelineProjection(result.state)),
          result.alerts,
          {
            uiLanguage: settings.uiLanguage,
            contentLanguage: settings.contentLanguage,
            translate: settings.translate,
            numbers: createNumberFormat(settings.uiLanguage),
            contentFor: _ => catalog,
          },
          settings.options,
        )
        if shouldAnnounce {
          announce(
            result.announcements,
            catalog,
            settings.contentLanguage,
            sample.elapsedMs,
            settings.speechEnabled,
            settings.soundEnabled,
            failed,
          )
        }
        OverlayPreview.withPlayback(
          projected.frame,
          "training:" ++ Int.toString(sample.runId) ++ ":",
          {
            sampledAtMs: sample.sampledAtMs,
            positionMs: sample.elapsedMs,
            playing: sample.playing,
          },
        )
      }
    },
    onFrame: frame => current().onFrame(frame),
    listenPreview: receive => host.listenSurfacePreview((_, ok) => receive(ok)),
    canPost: () => host.canPost(),
    acquirePreview: () => {
      let timeline = host.previewSurface(TimelinePosition)
      let alerts = host.previewSurface(AlertsPosition)
      timeline && alerts
    },
    releasePreview: () => {
      let timeline = host.clearOverlays(Some(TimelinePosition))
      let alerts = host.clearOverlays(Some(AlertsPosition))
      timeline == Some(true) && alerts == Some(true)
    },
    onReleaseFailed: () => current().onReleaseFailed(),
    cancelAudio: () => {
      Speech.cancel()
      Sound.cancel()
    },
    cancelOwnedAudio: () => {
      Speech.cancelOwner(owner)
      Sound.cancelOwner(owner)
    },
    diagramGuidance: guidance,
    width: OverlayPreview.width,
    openPainter,
  }
}
