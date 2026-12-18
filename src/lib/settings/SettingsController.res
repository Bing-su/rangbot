module Geometry = SurfacePosition
module Host = HostClient
module Storage = SettingsStore
module Store = ControllerStore

type surface = OverlayPreview.surface
type sampleStatus = | @as("idle") Idle | @as("unavailable") Unavailable
type editable = {
  alertOutput: AlertOutput.alertOutputMode,
  contentLanguage: string,
  logLanguage: LanguagePreferences.log,
  overlayAlerts: bool,
  overlayScale: int,
  overlayStyle: OverlayTheme.style,
  overlayTimeline: bool,
  soundEnabled: bool,
  speechEnabled: bool,
  timelineDensity: SurfaceOptions.density,
  timelineOptions: TimelineSettings.options,
  triggerOptions: dict<string>,
  uiLanguage: string,
  surfaceSizes: Geometry.surfaces<Geometry.size>,
  surfacePositions: Geometry.surfaces<option<Geometry.position>>,
  opacitySettings: Geometry.surfaces<SurfaceGeometry.opacity>,
}
type runtimeState = {
  overlaySample: sampleStatus,
  overlayFailed: bool,
  overlayScaleFailed: bool,
  surfacePositioning: Geometry.flags,
  positioningPending: option<Geometry.pending>,
  surfacePreviewUntil: float,
  surfacePreviewTarget: surface,
  selectedSurface: surface,
  positionRestoreFailed: Geometry.flags,
  sizeBeforePositioning: Geometry.surfaces<Geometry.size>,
  sizeFailed: bool,
  settingsFailed: bool,
  settingsApplyFailed: bool,
}
type state = {...editable, ...runtimeState}

type appearance = OverlayFrame.appearance
type visibility = OverlayFrame.visibility
type getter<'value> = {get: unit => 'value, enumerable: bool, configurable: bool}
type getters = {
  state: getter<state>,
  appearance: getter<appearance>,
  visibility: getter<visibility>,
  audioEnabled: getter<bool>,
}

type preferencesPatch = {
  alertOutput?: AlertOutput.alertOutputMode,
  contentLanguage?: string,
  overlayAlerts?: bool,
  overlayStyle?: OverlayTheme.style,
  overlayTimeline?: bool,
  soundEnabled?: bool,
  speechEnabled?: bool,
  timelineDensity?: SurfaceOptions.density,
  timelineOptions?: TimelineSettings.options,
  uiLanguage?: string,
}
type notice = Geometry.notice
type dimension = SurfaceGeometry.dimension
type opacityLayer = SurfaceGeometry.layer
type diagnosticKind = DiagnosticRecord.kind
type options = {
  diagnostic: diagnosticKind => unit,
  detectedLogLanguage?: unit => option<LiveConnection.language>,
  hasHost: unit => bool,
  hasInput: unit => bool,
  setContext: ReplayRecording.context => unit,
}
type controls = {
  listenOverlays: unit => unit => unit,
  setOpacity: (opacityLayer, float) => bool,
  restoreOverlays: unit => unit,
  selectOverlayScale: int => unit,
  failOverlay: unit => unit,
  stopSurfacePreview: unit => unit,
  previewOverlay: unit => unit,
  selectSurface: surface => unit,
  leaveOverlay: unit => unit,
  resizeSurface: (dimension, float) => bool,
  resetSurfaceGeometry: unit => unit,
  toggleSurfacePositioning: unit => unit,
  cancelSurfacePositioning: unit => unit,
  receivePosition: (surface, notice) => unit,
}
type methods = {
  getSnapshot: unit => state,
  subscribe: (unit => unit) => unit => unit,
  load: unit => unit,
  savePreferences: preferencesPatch => bool,
  context: unit => ReplayRecording.context,
  selectLogLanguage: LanguagePreferences.log => unit,
  selectContentOption: (string, ContentOptions.optionDefinition, string) => bool,
}
type actions = {...controls, ...methods}
type controller = {
  ...actions,
  state: state,
  appearance: appearance,
  visibility: visibility,
  audioEnabled: bool,
}

