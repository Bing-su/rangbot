open EncounterDefinition
module H = MechanicHandler
module Driver = EncounterDriver
module Input = CombatInputFixture

// Keep the existing handler and scheduling contract. Fix only the local type
// before the compiler sees the rule body.

type scope<'s> = {
  on: 'event 'match 'kind 'warning. (
    H.rule<'s, 'event, 'match, 'kind, 'warning> => H.handler<'s>,
    H.rule<'s, 'event, 'match, 'kind, 'warning>,
  ) => H.handler<'s>,
}
let withState = (~id, ~initial: unit => 's, define: scope<'s> => array<H.handler<'s>>) =>
  H.make(~id, ~initial, define({on: (install, rule) => install(rule)}))

type countdown = {remaining: float}
let start = () => {remaining: 0.0}
type stacks = {remaining: int}
let empty = (): stacks => {remaining: 0}

let rules = [
  withState(~id="duration", ~initial=start, m => [
    m.on(
      Mechanic.cast,
      {
        match: {abilityId: One("1234")},
        condition: ({localState}) => localState.remaining == 0.0,
        delayMs: Fixed(100.0),
        postRun: ({localState}) =>
          localState.remaining == 3000.0 ? {alerts: [authoredAlert("remembered")]} : {},
      },
    ),
    m.on(
      Mechanic.gain,
      {
        match: {effectId: One("E22")},
        collect: ({event}: H.context<_, gainInput>) => {remaining: event.durationMs},
      },
    ),
    Mechanic.resetOnExecution({abilityId: One("1235")}),
  ]),
  withState(~id="stacks", ~initial=empty, m => [
    m.on(
      Mechanic.gain,
      {
        match: {effectId: One("E22")},
        collect: ({localState}) => {remaining: localState.remaining + 1},
      },
    ),
    m.on(
      Mechanic.cast,
      {
        match: {abilityId: One("1234")},
        condition: ({localState}) => localState.remaining == 1,
        postRun: _ => {alerts: [authoredAlert("one")]},
      },
    ),
  ]),
]

Vitest.verify(
  "one owner resets without changing the other, even with identical field names",
  () => {
    let definition: definition<unit> = {id: "owners", zoneId: Zone("123"), triggers: rules}
    let catalog = "[messages]\nremembered='Remembered'\none='One'"
    let compiled = EncounterCompiler.compileEncounter(
      compilerInput(definition),
      None,
      {en: catalog, ko: catalog},
    )
    let d = Driver.create({encounter: Replay.raw(compiled.encounter)}, "owners", None, None)
    d.next(Driver.wire({"kind": "zoneSnapshot", "elapsedMs": 0, "zoneId": "123"}))->ignore
    let log = (time, line) => d.log(time, line)->ignore
    let boss: Input.actor = {id: "40000001", name: "Boss"}
    let player: Input.actor = {id: "10000001", name: "Player"}
    let cast = Input.cast("1234", boss, None, None)
    let gain = Input.gain("E22", boss, player, None, Some(3.0))
    // A read-only rule runs first. Its delayed decision sees the intervening collection.
    log(1.0, cast)
    log(10.0, gain)
    d.tick(101.0)->ignore
    log(110.0, cast)
    log(120.0, Input.action("1235", boss, None))
    log(130.0, cast)
    log(140.0, gain)
    d.tick(230.0)->ignore
    LogTest.equal(d.failures, [])
    LogTest.equal(
      d.alerts->Array.map(a => (a.messageKey, a.dueMs)),
      [("remembered", 101.0), ("one", 110.0), ("one", 130.0), ("remembered", 230.0)],
    )
  },
)
