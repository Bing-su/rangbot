open EncounterDefinition
module Fight = DancingGreenSavageState
type state = Fight.state
type context = Fight.context
type order = {order: string, next: Null.t<string>}

let alphaMerge = (duration, next): order => {
  // Alpha is 40.5, 25.5, 25.5 and 30.5 seconds, or each is 2.5 seconds shorter.
  if duration >= 35000.0 {
    {order: "third", next: Null.make("first")}
  } else if duration >= 27500.0 {
    {order: "fourth", next: Null.null}
  } else {
    let next = next->Null.toOption
    {
      order: next->Option.getOr("unknown"),
      next: next == Some("first") ? Null.make("second") : Null.null,
    }
  }
}

let betaMerge = duration => {
  // Beta is 45.5, 30.5, 20.5 and 25.5 seconds, or each is 2.5 seconds shorter.
  if duration >= 40000.0 {
    "fourth"
  } else if duration >= 27000.0 {
    "second"
  } else if duration >= 22000.0 {
    "third"
  } else {
    "first"
  }
}

// Initial durations are 23.5 or 31.5 seconds in Disco 1 and 9 or 19 seconds in Disco 2.
let firstDiscoDurationMs = 21000.0
let firstDisco = (context: context) =>
  context.event.durationMs >= firstDiscoDurationMs && Fight.personal(context)
let secondDisco = (context: context) =>
  context.event.durationMs < firstDiscoDurationMs && Fight.personal(context)
let cleanseDelay = ({event}: context) => ReactionTiming.remaining(event.durationMs, 5000.0)

let warnBurn = ({event}: context): decision<state> =>
  if event.durationMs >= firstDiscoDurationMs {
    {
      alerts: [
        authoredAlert(
          event.durationMs < 25000.0 ? "shortBurn" : "longBurn",
          ~options={severity: Info, durationMs: 7000.0},
        ),
      ],
    }
  } else {
    {
      alerts: [
        authoredAlert(
          event.durationMs < 14000.0 ? "cleanse" : "bait",
          ~options={durationMs: 9000.0},
        ),
      ],
    }
  }

let remindBurn = ({event}: context): decision<state> => {
  alerts: [
    authoredAlert(event.durationMs < 14000.0 ? "bait" : "cleanse", ~options={durationMs: 8000.0}),
  ],
}

let mergeAlert = (order, durationMs) =>
  authoredAlert("mergeOrder." ++ order, ~options={severity: Info, durationMs})
let warnAlpha = (context: context): decision<state> => {
  let {state, event} = context
  let merge = alphaMerge(event.durationMs, state.nextAlphaMerge)
  let next = {...state, nextAlphaMerge: merge.next}
  if Fight.personal(context) {
    {state: next, alerts: [mergeAlert(merge.order, event.durationMs)]}
  } else {
    {state: next}
  }
}
let warnBeta = ({event}: context): decision<state> => {
  alerts: [mergeAlert(betaMerge(event.durationMs), event.durationMs)],
}

let rules = [
  bindEffect({
    id: "burn-first",
    eventKind: GainsEffect,
    match: {effectId: One("116D")},
    condition: Fight.personal,
    postRun: warnBurn,
  }),
  bindEffect({
    id: "burn-cleanse",
    eventKind: GainsEffect,
    match: {effectId: One("116D")},
    condition: firstDisco,
    delayMs: Computed(cleanseDelay),
    alert: authoredAlert("cleanse", ~options={countdownMs: 5000.0}),
  }),
  bindEffect({
    id: "burn-second",
    eventKind: GainsEffect,
    match: {effectId: One("116D")},
    condition: secondDisco,
    delayMs: Fixed(11000.0),
    postRun: remindBurn,
  }),
  bindEffect({
    id: "wavelength-alpha-order",
    eventKind: GainsEffect,
    match: {effectId: One("116E")},
    postRun: warnAlpha,
  }),
  bindEffect({
    id: "wavelength-beta-order",
    eventKind: GainsEffect,
    match: {effectId: One("116F")},
    condition: Fight.personal,
    postRun: warnBeta,
  }),
  bindEffect({
    id: "wavelength-reminder",
    eventKind: GainsEffect,
    match: {effectId: Many(["116E", "116F"])},
    condition: Fight.personal,
    delayMs: Computed(cleanseDelay),
    alert: authoredAlert("merge"),
  }),
]
