open EncounterScenario
module Author = EncounterDefinition
module F = LightHeavyweightFixture

type state = {offerings: int}
let state = offerings => {offerings: offerings}
let cue = (id, eventId, condition, ~beforeMs=?, ~suppressMs=?, message) =>
  Author.bindTimelineCue({
    id,
    eventId,
    ?beforeMs,
    ?suppressMs,
    condition,
    alert: Author.authoredAlert(message),
  })
let offering = (frame: Author.timelineContext<state>) =>
  frame.state->Option.map(value => value.offerings)->Option.getOrThrow
let definition: Author.definition<state> = {
  id: "conditional-cues",
  zoneId: Zone("51F"),
  initialState: () => state(20),
  triggers: [
    Author.bindEffect({
      id: "offering",
      eventKind: GainsEffect,
      match: {effectId: One("24A")},
      updateState: _ => state(35),
    }),
    Author.bindEffect({
      id: "delayed-offering",
      eventKind: GainsEffect,
      match: {effectId: One("3FA")},
      delayMs: Fixed(1000.0),
      postRun: _ => {state: state(35)},
    }),
    cue("opening-cue", One("opening"), frame => offering(frame) == 20, "opening"),
    cue(
      "low-cue",
      Many(["first", "second"]),
      frame => offering(frame) < 35,
      ~beforeMs=1000.0,
      "low",
    ),
    cue(
      "high-cue",
      Many(["first", "second"]),
      frame => offering(frame) >= 35,
      ~beforeMs=1000.0,
      ~suppressMs=10000.0,
      "high",
    ),
  ],
}
let timeline = `timeline 2 "Conditional cues" {
  start Ability id=A000
  event opening 0 name=Opening
  event first 4 name=First
  event second 6 name=Second
}`
let messages = "[messages]\nopening = 'Opening'\nlow = 'Low'\nhigh = 'High'"
let entry = EncounterCompiler.compileEncounter(
  Author.compilerInput(definition),
  Some(timeline),
  {en: messages, ko: messages},
)
let boss = F.boss("Boss")
let begin = () => {
  let run = Driver.create(
    {encounter: EncounterCompiler.unknown(entry.encounter)},
    "conditional-cues",
    None,
    None,
  )
  run.next(F.zone(1.0, "51F"))->ignore
  let started = run.log(100.0, Input.action("A000", boss, None))
  (run, started)
}
let gain = id => Input.gain(id, boss, boss, Some("23"), None)
let alert = (frame: SessionFrame.t, messageKey, dueMs) =>
  partial(frame.alerts, [{"messageKey": messageKey, "dueMs": dueMs}])

Vitest.verify(
  "uses each cue deadline's committed encounter state without suppressing later eligible cues",
  () => {
    let (run, started) = begin()
    alert(started, "opening", 100.0)
    alert(run.log(3500.0, gain("24A")), "low", 3100.0)
    partial(
      run.upcoming(),
      [{"id": "first", "remainingMs": 600.0}, {"id": "second", "remainingMs": 2600.0}],
    )
    alert(run.tick(5100.0), "high", 5100.0)
  },
)

[false, true]->Array.forEach(intermediate =>
  Vitest.verify(
    `uses committed delayed state across a sparse tick (intermediate tick ${Bool.toString(
        intermediate,
      )})`,
    () => {
      let (run, _) = begin()
      run.log(150.0, gain("3FA"))->ignore
      if intermediate {
        run.tick(1150.0)->ignore
      }
      alert(run.tick(3500.0), "high", 3100.0)
    },
  )
)

[3100.0, 3500.0]->Array.forEach(tickAt =>
  Vitest.verify(
    `evaluates the cue before a scheduled update at the same deadline (tick ${Driver.text(
        tickAt,
      )})`,
    () => {
      let (run, _) = begin()
      run.log(2100.0, gain("3FA"))->ignore
      alert(run.tick(tickAt), "low", 3100.0)
      alert(run.tick(5100.0), "high", 5100.0)
    },
  )
)
