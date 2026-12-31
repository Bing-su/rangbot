open EncounterDefinition
module Fight = R5sState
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

type burn = ShortBurn | LongBurn | CleanseThenBait | BaitThenCleanse
type burnContext = EffectReminder.context<unit>

// Disco 1 lasts 23.5 or 31.5 seconds. Disco 2 lasts 9 or 19 seconds.
let burnPattern = durationMs =>
  if durationMs < 14000.0 {
    CleanseThenBait
  } else if durationMs < 21000.0 {
    BaitThenCleanse
  } else if durationMs < 25000.0 {
    ShortBurn
  } else {
    LongBurn
  }

let burnReminderDelay = ({event}: burnContext) =>
  switch burnPattern(event.durationMs) {
  | ShortBurn | LongBurn => ReactionTiming.remaining(event.durationMs, 5000.0)
  | CleanseThenBait | BaitThenCleanse => 11000.0
  }

let warnBurn = ({event}: burnContext): decision<unit> => {
  let preview: calloutOptions = {severity: Info, durationMs: 7000.0}
  let alert = switch burnPattern(event.durationMs) {
  | ShortBurn => authoredAlert("shortBurn", ~options=preview)
  | LongBurn => authoredAlert("longBurn", ~options=preview)
  | CleanseThenBait => authoredAlert("cleanse", ~options={durationMs: 9000.0})
  | BaitThenCleanse => authoredAlert("bait", ~options={durationMs: 9000.0})
  }
  {alerts: [alert]}
}

let remindBurn = (context: burnContext): decision<unit> => {
  let alerts = switch burnPattern(context.event.durationMs) {
  // The frog bait follows the cleanse, even when the burn is already gone.
  | CleanseThenBait => [authoredAlert("bait", ~options={durationMs: 8000.0})]
  | _ if !EffectReminder.isActive(context) => []
  | BaitThenCleanse => [authoredAlert("cleanse", ~options={durationMs: 8000.0})]
  | ShortBurn | LongBurn => [authoredAlert("cleanse", ~options={countdownMs: 5000.0})]
  }
  {alerts: alerts}
}

let mergeAlert = (order, durationMs) =>
  authoredAlert("mergeOrder." ++ order, ~options={severity: Info, durationMs})
type alphaProgress = {next: Null.t<string>}
let warnAlpha = (
  {localState, event, world}: Mechanic.context<alphaProgress, Fight.event>,
): Mechanic.decision<alphaProgress> => {
  let merge = alphaMerge(event.durationMs, localState.next)
  let alerts = world.player.matches(Some(event.targetId))
    ? [mergeAlert(merge.order, event.durationMs)]
    : []
  {localState: {next: merge.next}, alerts}
}
let warnBeta = ({event}: targetedEffectContext): decision<unit> => {
  alerts: [mergeAlert(betaMerge(event.durationMs), event.durationMs)],
}

let burn: effectMatch = {effectId: One("116D")}
let alpha = "116E"
let beta = "116F"
let rules = [
  bindEffect({
    id: "burn-first",
    eventKind: GainsEffect,
    match: burn,
    condition: EffectReminder.isTarget,
    postRun: warnBurn,
  }),
  bindEffect({
    id: "burn-reminder",
    eventKind: GainsEffect,
    match: burn,
    condition: EffectReminder.isTarget,
    delayMs: Computed(burnReminderDelay),
    task: EffectReminder.replaceOnRefresh(),
    postRun: remindBurn,
  }),
  Mechanic.make(
    ~id="wavelength-alpha-order",
    ~initial=() => {next: Null.null},
    [Mechanic.gain({match: {effectId: One(alpha)}, postRun: warnAlpha})],
  ),
  bindEffect({
    id: "wavelength-beta-order",
    eventKind: GainsEffect,
    match: {effectId: One(beta)},
    condition: isEffectTarget,
    postRun: warnBeta,
  }),
  EffectReminder.personal(
    "wavelength-reminder",
    {effectId: Many([alpha, beta])},
    callout("merge"),
    ~at=BeforeExpiry(5000.0),
  ),
]
