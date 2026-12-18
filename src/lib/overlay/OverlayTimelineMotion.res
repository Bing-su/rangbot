module Motion = OverlayRowMotion

type canvas = OverlayCanvas.canvas

type status = OverlayTimelineStatus.status
type notice = {signal: Motion.signal, at: float}
type state = {
  key: string,
  at: float,
  rows: Map.t<string, Motion.movingRow>,
  exits: Map.t<string, Motion.movingRow>,
  status: status,
  mutable nextChange: float,
  notices: Map.t<string, notice>,
}

type stateCache
@new external createCache: unit => stateCache = "WeakMap"
@send external lookup: (stateCache, canvas) => option<state> = "get"
@send external store: (stateCache, canvas, state) => unit = "set"
@send external clear: (stateCache, canvas) => unit = "delete"
@get external status: OverlayPreview.frame => option<status> = "timelineStatus"
@get external renderAt: OverlayPreview.frame => option<float> = "renderAtMs"
@get external positioning: OverlayPreview.frame => option<bool> = "positioning"
@get external density: OverlayPreview.frame => string = "timelineDensity"
type timelineSize = {height: float}
type surfaceSizes = {timeline: timelineSize}
@get external sizes: OverlayPreview.frame => surfaceSizes = "surfaceSizes"

@val @scope("Number") external infinity: float = "POSITIVE_INFINITY"
@val @scope("Math") external minimum: (float, float) => float = "min"
@val @scope("Math") external maximum: (float, float) => float = "max"
@val @scope("Math") external absolute: float => float = "abs"
type cacheKey = (string, float, float, option<string>, string, string)
@val @scope("JSON") external encodeKey: cacheKey => string = "stringify"
type correctionFormat = {signDisplay: string, maximumFractionDigits: int}
@send external localizeSeconds: (float, string, correctionFormat) => string = "toLocaleString"
@new external copyNotices: Map.t<string, notice> => Map.t<string, notice> = "Map"
let states = createCache()
let noticeMs = 2000.0
let historyMs = TimelineCompletions.historyMs

let captureNotices = (state, previous: status, language) => {
  let {status, at: now} = state
  status.signals->Array.forEach(signal => {
    let changed = switch previous.signals->Array.find(prior => prior.id == signal.id) {
    | None => true
    | Some(prior) =>
      prior.icon != signal.icon ||
      prior.confirmedOption != signal.confirmedOption ||
      prior.iteration != signal.iteration ||
      prior.persistent != signal.persistent
    }
    if changed {
      state.notices->Map.set(signal.id, {signal, at: now})
    }
  })
  switch (previous.originMs, status.originMs) {
  | (Some(before), Some(after))
    if status.clockKey == previous.clockKey && absolute(before -. after) >= 750.0 =>
    let seconds = localizeSeconds(
      (before -. after) /. 1000.0,
      language,
      {
        signDisplay: "always",
        maximumFractionDigits: 1,
      },
    )
    state.notices->Map.set(
      "sync",
      {
        signal: {
          id: "sync",
          label: status.synchronizationLabel->String.replace("{time}", seconds),
          icon: CombatIcon.Clock,
        },
        at: now,
      },
    )
  | _ => ()
  }
  state.notices->Map.forEachWithKey((notice, id) => {
    let obsolete = id != "sync" && !(status.signals->Array.some(signal => signal.id == id))
    if obsolete || now -. notice.at >= noticeMs {
      state.notices->Map.delete(id)->ignore
    }
  })
}

let transitionSource = (row: TimelineChoiceLayout.row, id, previous, selected) =>
  switch previous {
  | None => None
  | Some(previous) =>
    let exact = switch previous.rows->Map.get(id) {
    | Some(_) as row => row
    | None => previous.exits->Map.get(id)
    }
    switch (exact, row.entry.transitionId) {
    | (None, Some(transitionId))
      if selected->Map.size > 0 && row.entry.route != Some("unresolved") =>
      previous.rows
      ->Map.values
      ->Iterator.find(moving => {
        let candidate = moving.Motion.row
        candidate.optionKey->Option.mapOr(false, key => selected->Map.has(key)) &&
          candidate.entry.transitionId == Some(transitionId)
      })
    | _ => exact
    }
  }