@val @scope("performance") external now: unit => float = "now"
@val external clone: 'value => 'value = "structuredClone"
@val @scope("Object") external combine: (dict<unit>, editable, runtimeState) => state = "assign"
@val @scope("Object") external withPreferences: (dict<unit>, state, editable) => state = "assign"
@val @scope("Object") external withEdits: (dict<unit>, state, preferencesPatch) => state = "assign"
@val @scope("Object")
external withGeometry: (dict<unit>, state, Geometry.geometry) => state = "assign"
@val @scope("Object") external withControls: (dict<unit>, methods, controls) => actions = "assign"
@val @scope("Object") external withGetters: (actions, getters) => controller = "defineProperties"
@val @scope("Object") external copyOptions: (dict<unit>, dict<string>) => dict<string> = "assign"
@val @scope("globalThis") external localStorage: Storage.storage = "localStorage"

external geometryState: state => Geometry.geometry = "%identity"
external hostSurface: surface => Host.positionable = "%identity"
external viewSurface: Host.positionable => surface = "%identity"
external hostSize: Geometry.size => Host.size = "%identity"
external hostPosition: Geometry.position => Host.position = "%identity"
external hostAction: Geometry.action => Host.positionAction = "%identity"

let defaultPositions: Geometry.surfaces<Geometry.position> = {
  timeline: {left: 30.0, top: 30.0},
  alerts: {left: 430.0, top: 30.0},
}
let noPositions: Geometry.flags = {timeline: false, alerts: false}
let getter = get => {get, enumerable: true, configurable: true}
let editable = (saved: Storage.saved): editable => {
  let value = clone(saved)
  {
    alertOutput: value.alertOutput,
    contentLanguage: value.contentLanguage,
    logLanguage: value.logLanguage,
    overlayAlerts: value.overlayAlerts,
    overlayScale: value.overlayScale,
    overlayStyle: value.overlayStyle,
    overlayTimeline: value.overlayTimeline,
    soundEnabled: value.soundEnabled,
    speechEnabled: value.speechEnabled,
    timelineDensity: value.timelineDensity,
    timelineOptions: value.timelineOptions,
    triggerOptions: value.triggerOptions,
    uiLanguage: value.uiLanguage,
    surfaceSizes: value.surfaceSizes,
    surfacePositions: {timeline: value.overlayPosition, alerts: value.alertsPosition},
    opacitySettings: value.surfaceOpacity,
  }
}

