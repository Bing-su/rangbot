type numberFormat
type engineEncounter = {timeline: option<TimelineInspection.source>}
@get external engineEncounter: LiveConnection.session => engineEncounter = "encounter"
external overlayPreviewAppearance: SettingsController.appearance => DiagnosticsPage.appearance =
  "%identity"

type frameLocale = {
  contentFor: option<string> => Runtime.i18n,
  translate: LocalizedText.t,
  numbers: numberFormat,
  uiLanguage: string,
  contentLanguage: string,
}
type alertDuration = {alertDurationMs: float}
type projection = {
  frame: OverlayPreview.frame,
  alerts: array<LiveStatusView.translatedAlert>,
  timeline: array<TimelineLayout.entry>,
}
type focusOptions = {preventScroll: bool}
type scrollOptions = {block: string}
type roleMessage = {role: string}
type missingMessage = {key: string}

@module("../../assets/rangbot.svg") external logo: string = "default"
@send external getFixedT: (Runtime.i18n, string) => LocalizedText.t = "getFixedT"

let alertDurationMs = LiveOutput.alertDurationMs
@module("../overlay/OverlayModel.res.js")
external createProjection: (
  option<LiveConnection.state>,
  array<AlertPresentation.alert>,
  frameLocale,
  SummerfordPort.options,
) => projection = "create"
@val @scope("Object")
external frameOptions: (
  alertDuration,
  SettingsController.appearance,
  SettingsController.visibility,
) => SummerfordPort.options = "assign"
@new @scope("Intl") external numberFormat: string => numberFormat = "NumberFormat"

@val @scope("document") external documentRoot: Dom.element = "documentElement"
@set external setLanguage: (Dom.element, string) => unit = "lang"
@send external focus: (Dom.element, focusOptions) => unit = "focus"
@send external scrollIntoView: (Dom.element, scrollOptions) => unit = "scrollIntoView"

@send
external translateRole: (LocalizedText.t, Nullable.t<unit>, string, roleMessage) => string = "call"
@send
external translateMissing: (LocalizedText.t, Nullable.t<unit>, string, missingMessage) => string =
  "call"

type settingsInput = {
  runtime: Runtime.t,
  translate: LocalizedText.t,
  uiLanguage: string,
  detected: option<string>,
}
module DeferredSettings = {
  let load: unit => promise<DeferredPanel.loaded<settingsInput>> = %raw(
    "() => import('../../ui/AppSettings.res.js')"
  )
  let panel = DeferredPanel.create(load)
  @react.component
  let make = (~input, ~translate) => panel(input, translate)
}

type diagnosticsInput = {
  runtime: Runtime.t,
  translate: LocalizedText.t,
  language: string,
  appEntries: array<DiagnosticLog.appEntry>,
  status: DiagnosticsPage.liveStatus,
  counts: option<DiagnosticsPage.counts>,
  canMeasure: bool,
  timelineSource: option<TimelineInspection.source>,
  appearance: DiagnosticsPage.appearance,
}
module DeferredDiagnostics = {
  let load: unit => promise<DeferredPanel.loaded<diagnosticsInput>> = %raw(
    "() => import('../diagnostics/DiagnosticsPage.res.js')"
  )
  let panel = DeferredPanel.create(load)
  @react.component
  let make = (~input, ~translate) => panel(input, translate)
}

@module("lucide") external activity: ShellIcon.icon = "Activity"
@module("lucide") external cable: ShellIcon.icon = "Cable"
@module("lucide") external unavailable: ShellIcon.icon = "CircleOff"
@module("lucide") external clock: ShellIcon.icon = "Clock"
@module("lucide") external loader: ShellIcon.icon = "Loader"
@module("lucide") external radio: ShellIcon.icon = "Radio"
@module("lucide") external settings: ShellIcon.icon = "Settings"
@module("lucide") external swords: ShellIcon.icon = "Swords"
@module("lucide") external unplug: ShellIcon.icon = "Unplug"

let pageIcons: AppRoot.pageIcons = {
  encounter: ShellIcon.render(swords),
  settings: ShellIcon.render(settings),
  diagnostics: ShellIcon.render(activity),
}

