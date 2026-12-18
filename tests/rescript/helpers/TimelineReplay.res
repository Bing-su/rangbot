type input = {kind: string, atMs: float, signals: array<TimelineSignal.observation>}
external raw: input => unknown = "%identity"

type replay = (
  TimelineState.frame,
  float,
  option<string>,
  option<dict<string>>,
) => TimelineState.frame

let advance: replay = (frame, atMs, kind, fields) => {
  let signals =
    kind->Option.mapOr([], kind => [
      ({kind, fields: fields->Option.getOr(Dict.make())}: TimelineSignal.observation),
    ])
  TimelineRuntime.step(frame, raw({kind: "advance", atMs, signals}), None)
}
