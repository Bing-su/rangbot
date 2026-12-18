type status =
  | @as("queued") Queued
  | @as("started") Started
  | @as("ended") Ended
  | @as("expired") Expired
  | @as("cancelled") Cancelled
  | @as("failed") Failed

type options = {
  onError: unit => unit,
  owner: option<string>,
  expiresAt?: float,
  onStatus?: status => unit,
}
type request = {
  text: string,
  language: string,
  onError: unit => unit,
  owner: option<string>,
  expiresAt: float,
  onStatus: option<status => unit>,
}
type utterance
type service
type timer
type active = {request: request, utterance: utterance, timer: timer}

@new external createUtterance: string => utterance = "SpeechSynthesisUtterance"
@set external setLanguage: (utterance, string) => unit = "lang"
@send external on: (utterance, string, unit => unit) => unit = "addEventListener"
@val @scope("globalThis") external synthesis: service = "speechSynthesis"
@val @scope("globalThis") external availableService: option<service> = "speechSynthesis"
@send external speakUtterance: (service, utterance) => unit = "speak"
@send external cancelUtterances: service => unit = "cancel"
@val @scope("performance") external now: unit => float = "now"
@val @scope("globalThis") external setTimeout: (unit => unit, float) => timer = "setTimeout"
@val @scope("globalThis") external clearTimeout: timer => unit = "clearTimeout"

let pending: ref<array<request>> = ref([])
let active: ref<option<active>> = ref(None)
let notify = (request, status) => request.onStatus->Option.forEach(report => report(status))
let cancelSynthesis = () => {
  try {
    cancelUtterances(synthesis)
  } catch {
  | _ => () // The host can release the service before unloading the page.
  }
}

let currentUtterance = utterance =>
  active.contents->Option.filter(current => current.utterance === utterance)

let rec next = () =>
  switch (active.contents, pending.contents->Array.get(0)) {
  | (None, Some(request)) =>
    pending.contents->Array.shift->ignore
    if now() >= request.expiresAt {
      notify(request, Expired)
      next()
    } else {
      start(request)
    }
  | _ => ()
  }
and start = request => {
  try {
    let utterance = createUtterance(request.text)
    let finish = (status, cancelPlayback) => {
      switch currentUtterance(utterance) {
      | None => ()
      | Some(current) =>
        clearTimeout(current.timer)
        active := None
        if cancelPlayback {
          cancelSynthesis()
        }
        notify(request, status)
        if status == Failed {
          request.onError()
        }
        next()
      }
    }
    let timer = setTimeout(
      // A silent service failure must not retry a callout that may have played.
      () => finish(now() >= request.expiresAt ? Expired : Failed, true),
      Math.min(3000.0, Math.max(0.0, request.expiresAt -. now())),
    )
    setLanguage(utterance, request.language)
    on(utterance, "start", () => {
      currentUtterance(utterance)->Option.forEach(current => {
        // Native voice initialization can finish after the mechanic's deadline.
        if now() >= request.expiresAt {
          finish(Expired, true)
        } else {
          clearTimeout(current.timer)
          notify(request, Started)
        }
      })
    })
    on(utterance, "end", () => finish(Ended, false))
    on(utterance, "error", () => finish(Failed, false))
    active := Some({request, utterance, timer})
    speakUtterance(synthesis, utterance)
  } catch {
  | _ =>
    active.contents->Option.forEach(current => clearTimeout(current.timer))
    active := None
    notify(request, Failed)
    request.onError()
    next()
  }
}
let stopActive = () => {
  let current = active.contents
  active := None
  current->Option.forEach(current => {
    clearTimeout(current.timer)
    notify(current.request, Cancelled)
  })
  cancelSynthesis()
}
let cancel = () => {
  let discarded = pending.contents
  pending := []
  discarded->Array.forEach(request => notify(request, Cancelled))
  stopActive()
}
let cancelOwner = owner => {
  pending :=
    pending.contents->Array.filter(request => {
      if request.owner == Some(owner) {
        notify(request, Cancelled)
        false
      } else {
        true
      }
    })
  if active.contents->Option.mapOr(false, current => current.request.owner == Some(owner)) {
    stopActive()
    next()
  }
}
let speak = (text, language, options: options) => {
  let expiresAt = switch options.expiresAt {
  | Some(time) => time
  | None => now() +. 10000.0
  }
  let request: request = {
    text,
    language,
    owner: options.owner,
    onError: options.onError,
    onStatus: options.onStatus,
    expiresAt,
  }
  pending.contents->Array.push(request)->ignore
  notify(request, Queued)
  next()
}
let available = () => availableService->Option.isSome
let canPreview = () =>
  available() && active.contents->Option.isNone && pending.contents->Array.length == 0

type api = {
  available: unit => bool,
  cancel: unit => unit,
  cancelOwner: string => unit,
  canPreview: unit => bool,
  speak: (string, string, options) => unit,
}
let speech: api = {available, cancel, cancelOwner, canPreview, speak}