let statusIcon = status => {
  let icon = switch status {
  | ConnectionPolicy.WaitingForAct => cable
  | Unavailable => unavailable
  | Connecting => loader
  | Waiting => clock
  | Ready => radio
  | Lost => unplug
  }
  ShellIcon.render(
    icon,
    ~className=status == ConnectionPolicy.Lost ? "text-destructive" : "text-muted-foreground",
  )
}

let useLiveScene = (
  ~runtime: Runtime.t,
  ~settings: SettingsController.state,
  ~live: LiveConnection.snapshot,
  ~alerts,
  ~translate,
  ~uiLanguage,
  ~contentLanguage,
  ~demoFrame,
) => {
  let preferences = runtime.preferences
  let appearance = React.useMemo2(() => preferences.appearance, (preferences, settings))
  let visibility = React.useMemo2(() => preferences.visibility, (preferences, settings))
  let preview = React.useMemo3(runtime.diagnosticFrame, (runtime, settings, uiLanguage))
  let settingsPreview = React.useMemo3(
    runtime.settingsPreviewFrame,
    (runtime, settings, uiLanguage),
  )
  let numbers = React.useMemo1(() => numberFormat(uiLanguage), [uiLanguage])
  let locale = React.useMemo5(
    () => {contentFor: runtime.contentFor, translate, numbers, uiLanguage, contentLanguage},
    (runtime, translate, numbers, uiLanguage, contentLanguage),
  )
  let presentation = React.useMemo5(
    () =>
      createProjection(
        live.state,
        alerts,
        locale,
        frameOptions({alertDurationMs: alertDurationMs}, appearance, visibility),
      ),
    (live.state, alerts, locale, appearance, visibility),
  )
  let source = live.state->Option.map(state => state.sourceId)
  let sequence = live.state->Option.flatMap(state => state.session.sequence)
  let elapsed = live.state->Option.map(state => state.session.elapsedMs)
  // Preference changes leave the last observation's clock checkpoint intact.
  let checkpoint: option<SurfaceRenderer.checkpoint> = React.useMemo4(() =>
    switch (source, sequence, elapsed) {
    | (Some(sourceId), Some(sequence), Some(elapsedMs)) =>
      Some({SurfaceRenderer.sourceId, sequence, elapsedMs, revision: live.revision})
    | _ => None
    }
  , (source, sequence, elapsed, live.revision))
  let selectedPreview = settings.surfacePreviewTarget
  let previewUntil = settings.surfacePreviewUntil
  let positioning = settings.surfacePositioning
  let delivery: LiveSurfaceController.input = React.useMemo7(() => {
    LiveSurfaceController.checkpoint,
    frame: presentation.frame,
    ?demoFrame,
    preview,
    previewUntil,
    previewSurface: selectedPreview,
    timelinePositioning: positioning.timeline,
    alertsPositioning: positioning.alerts,
  }, (
    checkpoint,
    presentation.frame,
    demoFrame,
    preview,
    previewUntil,
    selectedPreview,
    positioning,
  ))
  React.useLayoutEffect2(() => {
    runtime.updateSurfaces(delivery)
    None
  }, (runtime, delivery))
  (appearance, presentation, settingsPreview)
}

let useLifecycle = (~runtime: Runtime.t, ~language, ~page, ~focusRequest) => {
  React.useLayoutEffect1(() => Some(runtime.start()), [runtime])
  React.useLayoutEffect1(() => {
    documentRoot->setLanguage(language)
    None
  }, [language])
  let diagnosticsStart = React.useRef(Nullable.null)
  let lastFocus = React.useRef(0)
  React.useLayoutEffect2(() => {
    if page == "diagnostics" && lastFocus.current != focusRequest {
      diagnosticsStart.current
      ->Nullable.toOption
      ->Option.forEach(element => {
        lastFocus.current = focusRequest
        element->focus({preventScroll: true})
        element->scrollIntoView({block: "start"})
      })
    }
    None
  }, (page, focusRequest))
  diagnosticsStart
}

