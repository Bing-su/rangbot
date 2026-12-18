open OverlayRows

type options = {
  decimals: string,
  progressSeconds: float,
  motion: string,
  history: int,
  structure: bool,
}

type configuration = {defaults: options}
@module("#src/settings/TimelinePreferences.res.js")
external timelineOptions: configuration = "timelineOptions"

@get external timeOffset: OverlayPreview.frame => option<float> = "timeOffsetMs"
@get external language: OverlayPreview.frame => option<string> = "language"
@get external options: OverlayPreview.frame => option<options> = "timelineOptions"
@get external alertRemaining: OverlayVisibility.alert => option<float> = "countdownRemainingMs"

let step = (remaining, options, relative) => {
  let selected = options->Option.getOr(timelineOptions.defaults)
  OverlayClock.countdownStep(remaining, selected.decimals == "imminent", relative)
}

let countdownStep = (remaining, options) => step(remaining, options, false)

type formatter
type fractionOptions = {minimumFractionDigits: int, maximumFractionDigits: int, useGrouping: bool}

@new @scope("Intl")
external makeFormat: (string, fractionOptions) => formatter = "NumberFormat"
@send external format: (formatter, float) => string = "format"

let formats = Map.make()

let formatNumber = (language, value, decimals) => {
  let key = language ++ ":" ++ Int.toString(decimals)
  let formatter = switch formats->Map.get(key) {
  | Some(current) => current
  | None =>
    let current = makeFormat(
      language,
      {
        minimumFractionDigits: decimals,
        maximumFractionDigits: decimals,
        useGrouping: false,
      },
    )
    formats->Map.set(key, current)
    current
  }
  formatter->format(value)
}

let alertCountdown = (alert, ageMs, language) =>
  alert
  ->alertRemaining
  ->Option.map(remainingMs => {
    let seconds = max(0.0, remainingMs -. ageMs) /. 1000.0
    formatNumber(language->Option.getOr("en"), seconds, 1)
  })

let remainingTime = (entry, offset) =>
  switch entry.remainingMs {
  | Some(remaining) if entry.relative != Some(true) => Some(max(0.0, remaining -. offset))
  | remaining => remaining
  }

let countdown = (frame, entry) =>
  switch remainingTime(entry, frame->timeOffset->Option.getOr(0.0)) {
  | None => entry.remaining
  | Some(remaining) =>
    let relative = entry.relative == Some(true)
    let {decimals, value} = step(remaining, frame->options, relative)
    let prefix = if relative {
      "+"
    } else if entry.originBasis == Some("scheduled") {
      "~"
    } else {
      ""
    }
    let text = prefix ++ formatNumber(frame->language->Option.getOr("en"), value, decimals)
    switch entry.countdownLabel {
    | Some(label) => label ++ " " ++ text
    | None => text
    }
  }

let progressRange = (entry, options) =>
  switch entry.remainingMs {
  | None => None
  | Some(_) if entry.relative == Some(true) || entry.route == Some("unresolved") => None
  | Some(remaining) if entry.active == Some(true) =>
    Some(max(1.0, entry.durationMs->Option.getOr(remaining)))
  | Some(_) =>
    let selected = options->Option.getOr(timelineOptions.defaults)
    Some(selected.progressSeconds *. 1000.0)
  }
