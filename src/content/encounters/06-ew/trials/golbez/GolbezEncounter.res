open EncounterDefinition

type shadowSet = {directions: array<string>, startedAtMs: float}
type state = {shadows: Null.t<shadowSet>}

type shadowEvent = {abilityId: string}
type shadowsContext = {state: state, event: shadowEvent, nowMs: float}
type stateContext = {state: state}
type targeted = {target: string}
type targetContext = {event: targeted}

let source = "Golbez"
let cast = castFrom(source)
let shadowDirection = matchAbility([("844F", "N"), ("8450", "E"), ("8451", "W"), ("8452", "S")])
// The source has 19.7s from the setup to its following sync, and 92.9s until the next setup.
let shadowSetWindowMs = 30_000.0

let collectShadow = ({state, event, nowMs}: shadowsContext): decision<state> => {
  switch shadowDirection.get(event.abilityId) {
  | Some(direction) =>
    let current =
      state.shadows
      ->Null.toOption
      ->Option.filter(current => nowMs -. current.startedAtMs < shadowSetWindowMs)
    let directions = current->Option.mapOr([], current => current.directions)
    if directions->Array.includes(direction) {
      {}
    } else {
      let directions = [...directions, direction]
      switch directions {
      | [first, second, third, fourth] => {
          state: {shadows: Null.null},
          alerts: [
            authoredAlert(
              "galeSphere",
              ~options={
                severity: Info,
                speechKey: "galeSphereSpeech",
                values: dict{"first": first, "second": second, "third": third, "fourth": fourth},
              },
            ),
          ],
        }
      | _ =>
        let startedAtMs = current->Option.mapOr(nowMs, current => current.startedAtMs)
        {state: {shadows: Null.make({directions, startedAtMs})}}
      }
    }
  | _ => {}
  }
}

let encounter = define({
  id: "ew-trial-golbez",
  zoneId: Zone("474"),
  initialState: () => {shadows: Null.null},
  triggers: [
    onActionExecution(
      "terrastorm",
      {abilityId: One("8463"), source},
      callout("avoidMeteor", ~options={severity: Info}),
      ~suppressMs=1000.0,
    ),
    cast("crescent-blade", One("846B"), getBehind()),
    cast("void-meteor", One("84AC"), tankBuster()),
    cast("binding-cold", One("84B2"), callout("global.bleedAoe", ~options={severity: Info})),
    cast("black-fang", One("8471"), bigAoe()),
    cast(
      "shadow-crescent",
      One("8487"),
      callout("behindThenOut", ~options={speechKey: "behindThenOutSpeech"}),
    ),
    bindExecution({
      id: "gale-sphere",
      eventKind: ActionExecution,
      match: {abilityId: One("844D"), source},
      suppressMs: Fixed(1000.0),
      updateState: (_: stateContext) => {shadows: Null.null},
    }),
    bindExecution({
      id: "gale-sphere-shadows",
      eventKind: ActionExecution,
      match: {abilityId: Many(shadowDirection.keys), source: "Golbez's Shadow"},
      postRun: collectShadow,
    }),
    cast("eventide-fall", One("8482"), callout("global.stackMarker")),
    bindAbility({
      id: "immolating-shade",
      eventKind: StartsUsing,
      match: {abilityId: One("8495"), source},
      alert: authoredAlert("immolatingShade", ~options={speechKey: "immolatingShadeSpeech"}),
      resolve: ({event}: targetContext) => dict{"player": event.target},
    }),
  ],
})
