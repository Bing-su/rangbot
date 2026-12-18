open EncounterDefinition
module Data = JeunoState

type snapshot = {heading: CompassGeometry.logCoordinate}
type breathStart = {state: Data.state, event: ActionExecutions.fields}
type breathEvent = {...ActionExecutions.fields, sourceSnapshot: snapshot}
type breathContext = {state: Data.state, event: breathEvent}

let boss = "Fafnir The Forgotten"
let cast = castFrom(boss)

let breathMatch: executionMatch = {source: boss, abilityId: One("9F6E")}
let clearBreath = (state: Data.state) => {...state, breath: Null.null}

let captureBreath = ({state, event}: breathContext): decision<Data.state> => {
  // Only the action snapshot has the new heading. A second target may fill a blank.
  switch state.breath->Null.toOption {
  | Some(breath)
    if breath.direction == Null.null &&
      breath.key == ActionExecutions.actionExecutionKey((event :> ActionExecutions.fields)) =>
    switch event.sourceSnapshot.heading {
    | CompassGeometry.Blank(_) => {diagnostic: InsufficientEvidence}
    | Measured(heading) =>
      let safe = CompassGeometry.direction8(CompassGeometry.headingBearingRadians(heading))
      {state: {...state, breath: Null.make({...breath, direction: Null.make(safe)})}}
    }
  | _ => {}
  }
}

let touchdown = ({state}: Data.stateContext): decision<Data.state> => {
  let options = Data.alertFor(7000.0)
  let cue = switch state.breath
  ->Null.toOption
  ->Option.flatMap(breath => breath.direction->Null.toOption) {
  | None => authoredAlert("global.getOut", ~options)
  | Some(safeDir) =>
    authoredAlert(
      "fafnir-touchdown.outAtDirection",
      ~options={...options, values: dict{"safeDir": safeDir}},
    )
  }
  {state: clearBreath(state), alerts: [cue]}
}

let rules = [
  cast("fafnir-dark-matter-blast", One("9F96"), aoe(~options={durationMs: 3000.0}, ())),
  cast(
    "fafnir-spike-flail",
    One("A09A"),
    callout("common.goFront", ~options=Data.alertFor(7000.0)),
  ),
  bindAbility({
    id: "fafnir-dragon-breath-call",
    eventKind: StartsUsing,
    match: asCastMatch(breathMatch),
    updateState: ({state}: Data.stateContext) => clearBreath(state),
    alert: authoredAlert("common.getUnder", ~options=Data.infoFor(7000.0)),
  }),
  bindExecution({
    id: "fafnir-dragon-breath-start",
    eventKind: ActionExecution,
    match: breathMatch,
    updateState: ({state, event}: breathStart) => {
      ...state,
      breath: Null.make({
        Data.key: ActionExecutions.actionExecutionKey(event),
        direction: Null.null,
      }),
    },
  }),
  bindAbility({
    id: "fafnir-dragon-breath-store",
    eventKind: ActionEffect,
    match: asCastMatch(breathMatch),
    postRun: captureBreath,
  }),
  bindAbility({
    id: "fafnir-touchdown",
    eventKind: StartsUsing,
    match: {source: boss, abilityId: One("A09C")},
    postRun: touchdown,
  }),
  cast(
    "fafnir-baleful-breath",
    One("9BF2"),
    callout("common.stackMarker", ~options=Data.alertFor(7000.0)),
  ),
  onHeadMarker(
    "fafnir-horrid-roar-spread",
    One("01F3"),
    spread(~options={durationMs: 3000.0}, ()),
    ~condition=isTarget,
  ),
  cast(
    "fafnir-absolute-terror",
    One("9F8D"),
    callout("global.sides", ~options=Data.alertFor(5000.0)),
  ),
  cast(
    "fafnir-winged-terror",
    One("9F8F"),
    callout("common.middle", ~options=Data.alertFor(5000.0)),
  ),
  cast(
    "fafnir-hurricane-wing-raidwide",
    One("9F71"),
    callout("fafnir-hurricane-wing-raidwide.outerFirst", ~options=Data.infoFor(7000.0)),
  ),
  cast(
    "fafnir-hurricane-wing-outer-ring",
    One("9F78"),
    callout("fafnir-hurricane-wing-outer-ring.outerFirst", ~options=Data.infoFor(5000.0)),
  ),
  cast(
    "fafnir-hurricane-wing-inner-ring",
    One("9F7D"),
    callout("fafnir-hurricane-wing-inner-ring.outerFirst", ~options=Data.infoFor(5000.0)),
  ),
  bindAbility({
    id: "sprinkler-mysterious-light",
    eventKind: StartsUsing,
    match: {source: "Sprinkler", abilityId: One("A2C3")},
    suppressMs: Fixed(1000.0),
    condition: Data.otherCaster,
    alert: authoredAlert("common.lookAwayFromTarget", ~options=Data.alertFor(3000.0)),
    resolve: Data.sourceName,
  }),
  onCast(
    "despot-scrapline-storm",
    {source: "Despot", abilityId: One("9ECA")},
    callout("common.outThenIn", ~options=Data.infoFor(3000.0)),
  ),
  bindAbility({
    id: "despot-panzerfaust",
    eventKind: StartsUsing,
    match: {source: "Despot", abilityId: One("A2E2")},
    condition: Data.canInterrupt,
    alert: authoredAlert("common.interruptTarget", ~options=Data.alertFor(3000.0)),
    resolve: Data.sourceName,
  }),
]->Array.concat(
  JeunoCleave.rules(
    ~id="fafnir-sharp-spike",
    ~source=boss,
    ~abilityId="9F97",
    ~markerId="0156",
    ~durationMs=6500.0,
    ~field={
      read: state => state.spike,
      write: (state, spike) => {...state, spike},
    },
    ~onClose=clearBreath,
    (),
  ),
)
