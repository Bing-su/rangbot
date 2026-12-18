type cue = | @as("info") Info | @as("alert") Alert | @as("alarm") Alarm | @as("powerUp") PowerUp
type audio
type selection<'alert> = {alert: 'alert, cue: cue}

@module("./assets/sounds/alarm.webm") external alarm: string = "default"
@module("./assets/sounds/alert.webm") external alert: string = "default"
@module("./assets/sounds/info.webm") external info: string = "default"
@module("./lib/power-up.webm") external powerUp: string = "default"
@get external severity: 'alert => Nullable.t<string> = "severity"
@get external sound: 'alert => Nullable.t<cue> = "sound"
@get external display: 'alert => option<bool> = "display"
@new external openAudio: string => audio = "Audio"
@set external setVolume: (audio, float) => unit = "volume"
@get external paused: audio => bool = "paused"
@get external ended: audio => bool = "ended"
@send external pause: audio => unit = "pause"
@send external start: audio => promise<unit> = "play"
@send external onError: (audio, @as("error") _, unit => unit) => unit = "addEventListener"

let source = cue =>
  switch cue {
  | Info => info
  | Alert => alert
  | Alarm => alarm
  | PowerUp => powerUp
  }
let priority = severity =>
  switch severity {
  | "alarm" => Some((Alarm, AlertPresentation.severityOrder.alarm))
  | "alert" => Some((Alert, AlertPresentation.severityOrder.alert))
  | "info" => Some((Info, AlertPresentation.severityOrder.info))
  | _ => None
  }
let selectAlert = alerts => {
  let selected = ref(None)
  let selectedOrder = ref(3)
  alerts->Array.forEach(alert => {
    let severity = severity(alert)->Nullable.toOption->Option.getOr("info")
    switch priority(severity) {
    | Some((standard, order)) if order < selectedOrder.contents =>
      let cue = switch sound(alert)->Nullable.toOption {
      | Some(cue) => Some(cue)
      | None => display(alert) == Some(false) ? None : Some(standard)
      }
      cue->Option.forEach(cue => {
        selected := Some({alert, cue})
        selectedOrder := order
      })
    | _ => ()
    }
  })
  selected.contents
}

let current = ref(None)
let generation = ref(0.0)
let owner: ref<option<string>> = ref(None)

let cancel = () => {
  generation := generation.contents +. 1.0
  owner := None
  current.contents->Option.forEach(audio => {
    pause(audio)
    current := None
  })
}
let cancelOwner = id => {
  if owner.contents == Some(id) {
    cancel()
  }
}
let play = async (cue, onFailure, ownerId) => {
  cancel()
  let request = generation.contents
  let report = () => {
    if request == generation.contents {
      // The media error event and play() rejection can describe the same failure.
      cancel()
      onFailure()
    }
  }
  try {
    let audio = openAudio(source(cue))
    setVolume(audio, cue == Info ? 0.5 : 0.3)
    current := Some(audio)
    owner := ownerId
    onError(audio, report)
    await start(audio)
  } catch {
  | _ => report()
  }
}
let canPreview = () => current.contents->Option.mapOr(true, audio => paused(audio) || ended(audio))
