module Source = TimelineParser

type options = {title: string, start?: string, wipe?: string}
type repeated = {
  startMs: float,
  everyMs: float,
  events: array<Source.event>,
  terminal: Source.event,
  head: Source.event,
}
type lowered = {
  rows: array<Source.row>,
  start: Source.event,
  wipe: option<Source.event>,
  opening: array<Source.event>,
  loop: option<repeated>,
}
type result = {timeline: option<lowered>, diagnostics: array<Source.diagnostic>}
type loopResult = {loop: option<repeated>, diagnostics: array<Source.diagnostic>}

external location: Source.row => StaticSource.location = "%identity"
external eventLocation: Source.event => StaticSource.location = "%identity"

let diagnose = (location: StaticSource.location, reason, implementation): Source.diagnostic => {
  path: location.path,
  line: location.line,
  reason,
  implementation,
}

let signalFields = (row: Source.event) =>
  row.signal->Option.mapOr(Dict.make(), signal => signal.fields)
let sameBoundary = (left: Source.event, right: Source.event) => {
  let leftFields = signalFields(left)->Dict.toArray
  let rightFields = signalFields(right)
  left.name == right.name &&
  left.durationMs == right.durationMs &&
  left.visible == right.visible &&
  left.beforeMs == right.beforeMs &&
  left.afterMs == right.afterMs &&
  left.signal->Option.map(signal => signal.kind) ==
    right.signal->Option.map(signal => signal.kind) &&
  leftFields->Array.length == rightFields->Dict.keysToArray->Array.length &&
  leftFields->Array.every(((key, values)) =>
    rightFields
    ->Dict.get(key)
    ->Option.mapOr(false, other => Array.equal(values, other, (a, b) => a == b))
  )
}

let jumpToStart = (event: Source.event) =>
  switch event.jump {
  | Some({kind: Jump, target: Time(0.0)}) => true
  | _ => false
  }
let lifecycleEvent = (events: array<Source.event>, id, wipe) => {
  let candidates =
    events->Array.filter(event =>
      event.atMs == 0.0 &&
      Option.isSome(event.signal) &&
      !event.visible &&
      event.durationMs == 0.0 && (wipe ? jumpToStart(event) : Option.isNone(event.jump))
    )
  switch id {
  | Some(id) => candidates->Array.find(event => event.id == id)
  | None =>
    // Only the explicit lifecycle protocol can establish an automatic boundary.
    let matches = candidates->Array.filter(event =>
      switch event.signal {
      | Some(signal) if wipe && signal.kind == "ActorControl" =>
        switch signal.fields->Dict.get("command") {
        | Some(["4000000F"]) => true
        | _ => false
        }
      | Some(signal) if !wipe && signal.kind == "InCombat" =>
        switch signal.fields->Dict.get("inGameCombat") {
        | Some(["1"]) => true
        | _ => false
        }
      | _ => false
      }
    )
    matches->Array.length == 1 ? matches->Array.get(0) : None
  }
}

let signalEnd = (event: Source.event) =>
  max(
    event.atMs +. event.durationMs,
    Option.isNone(event.signal) ? event.atMs : event.atMs +. event.afterMs,
  )

let loopDestination = (rows, target) =>
  switch target {
  | Source.Time(atMs) => Some(atMs)
  | Label(name) =>
    let labels = rows->Array.filterMap(row =>
      switch row {
      | Source.Marker(marker) if marker.name == name => Some(marker.atMs)
      | _ => None
      }
    )
    labels->Array.length == 1 ? labels->Array.get(0) : None
  }