let overlayControls = (store: Store.t<state, unit>, options: options, saveSettings): controls => {
  let {getSnapshot, update, batch} = store
  let receiveScale = ok => {
    update(state => {...state, overlayScaleFailed: !ok})
    if !ok {
      options.diagnostic(DiagnosticRecord.OverlayError)
    }
  }
  let selectOverlayScale = scale =>
    batch(() => {
      update(state => {...state, overlayScale: scale})
      saveSettings()->ignore
      if options.hasInput() && !Host.setScale(Int.toFloat(scale)) {
        receiveScale(false)
      }
    })

  let failOverlay = () => {
    if !getSnapshot().overlayFailed {
      options.diagnostic(DiagnosticRecord.OverlayError)
    }
    update(state => {...state, overlayFailed: true})
  }

  let stopSurfacePreview = () =>
    batch(() => {
      let state = getSnapshot()
      if (
        state.surfacePreviewUntil > now() &&
          Host.clearOverlays(Some(hostSurface(state.surfacePreviewTarget))) != Some(true)
      ) {
        failOverlay()
      }
      update(state => {...state, surfacePreviewUntil: 0.0, overlaySample: Idle})
    })

  let receivePositionRestore = (surface, ok) => {
    update(state => {
      ...state,
      positionRestoreFailed: Geometry.withSurface(state.positionRestoreFailed, surface, !ok),
    })
    if !ok {
      options.diagnostic(DiagnosticRecord.OverlayError)
    }
  }
  let restoreSurface = surface => {
    let state = getSnapshot()
    let position =
      Geometry.forSurface(state.surfacePositions, surface)->Option.getOr(
        Geometry.forSurface(defaultPositions, surface),
      )
    let size = Geometry.forSurface(state.surfaceSizes, surface)->hostSize
    if Host.restorePosition(hostPosition(position), Some(hostSurface(surface)), Some(size)) {
      true
    } else {
      receivePositionRestore(surface, false)
      false
    }
  }
  let saveGeometry = (surface, size) => {
    update(state => {
      ...state,
      sizeFailed: false,
      surfaceSizes: Geometry.withSurface(state.surfaceSizes, surface, size),
    })
    saveSettings()->ignore
    if options.hasHost() {
      restoreSurface(surface)->ignore
    }
  }

  let resizeSurface = (dimension, value) =>
    batch(() => {
      let state = getSnapshot()
      let surface = state.selectedSurface
      let size = Geometry.forSurface(state.surfaceSizes, surface)
      let next = switch dimension {
      | SurfaceGeometry.Width => {...size, width: value}
      | SurfaceGeometry.Height => {...size, height: value}
      }
      switch ZodSchema.safeParse(SurfaceOptions.surfaceSize.schema, next).data {
      | None =>
        update(state => {...state, sizeFailed: true})
        false
      | Some(size) =>
        saveGeometry(surface, size)
        true
      }
    })
  let resetSurfaceGeometry = () =>
    batch(() => {
      let surface = getSnapshot().selectedSurface
      let position = Geometry.forSurface(defaultPositions, surface)
      update(state => {
        ...state,
        surfacePositions: Geometry.withSurface(
          state.surfacePositions,
          surface,
          Some(clone(position)),
        ),
      })
      let default = Geometry.forSurface(SurfaceOptions.surfaceSize.defaults, surface)
      saveGeometry(surface, clone(default))
    })
  let setOpacity = (layer, value) =>
    batch(() => {
      let state = getSnapshot()
      let surface = state.selectedSurface
      switch ZodSchema.safeParse(SurfaceOptions.surfaceOpacity.percentage, value).data {
      | None => false
      | Some(value) =>
        let current = Geometry.forSurface(state.opacitySettings, surface)
        let next = switch layer {
        | SurfaceGeometry.Background => {...current, background: value}
        | SurfaceGeometry.Content => {...current, content: value}
        }
        update(state => {
          ...state,
          opacitySettings: Geometry.withSurface(state.opacitySettings, surface, next),
        })
        saveSettings()->ignore
        true
      }
    })

  let requestPositioning = (surface, action) => {
    let previous = getSnapshot().positioningPending
    update(state => {...state, positioningPending: Some({surface, action})})
    if !Host.setPositioning(hostAction(action), Some(hostSurface(surface))) {
      update(state => {...state, positioningPending: previous})
      failOverlay()
    }
  }
  let toggleSurfacePositioning = () =>
    batch(() => {
      let state = getSnapshot()
      let surface = state.selectedSurface
      if Geometry.forSurface(state.surfacePositioning, surface) {
        requestPositioning(surface, Geometry.Finish)
      } else {
        stopSurfacePreview()
        update(state => {...state, sizeFailed: false})
        if restoreSurface(surface) {
          requestPositioning(surface, Geometry.Start)
        }
      }
    })
  let cancelSurfacePositioning = () =>
    batch(() => {
      let state = getSnapshot()
      let surface = state.selectedSurface
      if (
        Geometry.needsCancel(
          state.positioningPending,
          Geometry.forSurface(state.surfacePositioning, surface),
        )
      ) {
        requestPositioning(surface, Geometry.Cancel)
      }
    })
  let receivePosition = (surface, notice) =>
    batch(() => {
      let {geometry, save} = Geometry.receive(geometryState(getSnapshot()), surface, notice)
      update(state => withGeometry(Dict.make(), state, geometry))
      if save {
        saveSettings()->ignore
      }
    })

  let restoreOverlays = () =>
    batch(() => {
      let state = getSnapshot()
      if !Host.setScale(Int.toFloat(state.overlayScale)) {
        receiveScale(false)
      }
      [OverlayPreview.Timeline, OverlayPreview.Alerts]->Array.forEach(surface => {
        let editing =
          Geometry.forSurface(state.surfacePositioning, surface) ||
          state.positioningPending->Option.mapOr(false, pending => pending.surface == surface)
        let positioned = Geometry.forSurface(state.surfacePositions, surface)->Option.isSome
        let resized =
          Geometry.forSurface(state.surfaceSizes, surface) !=
            Geometry.forSurface(SurfaceOptions.surfaceSize.defaults, surface)
        if !editing && (positioned || resized) {
          restoreSurface(surface)->ignore
        }
      })
    })
  let receivePreview = (surface, ok) => {
    let state = getSnapshot()
    if surface == state.surfacePreviewTarget && state.surfacePreviewUntil > 0.0 {
      update(state =>
        ok
          ? {...state, overlaySample: Idle}
          : {...state, overlaySample: Unavailable, surfacePreviewUntil: 0.0}
      )
    }
  }
  let listenOverlays = () => {
    let unsubscribe = [
      Host.listenOverlay(ok => {
        if ok {
          update(state => {...state, overlayFailed: false})
        } else {
          failOverlay()
        }
      }),
      Host.listenPosition((surface, data) =>
        receivePosition(
          viewSurface(surface),
          {enabled: data.enabled, position: data.position, size: data.size},
        )
      ),
      Host.listenPositionRestore((surface, ok) => receivePositionRestore(viewSurface(surface), ok)),
      Host.listenSurfacePreview((surface, ok) => receivePreview(viewSurface(surface), ok)),
      Host.listenScale(receiveScale),
    ]
    () => unsubscribe->Array.forEach(stop => stop())
  }

  {
    listenOverlays,
    setOpacity,
    restoreOverlays,
    selectOverlayScale,
    failOverlay,
    stopSurfacePreview,
    previewOverlay: () =>
      batch(() => {
        let selected = getSnapshot().selectedSurface
        update(state => {
          ...state,
          surfacePreviewTarget: selected,
          overlaySample: Idle,
          surfacePreviewUntil: now() +. 4000.0,
        })
        if !Host.previewSurface(hostSurface(selected)) {
          receivePreview(selected, false)
        }
      }),
    selectSurface: surface =>
      batch(() => {
        if surface != getSnapshot().selectedSurface {
          stopSurfacePreview()
          update(state => {...state, sizeFailed: false, selectedSurface: surface})
        }
      }),
    leaveOverlay: () =>
      batch(() => {
        stopSurfacePreview()
        cancelSurfacePositioning()
        update(state => {...state, sizeFailed: false})
      }),
    resizeSurface,
    resetSurfaceGeometry,
    toggleSurfacePositioning,
    cancelSurfacePositioning,
    receivePosition,
  }
}

