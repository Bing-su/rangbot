open EncounterDefinition
module Data = JeunoState

type snapshot = {heading: CompassGeometry.logCoordinate}
type breathEvent = {sourceSnapshot: snapshot}
type breathContext = {state: Data.state, event: breathEvent}

let boss = "Fafnir The Forgotten"
let cast = castFrom(boss)
let directions = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]

let captureBreath = ({state, event}: breathContext): decision<Data.state> => {
  // The action snapshot has the new heading. The cast can retain the previous one.
  switch event.sourceSnapshot.heading {
  | CompassGeometry.Blank(_) => {
      state: {...state, dragonBreathDirection: Null.null},
      diagnostic: InsufficientEvidence,
    }
  | Measured(heading) =>
    let direction = Math.round(4.0 -. 4.0 *. heading /. CompassGeometry.pi)
    let index = Float.mod(Float.mod(direction, 8.0) +. 8.0, 8.0)
    let safe = if index >= 0.0 && index < 8.0 {
      directions->Array.get(Float.toInt(index))->Null.fromOption
    } else {
      Null.null
    }
    {state: {...state, dragonBreathDirection: safe}}
  }
}

let touchdown = ({state}: Data.stateContext): decision<Data.state> => {
  let options = Data.alertFor(7000.0)
  let cue = switch state.dragonBreathDirection->Null.toOption {
  | None => authoredAlert("global.getOut", ~options)
  | Some(safeDir) =>
    authoredAlert(
      "fafnir-touchdown.outAtDirection",
      ~options={...options, values: dict{"safeDir": safeDir}},
    )
  }
  {alerts: [cue]}
}

let rules = [
  cast("fafnir-dark-matter-blast", One("9F96"), aoe(~options={durationMs: 3000.0}, ())),
  cast(
    "fafnir-spike-flail",
    One("A09A"),
    callout("common.goFront", ~options=Data.alertFor(7000.0)),
  ),
  cast(
    "fafnir-dragon-breath-call",
    One("9F6E"),
    callout("common.getUnder", ~options=Data.infoFor(7000.0)),
  ),
  bindAbility({
    id: "fafnir-dragon-breath-store",
    eventKind: ActionEffect,
    match: {source: boss, abilityId: One("9F6E")},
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
  bindMarker({
    id: "fafnir-sharp-spike-collect",
    eventKind: HeadMarker,
    match: {markerId: One("0156")},
    updateState: ({state, event}: Data.targetMarkerContext) => {
      ...state,
      spikeTargets: state.spikeTargets->Array.concat([event.targetId]),
    },
  }),
  bindAbility({
    id: "fafnir-sharp-spike-call",
    eventKind: StartsUsing,
    match: {source: boss, abilityId: One("9F97")},
    delayMs: Fixed(500.0),
    postRun: ({state, world}: Data.playerContext) => {
      state: {...state, spikeTargets: [], dragonBreathDirection: Null.null},
      alerts: [
        Data.cleaveWarning(
          world,
          state.spikeTargets,
          "fafnir-sharp-spike-call.avoidCleave",
          6500.0,
        ),
      ],
    },
  }),
  bindMarker({
    id: "fafnir-horrid-roar-spread",
    eventKind: HeadMarker,
    match: {markerId: One("01F3")},
    condition: isTarget,
    response: spread(~options={durationMs: 3000.0}, ()),
  }),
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
]
