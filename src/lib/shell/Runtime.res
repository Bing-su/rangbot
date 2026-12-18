type i18n = LiveOutput.i18n

type contentEntry = {route: EncounterRouter.route, getI18n: unit => i18n}
type options = {i18n: i18n, liveContents: array<contentEntry>}

type appState = {
  systemLanguage: string,
  primaryTab: string,
  encounterTab: string,
  diagnosticEntries: array<DiagnosticLog.appEntry>,
  focusRequest: int,
  trainingFrame: option<OverlayPreview.frame>,
}
type appPatch = {
  primaryTab?: string,
  encounterTab?: string,
  diagnosticEntries?: array<DiagnosticLog.appEntry>,
  focusRequest?: int,
}
type store = ControllerStore.t<appState, appPatch>

type locale = {uiLanguage: string, contentLanguage: string, translate: LocalizedText.t}
type connection = LiveConnection.t
type appearance = SettingsController.appearance
type preferences = SettingsController.controller
type output = LiveOutput.controller
external hostSize: SurfacePosition.size => HostClient.size = "%identity"

type t = {
  connection: connection,
  preferences: preferences,
  output: output,
  diagnosticModel: DiagnosticController.t,
  getSnapshot: unit => appState,
  subscribe: (unit => unit) => unit => unit,
  start: unit => unit => unit,
  locale: unit => locale,
  contentFor: option<string> => i18n,
  selectPage: string => unit,
  selectEncounterTab: string => unit,
  openConnectionDiagnostics: unit => unit,
  presentTraining: option<OverlayPreview.frame> => unit,
  diagnosticFrame: unit => OverlayPreview.frame,
  settingsPreviewFrame: unit => OverlayPreview.frame,
  measureTimeline: TimelineDelivery.signal => promise<option<TimelineDelivery.delivery>>,
  updateSurfaces: LiveSurfaceController.input => unit,
}

@get external appLanguage: i18n => string = "language"
@send external getFixedT: (i18n, string) => LocalizedText.t = "getFixedT"
external text: LocalizedText.t => string => string = "%identity"
@val @scope("Date") external now: unit => float = "now"
@val @scope("window") external listen: (string, unit => unit) => unit = "addEventListener"
@val @scope("window") external unlisten: (string, unit => unit) => unit = "removeEventListener"

let viewingOverlay = (state: appState) =>
  state.primaryTab == "encounter" && state.encounterTab == "overlay"