let lowerLoop = (rows, events: array<Source.event>, terminal: Source.event): loopResult => {
  let unmatched = () => {
    loop: None,
    diagnostics: [
      diagnose(
        eventLocation(terminal),
        "Only a terminal forced backward jump with one equivalent destination event can become a loop.",
        "Build explicit branch/merge or phase decisions for conditional/nonterminal jumps; preserve both timed fallback and observed jump behavior. Do not flatten arbitrary control flow.",
      ),
    ],
  }
  let destination = switch terminal.jump {
  | Some({kind: ForceJump, target})
    if events
    ->Array.get(events->Array.length - 1)
    ->Option.mapOr(false, event => event === terminal) =>
    rows->loopDestination(target)
  | _ => None
  }
  switch destination {
  | None => unmatched()
  | Some(destination) =>
    let candidates =
      events->Array.filter(event => event.atMs == destination && sameBoundary(event, terminal))
    switch candidates {
    | [_] if destination >= terminal.atMs => {
        loop: None,
        diagnostics: [
          diagnose(
            eventLocation(terminal),
            "The forced jump must move backward to an existing event.",
            "Provide a reviewed phase/branch representation for a forward or unresolved destination.",
          ),
        ],
      }
    | [head] =>
      // Activate one authored tick before the head's window to keep the scope ready.
      let padding = Option.isNone(head.signal) ? 100.0 : head.beforeMs +. 100.0
      let startMs = destination -. padding
      let everyMs = terminal.atMs -. destination
      let opening = events->Array.filter(row => row.atMs < destination)
      let body = events->Array.filter(row => row.atMs >= destination && row !== terminal)
      let unsafe =
        opening
        ->Array.find(row => signalEnd(row) >= startMs)
        ->Option.orElse(
          body->Array.find(row =>
            signalEnd(row) >= startMs +. everyMs ||
              (Option.isSome(row.signal) && row.atMs -. row.beforeMs < startMs)
          ),
        )
      if startMs < 0.0 || Option.isSome(unsafe) {
        {
          loop: None,
          diagnostics: [
            diagnose(
              eventLocation(unsafe->Option.getOr(terminal)),
              "No quiet iteration seam preserves all event durations and sync windows.",
              "Choose a different reviewed boundary or extend portable loop synchronization across iterations with regression tests. Never truncate a sync window or duration to force a loop to fit.",
            ),
          ],
        }
      } else {
        {loop: Some({startMs, everyMs, events: body, terminal, head}), diagnostics: []}
      }
    | _ => unmatched()
    }
  }
}

let timelineFrom = (rows, start, wipe, active): result => {
  let jumps = active->Array.filter((event: Source.event) => Option.isSome(event.jump))
  switch jumps {
  | [] => {timeline: Some({rows, start, wipe, opening: active, loop: None}), diagnostics: []}
  | [terminal] =>
    let result = lowerLoop(rows, active, terminal)
    switch result.loop {
    | Some(loop) => {
        timeline: Some({
          rows,
          start,
          wipe,
          opening: active->Array.filter((event: Source.event) => event.atMs < loop.head.atMs),
          loop: Some(loop),
        }),
        diagnostics: [],
      }
    | None => {timeline: None, diagnostics: result.diagnostics}
    }
  | _ =>
    let terminal = jumps->Array.get(0)->Option.getOrThrow
    {
      timeline: None,
      diagnostics: [
        diagnose(
          eventLocation(terminal),
          "Multiple control-flow jumps require a reviewed graph transformation.",
          "Represent choices and shared follow-ups with KDL branches/merges and evidence-backed discriminators; add separate route replays before extending lowering.",
        ),
      ],
    }
  }
}

let lowerTimeline = (parsed: Source.parsed, options: options): result =>
  if parsed.diagnostics->Array.length > 0 {
    {timeline: None, diagnostics: parsed.diagnostics}
  } else {
    let events = parsed.rows->Array.filterMap(row =>
      switch row {
      | Source.Event(_) => Some(Source.event(row))
      | _ => None
      }
    )
    let start = lifecycleEvent(events, options.start, false)
    let wipe = lifecycleEvent(events, options.wipe, true)
    switch start {
    | Some(start) if Option.isNone(options.wipe) || Option.isSome(wipe) =>
      let active =
        events->Array.filter(event => !(wipe->Option.mapOr(false, wipe => event === wipe)))
      timelineFrom(parsed.rows, start, wipe, active)
    | _ =>
      let location =
        parsed.rows->Array.get(0)->Option.map(location)->Option.getOr({path: "timeline", line: 1})
      {
        timeline: None,
        diagnostics: [
          diagnose(
            location,
            "Lifecycle decisions must identify hidden zero-time syncs; wipe must be a normal jump to zero.",
            "Select start/wipe event IDs with --start/--wipe, or author lifecycle manually. Automatic selection requires a unique explicit InCombat start or ActorControl reset.",
          ),
        ],
      }
    }
  }
