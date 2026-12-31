open EncounterDefinition

type state = {pendingSable: Null.t<string>}
type threadedTarget = {...ActionExecutions.fields, target: string}
type thread = {state: state, event: threadedTarget}
type threadStart = {event: ActionExecutions.fields}

let empty = () => {pendingSable: Null.null}

let source = "Zeromus"
let cast = castFrom(source)

let encounter = define({
  id: "ew-trial-zeromus",
  zoneId: Zone("490"),
  initialState: empty,
  triggers: [
    onActionExecution(
      "abyssal-nox",
      {abilityId: One("8AF7"), source},
      callout("healToFull"),
      ~suppressMs=5000.0,
    ),
    onActionExecution(
      "abyssal-echoes",
      {abilityId: One("8AF9"), source},
      callout("avoidGlowingCircles", ~options=info),
      ~suppressMs=5000.0,
    ),
    bindExecution({
      id: "sable-thread-start",
      eventKind: ActionExecution,
      match: {abilityId: One("8AEF"), source},
      updateState: ({event}: threadStart) => {
        pendingSable: Null.make(ActionExecutions.actionExecutionKey(event)),
      },
    }),
    bindExecution({
      id: "sable-thread-damage",
      eventKind: ActionExecution,
      match: {abilityId: One("8AEE"), source},
      updateState: _ => empty(),
    }),
    bindAbility({
      id: "sable-thread",
      eventKind: ActionEffect,
      match: {abilityId: One("8AEF"), source, targetIndex: 0},
      condition: ({state, event}: thread) =>
        event.target != "" &&
          state.pendingSable->Null.toOption ==
            Some(ActionExecutions.actionExecutionKey((event :> ActionExecutions.fields))),
      updateState: _ => empty(),
      alert: authoredAlert("sableThread"),
      resolve: ({event}: thread) => dict{"player": event.target},
    }),
    onCast(
      "visceral-whirl-ne",
      {abilityId: One("8AFB")},
      callout("whirlingNE", ~options={severity: Info, speechKey: "whirlingNESpeech"}),
    ),
    cast(
      "visceral-whirl-nw",
      One("8AFE"),
      callout("whirlingNW", ~options={severity: Info, speechKey: "whirlingNWSpeech"}),
    ),
    onHeadMarker("dark-matter", One("016C"), tankBuster()),
    onHeadMarker("spread-markers", Many(["00C5", "0178"]), spread(), ~condition=isTarget),
    cast("fractured-eventide-ne", One("8AF3"), callout("northeast")),
    cast("fractured-eventide-nw", One("8AF4"), callout("northwest")),
    cast("flare", One("8B12"), callout("tower")),
    onActionExecution(
      "flare-hit",
      {abilityId: One("8B12"), source},
      callout("global.getOut", ~options=info),
      ~suppressMs=5000.0,
    ),
    cast("big-bang-and-crunch", Many(["8B03", "8B04"]), aoe()),
    EffectReminder.personal(
      "acceleration-bomb",
      {effectId: One("A61")},
      stopEverything(),
      ~at=BeforeExpiry(3000.0),
    ),
    onHeadMarker("the-dark-beckons", One("0064"), stack()),
    cast("nostalgia", One("8B1A"), bigAoe()),
    onHeadMarker("akh-rhai", One("0017"), callout("akhRhai"), ~condition=isTarget),
  ],
})