@react.component
let make = (~options: Runtime.options) => {
  let (runtime, _) = React.useState(() => Runtime.create(options))
  let model = React.useSyncExternalStore(
    ~subscribe=runtime.subscribe,
    ~getSnapshot=runtime.getSnapshot,
  )
  let preferences = runtime.preferences
  let settings = React.useSyncExternalStore(
    ~subscribe=preferences.subscribe,
    ~getSnapshot=preferences.getSnapshot,
  )
  let connection = runtime.connection
  let live = React.useSyncExternalStore(
    ~subscribe=connection.subscribe,
    ~getSnapshot=connection.getSnapshot,
  )
  let output = runtime.output
  let runtimeOutput = React.useSyncExternalStore(
    ~subscribe=output.subscribe,
    ~getSnapshot=output.getSnapshot,
  )
  let locale = runtime.locale()
  let uiLanguage = locale.uiLanguage
  let contentLanguage = locale.contentLanguage
  let translator = options.i18n
  let translate = React.useMemo2(() => getFixedT(translator, uiLanguage), (translator, uiLanguage))
  let text = key => LocalizedText.text(translate, key)
  let page = model.primaryTab
  let encounterTab = model.encounterTab
  let demoFrame = page == "encounter" && encounterTab == "overlay" ? model.trainingFrame : None
  let diagnosticsStart = useLifecycle(
    ~runtime,
    ~language=uiLanguage,
    ~page,
    ~focusRequest=model.focusRequest,
  )
  let (appearance, presentation, settingsPreview) = useLiveScene(
    ~runtime,
    ~settings,
    ~live,
    ~alerts=runtimeOutput.alerts,
    ~translate,
    ~uiLanguage,
    ~contentLanguage,
    ~demoFrame,
  )
  let encounter =
    page == "encounter"
      ? Some(
          <EncounterPage
            runtime
            encounterTab
            currentEncounterId={live.state->Option.flatMap(state => state.selectedId)}
            canControl={live.canControlOverlays}
            translate
            uiLanguage
            activeContentLanguage=contentLanguage
            training={demoFrame->Option.isSome}
            previewFrame=settingsPreview
          />,
        )
      : None
  let diagnostics = if page == "diagnostics" {
    let status: DiagnosticsPage.liveStatus = {
      live: {
        state: live.state->Option.map(state => {
          LiveStatusView.selectedId: state.selectedId,
          session: {LiveStatusView.zoneId: state.session.zoneId, role: state.session.role},
        }),
        status: live.status,
      },
      presentation: {alerts: presentation.alerts, timeline: presentation.timeline},
      hasAlerts: runtimeOutput.alerts->Array.length > 0,
      hasContent: options.liveContents->Array.length > 0,
      messages: {
        text,
        role: role => translateRole(translate, Nullable.null, "live.localRole", {role: role}),
        missing: key =>
          translateMissing(translate, Nullable.null, "live.missingTranslation", {key: key}),
      },
    }
    Some(
      <div tabIndex={-1} ref={ReactDOM.Ref.domRef(diagnosticsStart)}>
        <DeferredDiagnostics
          translate
          input={{
            runtime,
            translate,
            language: uiLanguage,
            appEntries: model.diagnosticEntries,
            status,
            counts: live.counts,
            canMeasure: live.canControlOverlays,
            timelineSource: live.state->Option.flatMap(state =>
              engineEncounter(state.session).timeline
            ),
            appearance: overlayPreviewAppearance(appearance),
          }}
        />
      </div>,
    )
  } else {
    None
  }
  <AppRoot
    selected=page
    select=runtime.selectPage
    logo
    text
    connectionStatus={live.status}
    statusIcon={statusIcon(live.status)}
    pageIcons
    openConnectionDiagnostics=runtime.openConnectionDiagnostics
    encounter
    diagnostics
    settings={page == "settings"
      ? Some(
          <DeferredSettings
            translate input={{runtime, translate, uiLanguage, detected: live.detectedLogLanguage}}
          />,
        )
      : None}
    settingsFailed={settings.settingsFailed}
    overlayFailed={settings.overlayFailed}
  />
}
