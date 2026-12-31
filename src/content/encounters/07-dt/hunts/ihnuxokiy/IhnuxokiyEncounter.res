open EncounterDefinition

let boss = enemy("Ihnuxokiy")
module Machine = Mechanic.Timed
let stocks = boss.casts([("9B62", "out"), ("9B63", "in")])

let smog = Mechanic.rule({
  id: "smog-with-stock",
  on: boss.casts([("9B94", ())]),
  at: AfterStart(2000.0),
  read: Mechanic.latestExecution(stocks),
  consume: OnAttempt,
  decide: ((_, attack)) => {
    let options: calloutOptions = {
      durationMs: 10500.0,
      values: dict{"stock": attack->Option.getOr("unknown")},
    }
    {
      alerts: [authoredAlert("smogSequence", ~options)],
      diagnostic: ?(attack->Option.isNone ? Some(InsufficientEvidence) : None),
    }
  },
})

type march = {side?: string}
type marchEvent =
  First(string, float) | Side(string, float) | Sequence(string, float) | Reminder(string)
let emptyMarch = (): march => {}
let remainingWholeSecondsMs = (durationMs, leadMs) =>
  ReactionTiming.remaining(Math.floor(durationMs /. 1000.0) *. 1000.0, leadMs)

let remind = (state: march, side): Machine.decision<march, marchEvent> => {
  let options: calloutOptions = {severity: Info, durationMs: 4000.0, values: dict{"side": side}}
  {
    localState: state.side == Some(side) ? emptyMarch() : state,
    alerts: [authoredAlert("marchSide", ~options)],
  }
}

let reactMarch = (state: march, message, _): Machine.decision<march, marchEvent> =>
  switch message {
  | First(first, duration) => {timers: [After(200.0, Sequence(first, duration))]}
  | Side(side, duration) =>
    let delay = remainingWholeSecondsMs(duration, 4000.0)
    if delay == 0.0 {
      remind(emptyMarch(), side)
    } else {
      {localState: {side: side}, timers: [After(delay, Reminder(side))]}
    }
  | Reminder(side) => remind(state, side)
  | Sequence(first, duration) =>
    let second = state.side->Option.getOr("unknown")
    let options: calloutOptions = {
      severity: Info,
      durationMs: remainingWholeSecondsMs(duration, 200.0),
      values: dict{"first": first, "second": second},
    }
    {alerts: [authoredAlert("marchSequence", ~options)]}
  }

let marchStep = (id, steps: matchTable<string>, message) =>
  Machine.gain({effectId: Many(steps.keys)}, id, (_, event, world) =>
    world.player.matches(Some(event.targetId))
      ? Now(message(steps.require(event.effectId), event.durationMs))
      : Ignore
  )

let march = Machine.make(
  ~id="march",
  ~initial=emptyMarch,
  ~react=reactMarch,
  [
    marchStep("march-first", DawntrailMarch.longitudinal, (step, duration) => First(
      step,
      duration,
    )),
    marchStep("march-side", DawntrailMarch.lateral, (step, duration) => Side(step, duration)),
  ],
)
let encounter = HuntCasts.encounter(
  ~id="dt-hunt-ihnuxokiy",
  ~zones=Zone("4A4"),
  ~rootActor=HuntCasts.identifyActionSource,
  [
    boss.cast("smog-first", ["9B5D"], callout("global.getBehind", ~options={durationMs: 8000.0})),
    smog,
    march,
  ],
)