let confirmedOptions = (status: status, previous: option<status>) => {
  let selections = Map.make()
  status.signals->Array.forEach(signal =>
    signal.confirmedOption->Option.forEach(key => {
      let alreadySelected =
        previous->Option.mapOr(
          false,
          previous => previous.signals->Array.some(prior => prior.confirmedOption == Some(key)),
        )
      if !alreadySelected {
        selections->Map.set(key, signal)
      }
    })
  )
  selections
}

type pastRow = {label: string, age: float, opacity: float}
type shownNotice = {signal: Motion.signal, highlight: float}
type timelineMotion = {
  rows: array<Motion.shownRow>,
  past: array<pastRow>,
  notices: array<shownNotice>,
  commit: unit => unit,
}

external asShownRows: array<TimelineChoiceLayout.row> => array<Motion.shownRow> = "%identity"

let moveRows = (state: state, previous, rows, transition: Motion.transition, selected) => {
  let consumed = Set.make()
  let shown = rows->Array.map((row: TimelineChoiceLayout.row) =>
    switch row.entry.id {
    | None => Motion.asShownRow({...row, top: row.top})
    | Some(id) =>
      let source = transitionSource(row, id, previous, selected)
      source->Option.forEach(moving => consumed->Set.add(moving))
      let moving = Motion.retargetRow(row, source, transition)
      state.rows->Map.set(id, moving)
      let shown = Motion.shownRow(moving, transition.now, transition.width)
      // Confirmed mechanics keep their live label and time visible during entry.
      row.entry.route != Some("unresolved") && row.entry.kind == Some("event")
        ? {...shown, opacity: 1.0}
        : shown
    }
  )
  (shown, consumed)
}

let removeRows = (state: state, previous: state, consumed, duration, selections) => {
  let {status, at: now} = state
  let remove = (moving: Motion.movingRow, id) => {
    let visible = state.rows->Map.has(id) || consumed->Set.has(moving)
    if !visible && duration > 0.0 && Option.isNone(status.completed->Dict.get(id)) {
      let selection =
        moving.row.optionKey->Option.flatMap(key => selections->Option.flatMap(Map.get(_, key)))
      let exit = Motion.exitRow(moving, now, duration, selection)
      if now -. exit.at < exit.duration {
        state.exits->Map.set(id, exit)
      }
    }
  }
  previous.rows->Map.forEachWithKey(remove)
  previous.exits->Map.forEachWithKey(remove)
}

let recentRows = (state: state, duration, offset, slots) =>
  if slots == 0 {
    []
  } else {
    let past =
      state.status.completed
      ->Dict.toArray
      ->Array.filterMap(((id, item)) => {
        let age = item.age +. offset
        if state.rows->Map.has(id) || age >= historyMs {
          None
        } else {
          let opacity = duration == 0.0 ? 0.65 : 0.65 *. minimum(1.0, (historyMs -. age) /. 400.0)
          Some({label: item.label, age, opacity})
        }
      })
    past->Array.sort((left, right) => Float.compare(left.age, right.age))
    past->Array.slice(~end=slots)
  }

let visibleNotices = (state: state, duration) => {
  let now = state.at
  let ordered = state.notices->Map.values->Array.fromIterator
  ordered->Array.sort((left, right) => Float.compare(right.at, left.at))
  let notices = ordered->Array.map(({signal, at}: notice) => {
    signal,
    highlight: duration > 0.0 ? minimum(1.0, (noticeMs -. (now -. at)) /. 400.0) : 0.0,
  })
  state.status.signals->Array.forEach(signal => {
    if signal.persistent == Some(true) && !(state.notices->Map.has(signal.id)) {
      notices->Array.push({signal, highlight: 0.0})
    }
  })
  notices
}

let createMotionState = (key, at, status, previous: option<state>): state => {
  key,
  at,
  rows: Map.make(),
  exits: Map.make(),
  nextChange: infinity,
  notices: switch previous {
  | None => Map.make()
  | Some(previous) => copyNotices(previous.notices)
  },
  status,
}