let create = ({i18n, liveContents}: options): t => {
  let initial: appState = {
    systemLanguage: appLanguage(i18n),
    primaryTab: "encounter",
    encounterTab: "overlay",
    diagnosticEntries: [],
    focusRequest: 0,
    trainingFrame: None,
  }
  let store: store = ControllerStore.create(initial)
  let liveSurfaces: ref<option<LiveSurfaceController.controller>> = ref(None)
  let logDiagnostic = (kind, detail) =>
    store.patch({
      diagnosticEntries: DiagnosticRecord.append(
        store.getSnapshot().diagnosticEntries,
        kind,
        now(),
        detail,
      ),
    })
  let connection = LiveConnection.createLiveConnection()
  let preferences = SettingsController.create({
    diagnostic: kind => logDiagnostic(kind, None),
    detectedLogLanguage: () => connection.detectedLogLanguage,
    hasHost: () => connection.canControlOverlays,
    hasInput: () => connection.state->Option.isSome,
    setContext: connection.setContext,
  })
  let translators = Map.make()
  let translatorFor = language =>
    switch translators->Map.get(language) {
    | Some(translate) => translate
    | None =>
      let translate = getFixedT(i18n, language)
      translators->Map.set(language, translate)
      translate
    }
  let locale = () => {
    let {uiLanguage, contentLanguage} = preferences.getSnapshot()
    let uiLanguage = uiLanguage == "system" ? store.getSnapshot().systemLanguage : uiLanguage
    {
      uiLanguage,
      contentLanguage: contentLanguage == "followUi" ? uiLanguage : contentLanguage,
      translate: translatorFor(uiLanguage),
    }
  }
  let catalogs = liveContents->Array.map(entry => (entry.route.id, entry.getI18n))->Map.fromArray
  let findContent = id => id->Option.flatMap(id => catalogs->Map.get(id))
  let contentFor = id =>
    switch findContent(id) {
    | Some(getI18n) => getI18n()
    | None =>
      let selectedId = connection.state->Option.flatMap(state => state.selectedId)
      findContent(selectedId)
      ->Option.orElse(liveContents->Array.get(0)->Option.map(entry => entry.getI18n))
      ->Option.mapOr(i18n, getI18n => getI18n())
    }
  let output = LiveOutput.create({
    preferences,
    contentFor,
    contentLanguage: () => locale().contentLanguage,
    demoFrame: () => {
      let state = store.getSnapshot()
      viewingOverlay(state) ? state.trainingFrame : None
    },
    diagnostic: logDiagnostic,
  })
  let previewFrame = (timeline, alerts) => {
    let {uiLanguage, translate} = locale()
    DiagnosticPreview.sample(
      preferences.appearance,
      text(translate)("overlay.timelineLabel"),
      uiLanguage,
      text(translate)("overlay.alerts"),
      Diagrams.grid3x3({column: 1, row: 1, north: Instruction.Top}),
      timeline,
      alerts,
    )
  }
  let diagnosticFrame = () => previewFrame(true, true)
  let settingsPreviewFrame = () => {
    let {overlayTimeline, overlayAlerts} = preferences.visibility
    {...previewFrame(overlayTimeline, overlayAlerts), timelineVisible: overlayTimeline}
  }
  let runPreview = async (kind: DiagnosticChecks.preview, report: DiagnosticController.report) =>
    try {
      switch kind {
      | DiagnosticChecks.Overlay =>
        let status = switch liveSurfaces.contents {
        | Some(surfaces) => Some(await surfaces.previewDiagnostic(diagnosticFrame()))
        | None => None
        }
        switch status {
        | Some(Displayed) => report(DiagnosticController.Manual, "NATIVE_PREVIEW_SHOWN")
        | Some(SurfaceStream.Failed) =>
          report(DiagnosticController.Failed, "OVERLAY_PREVIEW_FAILED")
        | None | Some(SurfaceStream.Unavailable) =>
          report(DiagnosticController.Unavailable, "OVERLAY_PREVIEW_UNAVAILABLE")
        }
      | DiagnosticChecks.Speech if Speech.canPreview() =>
        report(DiagnosticController.Manual, "SPEECH_REQUESTED")
        let {uiLanguage, translate} = locale()
        Speech.speak(
          text(translate)("overlay.alerts"),
          uiLanguage,
          {
            onError: () => report(DiagnosticController.Failed, "SPEECH_ERROR"),
            owner: None,
          },
        )
      | DiagnosticChecks.Sound if Sound.canPreview() =>
        report(DiagnosticController.Manual, "SOUND_REQUESTED")
        await Sound.play(Sound.Info, () => report(DiagnosticController.Failed, "SOUND_ERROR"), None)
      | _ => report(DiagnosticController.Unavailable, "AUDIO_PREVIEW_UNAVAILABLE")
      }
    } catch {
    | _ => report(DiagnosticController.Failed, "PREVIEW_ERROR")
    }
  let diagnosticModel = DiagnosticController.create({
    timelineSize: () => Some(hostSize(preferences.getSnapshot().surfaceSizes.timeline)),
    observations: () => connection.observed,
    frame: diagnosticFrame,
    preview: runPreview,
  })
  let selectPage = page => {
    let state = store.getSnapshot()
    if page != state.primaryTab && viewingOverlay(state) {
      preferences.leaveOverlay()
    }
    store.patch({primaryTab: page})
  }
  let openConnectionDiagnostics = () => {
    diagnosticModel.selectTab("test")
    store.batch(() => {
      store.patch({focusRequest: store.getSnapshot().focusRequest + 1})
      selectPage("diagnostics")
    })
  }
  let presentTraining = trainingFrame => {
    if trainingFrame->Option.isSome && store.getSnapshot().trainingFrame->Option.isNone {
      preferences.stopSurfacePreview()
    }
    store.update(state => {...state, trainingFrame})
  }
  let clearLiveOutput = () => {
    output.clearAlerts()
    output.cancelLiveAudio()
  }
  let observeTransition = (next: LiveConnection.frame, event: LiveConnection.input) => {
    let session = next.state.session
    store.patch({
      diagnosticEntries: DiagnosticRecord.appendExecution(
        store.getSnapshot().diagnosticEntries,
        session,
        now(),
        Some(diagnosticModel.state.recordExecution),
      ),
    })

    // Record the receipt before the next observation can clear its transient issues.
    if (
      WorldState.queries(session.world, event.elapsedMs, None).jobDiagnostics()->Array.some(issue =>
        issue.sequence == event.sequence
      )
    ) {
      logDiagnostic(DiagnosticRecord.InputError, None)
    }
    if session.cleared {
      clearLiveOutput()
    }
    if next.outcome == Discontinuity || event.kind == "sourceLost" {
      logDiagnostic(DiagnosticRecord.InputLost, None)
    }
    let timeline = next.state.timelineDiagnostics
    if timeline->Array.some(item => item.kind == TimelineState.Unresolved) {
      logDiagnostic(DiagnosticRecord.TimelineUnresolved, None)
    }
    if timeline->Array.some(item => item.kind == TimelineState.SkippedCue) {
      logDiagnostic(DiagnosticRecord.TimelineSkipped, None)
    }
    if (
      timeline->Array.some(item =>
        item.kind == TimelineState.Violation ||
          (item.kind == TimelineState.Ambiguous && item.id != "sync")
      )
    ) {
      logDiagnostic(DiagnosticRecord.TimelineError, None)
    }
  }
  let start = () => {
    preferences.load()
    let refreshLanguage = () => {
      let systemLanguage = LanguagePreferences.browserLanguage()
      store.update(state => {...state, systemLanguage})
    }
    listen("languagechange", refreshLanguage)
    let surfaces = LiveSurfaceController.createLiveSurfaceController(preferences.failOverlay)
    liveSurfaces.contents = Some(surfaces)
    let stopHostLog = diagnosticModel.start()
    let stopOverlay = preferences.listenOverlays()
    let stopConnection = connection.start({
      contentLanguage: () => locale().contentLanguage,
      encounters: () => liveContents->Array.map(entry => entry.route),
      context: preferences.context,
      diagnostic: logDiagnostic,
      connected: () => {
        clearLiveOutput()
        preferences.restoreOverlays()
      },
      cleared: clearLiveOutput,
      frame: (next, event) => {
        observeTransition(next, event)
        output.presentLiveAlerts(next, event.elapsedMs)
      },
    })
    () => {
      unlisten("languagechange", refreshLanguage)
      liveSurfaces.contents = None
      surfaces.dispose()
      stopConnection()
      stopHostLog()
      stopOverlay()
      Speech.cancel()
      Sound.cancel()
    }
  }
  {
    connection,
    preferences,
    output,
    diagnosticModel,
    getSnapshot: store.getSnapshot,
    subscribe: store.subscribe,
    start,
    locale,
    contentFor,
    selectPage,
    selectEncounterTab: encounterTab => store.patch({encounterTab: encounterTab}),
    openConnectionDiagnostics,
    presentTraining,
    diagnosticFrame,
    settingsPreviewFrame,
    measureTimeline: async signal =>
      switch liveSurfaces.contents {
      | None => None
      | Some(surfaces) => await surfaces.measureTimeline(signal)
      },
    updateSurfaces: input =>
      liveSurfaces.contents->Option.forEach(surfaces => surfaces.update(input)),
  }
}
