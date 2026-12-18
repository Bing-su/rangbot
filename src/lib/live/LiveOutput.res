module Presentation = AlertPresentation

type i18n = I18nextRuntime.instance
type preferences = SettingsController.controller
type options = {
  preferences: preferences,
  contentFor: option<string> => i18n,
  contentLanguage: unit => string,
  demoFrame: unit => option<OverlayPreview.frame>,
  diagnostic: (DiagnosticRecord.kind, option<string>) => unit,
}

type state = {
  alerts: array<Presentation.alert>,
  recentAlerts: array<DiagnosticLog.alert>,
  soundFailed: bool,
  speechFailed: bool,
}
type patch = {
  alerts?: array<Presentation.alert>,
  recentAlerts?: array<DiagnosticLog.alert>,
  soundFailed?: bool,
  speechFailed?: bool,
}
type store = ControllerStore.t<state, patch>
type methods = {
  getSnapshot: unit => state,
  subscribe: (unit => unit) => unit => unit,
  clearAlerts: unit => unit,
  clearSpeechFailure: unit => unit,
  clearSoundFailure: unit => unit,
  clearContentAlerts: array<string> => unit,
  cancelLiveAudio: unit => unit,
  presentLiveAlerts: (LiveConnection.frame, float) => unit,
}
type controller = {...methods, state: state}
type snapshot = {get: unit => state, enumerable: bool, configurable: bool}

@val @scope("Object")
external withSnapshot: (methods, @as("state") _, snapshot) => controller = "defineProperty"
@val @scope("JSON") external encodeKey: array<string> => string = "stringify"
@val @scope("Date") external dateNow: unit => float = "now"
@val @scope("performance") external now: unit => float = "now"
@get external contentId: Presentation.alert => option<string> = "contentId"
@get external scope: Presentation.alert => option<string> = "scope"
@get external duration: Presentation.alert => option<float> = "durationMs"
@get external severity: Presentation.alert => option<DiagnosticRecord.severity> = "severity"
@get external values: Presentation.alert => option<ContentRuntime.values> = "values"
let alertDurationMs = 4000.0
let activeAt = elapsedMs =>
  alert => elapsedMs -. Presentation.dueMs(alert) < duration(alert)->Option.getOr(alertDurationMs)
let display = alert => Presentation.display(alert) != Some(false)
let ownerKey = (contentId, scope) => encodeKey(["content", contentId, scope])
let audioOwner = alert =>
  switch Presentation.outputId(alert) {
  | Some(id) => Some(id)
  | None =>
    contentId(alert)->Option.map(contentId =>
      ownerKey(contentId, scope(alert)->Option.getOr("encounter"))
    )
  }
let cancelOwner = id => {
  Speech.cancelOwner(id)
  Sound.cancelOwner(id)
}

let create = (options: options) => {
  let initial: state = {alerts: [], recentAlerts: [], soundFailed: false, speechFailed: false}
  let store: store = ControllerStore.create(initial)
  let failSpeech = () => {
    if !store.getSnapshot().speechFailed {
      options.diagnostic(DiagnosticRecord.SpeechError, None)
    }
    store.patch({speechFailed: true})
  }
  let failSound = () => {
    if !store.getSnapshot().soundFailed {
      options.diagnostic(DiagnosticRecord.SoundError, None)
    }
    store.patch({soundFailed: true})
  }
  let clearContentAlerts = ids => {
    let closed = ids->Set.fromArray
    let alerts = store.getSnapshot().alerts
    let isClosed = alert =>
      scope(alert) != Some("territory") &&
        contentId(alert)->Option.mapOr(false, id => closed->Set.has(id))
    alerts->Array.forEach(alert => {
      if isClosed(alert) {
        Presentation.outputId(alert)->Option.forEach(cancelOwner)
      }
    })
    store.patch({alerts: alerts->Array.filter(alert => !isClosed(alert))})
    closed->Set.forEach(id => {
      cancelOwner(ownerKey(id, "encounter"))
      cancelOwner(ownerKey(id, "phase"))
    })
  }
  let speakAlert = (alert, elapsedMs) => {
    if options.preferences.state.speechEnabled {
      Presentation.speechKey(alert)->Option.forEach(key => {
        let request: ContentRuntime.messageOptions = {
          language: options.contentLanguage(),
          values: ?values(alert),
        }
        switch ContentRuntime.translate(options.contentFor(contentId(alert)), key, Some(request)) {
        | ContentRuntime.Missing(_) => failSpeech()
        | ContentRuntime.Translated({text, language}) =>
          store.patch({speechFailed: false})
          let remaining =
            duration(alert)->Option.getOr(alertDurationMs) -.
              (elapsedMs -.
              Presentation.dueMs(alert))
          Speech.speak(
            text,
            language,
            {
              onError: failSpeech,
              owner: audioOwner(alert),
              expiresAt: now() +. max(0.0, remaining),
            },
          )
        }
      })
    }
  }
  let cancelLiveAudio = () => {
    // Source reset preserves isolated training output while its frame is on screen.
    if options.demoFrame()->Option.isNone {
      Speech.cancel()
      Sound.cancel()
    }
  }
  let presentLiveAlerts = (next: LiveConnection.frame, elapsedMs) =>
    store.batch(() => {
      let session = next.state.session
      let presented = Presentation.presentAlerts(store.getSnapshot().alerts, session.alertChanges)
      let allowAudio = options.demoFrame()->Option.isNone && options.preferences.audioEnabled
      session.alertChanges->Array.forEach(change =>
        switch change {
        | Presentation.Retract({id}) => cancelOwner(id)
        | _ => ()
        }
      )
      let active = activeAt(elapsedMs)
      let visible =
        presented.visible->Array.concat(session.alerts->Array.filter(display))->Array.filter(active)
      store.patch({alerts: visible})
      let announcements = session.alerts->Array.concat(presented.announce)->Array.filter(active)
      let recentAlerts = announcements->Array.reduce(store.getSnapshot().recentAlerts, (
        entries,
        alert,
      ) => {
        let next = DiagnosticRecord.appendAlert(
          entries,
          {
            display: display(alert),
            key: Presentation.messageKey(alert),
            severity: severity(alert),
            time: dateNow(),
          },
        )
        if allowAudio {
          speakAlert(alert, elapsedMs)
        }
        next
      })
      store.patch({recentAlerts: recentAlerts})
      if allowAudio && options.preferences.state.soundEnabled {
        Sound.selectAlert(announcements)->Option.forEach(selected => {
          store.patch({soundFailed: false})
          Sound.play(selected.cue, failSound, audioOwner(selected.alert))
          ->Promise.catch(
            _ => {
              failSound()
              Promise.resolve()
            },
          )
          ->Promise.ignore
        })
      }
    })
  withSnapshot(
    {
      getSnapshot: store.getSnapshot,
      subscribe: store.subscribe,
      clearAlerts: () => store.patch({alerts: []}),
      clearSpeechFailure: () => store.patch({speechFailed: false}),
      clearSoundFailure: () => store.patch({soundFailed: false}),
      clearContentAlerts,
      cancelLiveAudio,
      presentLiveAlerts,
    },
    {get: store.getSnapshot, enumerable: true, configurable: true},
  )
}