// Persist completed geometry and surface appearance together, while a pending drag stays cancellable.
let create = (options: options): controller => {
  let initial = combine(
    Dict.make(),
    editable(SettingsCodec.defaults),
    {
      overlaySample: Idle,
      overlayFailed: false,
      overlayScaleFailed: false,
      surfacePositioning: noPositions,
      positioningPending: None,
      surfacePreviewUntil: 0.0,
      surfacePreviewTarget: OverlayPreview.Timeline,
      selectedSurface: OverlayPreview.Timeline,
      positionRestoreFailed: noPositions,
      sizeBeforePositioning: clone(SettingsCodec.defaults.surfaceSizes),
      sizeFailed: false,
      settingsFailed: false,
      settingsApplyFailed: false,
    },
  )
  let store: Store.t<state, unit> = Store.create(initial)
  let {getSnapshot, update, batch} = store

  let failSettings = () => {
    if !getSnapshot().settingsFailed {
      options.diagnostic(DiagnosticRecord.SettingsError)
    }
    update(state => {...state, settingsFailed: true})
  }
  let storage = Storage.create(() => localStorage)
  let loadSettings = () => {
    switch storage.load() {
    | Loaded({value}) | Missing({value}) =>
      let preferences = editable(value)
      update(state => {
        let restored = withPreferences(Dict.make(), state, preferences)
        {...restored, settingsFailed: false}
      })
    | Unsupported(_) | Invalid(_) | Error(_) => failSettings()
    }
  }

  let saveSettings = candidate => {
    let state = getSnapshot()
    let sizeFor = surface =>
      Geometry.sizeForStorage(
        Geometry.forSurface(state.surfacePositioning, surface),
        Geometry.forSurface(state.sizeBeforePositioning, surface),
        Geometry.forSurface(state.surfaceSizes, surface),
      )
    let value: Storage.saved = {
      alertOutput: state.alertOutput,
      contentLanguage: state.contentLanguage,
      logLanguage: state.logLanguage,
      overlayAlerts: state.overlayAlerts,
      overlayScale: state.overlayScale,
      overlayStyle: state.overlayStyle,
      overlayTimeline: state.overlayTimeline,
      soundEnabled: state.soundEnabled,
      speechEnabled: state.speechEnabled,
      timelineDensity: state.timelineDensity,
      timelineOptions: state.timelineOptions,
      triggerOptions: candidate->Option.getOr(state.triggerOptions),
      uiLanguage: state.uiLanguage,
      version: SettingsCodec.version,
      surfaceSizes: {
        timeline: sizeFor(OverlayPreview.Timeline),
        alerts: sizeFor(OverlayPreview.Alerts),
      },
      surfaceOpacity: state.opacitySettings,
      overlayPosition: ?state.surfacePositions.timeline,
      alertsPosition: state.surfacePositions.alerts,
    }
    if !storage.save(value) {
      failSettings()
      false
    } else {
      update(state => {...state, settingsFailed: false})
      true
    }
  }

  let context = (): ReplayRecording.context => {
    let state = getSnapshot()
    let detected = options.detectedLogLanguage->Option.flatMap(detected => detected())
    {
      logLanguage: LanguagePreferences.resolveLogLanguage(state.logLanguage, detected),
      options: state.triggerOptions,
    }
  }
  let applyContext = () => {
    try {
      options.setContext(context())
      update(state => {...state, settingsApplyFailed: false})
      true
    } catch {
    | _ =>
      // Save each repaired choice even if another invalid choice still blocks application.
      update(state => {...state, settingsApplyFailed: true})
      false
    }
  }

  let selectContentOption = (encounterId, option: ContentOptions.optionDefinition, value) => {
    let fields = ContentOptions.fields(option)
    let unavailable =
      fields.unavailableReasonKey->Option.isSome ||
        switch option {
        | Toggle(_) => false
        | Select({choices}) =>
          choices->Array.some(choice =>
            choice.value == value && choice.unavailableReasonKey->Option.isSome
          )
        }
    if unavailable {
      false
    } else {
      let encoded = try Some(ContentOptions.optionValue(option, Some(value))) catch {
      | _ => None
      }
      switch encoded {
      | None =>
        failSettings()
        false
      | Some(encoded) =>
        let candidate = copyOptions(Dict.make(), getSnapshot().triggerOptions)
        candidate->Dict.set(ContentOptions.optionStorageKey(encounterId, fields.id), encoded)
        if saveSettings(Some(candidate)) {
          update(state => {...state, triggerOptions: candidate})
          applyContext()
        } else {
          false
        }
      }
    }
  }

  let selectLogLanguage = language => {
    if language != getSnapshot().logLanguage {
      update(state => {...state, logLanguage: language})
      saveSettings(None)->ignore
      applyContext()->ignore
    }
  }

  let methods: methods = {
    getSnapshot,
    subscribe: store.subscribe,
    load: () => batch(loadSettings),
    savePreferences: changes =>
      batch(() => {
        update(state => withEdits(Dict.make(), state, changes))
        saveSettings(None)
      }),
    context,
    selectLogLanguage: language => batch(() => selectLogLanguage(language)),
    selectContentOption: (encounterId, option, value) =>
      batch(() => selectContentOption(encounterId, option, value)),
  }
  let controls = overlayControls(store, options, () => saveSettings(None))
  withGetters(
    withControls(Dict.make(), methods, controls),
    {
      state: getter(getSnapshot),
      appearance: getter((): appearance => {
        let state = getSnapshot()
        {
          scale: state.overlayScale,
          style: state.overlayStyle,
          timelineDensity: state.timelineDensity,
          timelineOptions: state.timelineOptions,
          surfaceSizes: state.surfaceSizes,
          surfaceOpacity: state.opacitySettings,
        }
      }),
      visibility: getter((): visibility => {
        let state = getSnapshot()
        {
          overlayTimeline: state.overlayTimeline,
          overlayAlerts: state.overlayAlerts && AlertOutput.includesText(state.alertOutput),
        }
      }),
      audioEnabled: getter(() => AlertOutput.includesSound(getSnapshot().alertOutput)),
    },
  )
}