let finishMotion = (state: state, pastSlots, duration, offset) => {
  let now = state.at
  let past = recentRows(state, duration, offset, pastSlots)
  let notices = visibleNotices(state, duration)
  state.notices->Map.forEach(notice => {
    let expires = notice.at +. noticeMs
    let fadeAt = expires -. 400.0
    state.nextChange = minimum(state.nextChange, duration == 0.0 ? expires : maximum(now, fadeAt))
  })
  past->Array.forEach(({age}) => {
    state.nextChange = minimum(state.nextChange, now +. minimum(100.0, historyMs -. age))
    if duration > 0.0 && age >= historyMs -. 400.0 {
      state.nextChange = now
    }
  })
  (past, notices)
}

let composeRows = (state: state, previous, rows, transition: Motion.transition, structure) => {
  let {now, width, minimumTop, duration} = transition
  let selections = confirmedOptions(state.status, previous->Option.map(previous => previous.status))
  let (shown, consumed) = moveRows(state, previous, rows, transition, selections)
  Motion.settleRows(state.rows, shown, transition)
  let exits = []
  previous->Option.forEach(previous => {
    removeRows(state, previous, consumed, duration, structure ? Some(selections) : None)
    state.exits->Map.forEachWithKey((moving, id) => {
      let exit = Motion.shownRow(moving, now, width)
      if exit.top < minimumTop || shown->Array.some(row => Motion.overlaps(row, exit, width)) {
        state.exits->Map.delete(id)->ignore
      } else {
        exits->Array.push(exit)
      }
    })
  })
  exits->Array.concat(shown)
}

let staticPlan = (canvas, rows): timelineMotion => {
  rows: asShownRows(rows),
  past: [],
  notices: [],
  commit: () => states->clear(canvas),
}

let planMotion = (canvas, frame, rows, width, pastSlots, minimumTop): timelineMotion =>
  switch (renderAt(frame), status(frame), OverlayPreview.timelineKey(frame)) {
  | (Some(renderAtMs), Some(status), Some(timelineKey)) if positioning(frame) != Some(true) =>
    let options =
      frame->OverlayCountdown.options->Option.getOr(OverlayCountdown.timelineOptions.defaults)
    let key = encodeKey((
      timelineKey,
      width,
      sizes(frame).timeline.height,
      OverlayCountdown.language(frame),
      density(frame),
      options.motion,
    ))
    let previous = states->lookup(canvas)->Option.filter(stored => stored.key == key)
    let playback = OverlayClock.playback(frame)
    // A seek changes the key. Between seeks the sampled playback clock can only advance.
    let now = switch playback {
    | None => renderAtMs
    | Some(playback) =>
      maximum(
        previous->Option.mapOr(0.0, state => state.at),
        playback.positionMs +. OverlayClock.playbackAdvance(Some(playback), renderAtMs),
      )
    }
    let state = createMotionState(key, now, status, previous)
    if options.structure {
      // A seek, resize or new encounter establishes the baseline.
      previous->Option.forEach(previous =>
        captureNotices(state, previous.status, frame->OverlayCountdown.language->Option.getOr("en"))
      )
    } else {
      state.notices->Map.clear
    }
    let duration = Motion.durationFor(options.motion)
    let transition: Motion.transition = {
      now,
      width,
      minimumTop: minimumTop->Option.getOr(0.0),
      duration,
      reduced: options.motion == "reduced",
      firstFrame: Option.isNone(previous),
    }
    let displayed = composeRows(state, previous, rows, transition, options.structure)
    let (past, notices) = finishMotion(
      state,
      pastSlots->Option.getOr(OverlayCountdown.timelineOptions.defaults.history),
      duration,
      frame->OverlayClock.timeOffset->Option.getOr(0.0),
    )

    // The live surface scheduler expects a performance.now() deadline.
    state.nextChange = switch playback {
    | Some({playing: false}) => infinity
    | _ => renderAtMs +. (state.nextChange -. now)
    }
    {
      commit: () => states->store(canvas, state),
      rows: displayed,
      past,
      notices,
    }
  | _ => staticPlan(canvas, rows)
  }

let timelineMotionDeadline = canvas =>
  states->lookup(canvas)->Option.mapOr(infinity, s => s.nextChange)

let timelineMotionActive = (canvas, now) =>
  states
  ->lookup(canvas)
  ->Option.mapOr(false, state =>
    state.exits->Map.size > 0 ||
    now >= state.nextChange ||
    Option.isSome(
      state.rows->Map.values->Iterator.find(moving => Motion.rowMotionActive(moving, state.at)),
    )
  )
