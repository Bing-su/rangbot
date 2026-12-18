open EncounterDefinition
module Position = ActorPositionEvidence

type state = {firstHead: Null.t<string>, blobs: int}
type stateContext = {state: state}
type npc = {id: string}
type npcContext = {event: npc, state: state}
type world = {actorPosition: Position.read}
type headContext = {event: npc, state: state, world: world}
type castPosition = {x: float}
type positionContext = {event: castPosition}
type launch = {effectId: string, targetId: string, count: string}
type effectContext = {event: launch, world: targetWorld}
type coil = {abilityId: string}
type coilContext = {event: coil}

let boss = "Lindwurm"
let cast = castFrom(boss)
let info = {severity: Info}
let tiles = ["outW", "inW", "inE", "outE"]
let projection = Map.fromArray([
  ("408", "front"),
  ("409", "right"),
  ("40A", "back"),
  ("40B", "left"),
])
let phaseTwoCancellation = {cancelOn: {triggerId: One("phase-two")}}
let initialState = () => {firstHead: Null.null, blobs: 0}

let tileAt = x =>
  if x < 90.0 {
    "outW"
  } else if x < 100.0 {
    "inW"
  } else if x < 110.0 {
    "inE"
  } else {
    "outE"
  }

let headCall = (first, second) => {
  let options = {...info, durationMs: 7000.0}
  if first->String.startsWith("out") && second->String.startsWith("out") {
    authoredAlert("middle", ~options)
  } else if first->String.endsWith("E") && second->String.endsWith("E") {
    authoredAlert("west", ~options)
  } else if first->String.endsWith("W") && second->String.endsWith("W") {
    authoredAlert("east", ~options)
  } else {
    switch tiles->Array.filter(tile => tile != first && tile != second) {
    | [first, second] =>
      authoredAlert("tiles", ~options={...options, values: dict{"first": first, "second": second}})
    | _ => JsError.throwWithMessage("Expected two safe head lanes")
    }
  }
}

let collectHeads = ({event, state, world}: headContext): option<decision<state>> => {
  let secondId = event.id
  switch state.firstHead->Null.toOption {
  | None => Some({state: {...state, firstHead: Null.make(secondId)}})
  | Some(firstId) if firstId == secondId => None
  | Some(firstId) =>
    let next = {...state, firstHead: Null.null}
    let first = Position.available(world.actorPosition, firstId, 30000.0)
    let second = Position.available(world.actorPosition, secondId, 30000.0)
    switch (first, second) {
    | (Some(first), Some(second)) =>
      Some({state: next, alerts: [headCall(tileAt(first.x), tileAt(second.x))]})
    | _ => Some({state: next, diagnostic: InsufficientEvidence})
    }
  }
}

let targetsPlayer = ({event, world}: effectContext) =>
  isTarget({event: {targetId: event.targetId}, world})

// Collect every matching animation. Suppression only limits the announcement.
let burstBlob: extraControlMatch = {category: One("019D"), param1: One("10"), param2: One("20")}
let isBlob = ({event}: npcContext) => EncounterActors.isNpc(event.id)

let encounter = define({
  id: "dt-raid-r12n",
  zoneId: Zone("52E"),
  initialState,
  resetOn: [actorControlReset(One("4000000F"))],
  triggers: [
    bindActorControl({
      id: "phase-two",
      eventKind: ActorControl,
      match: {command: One("80000027"), data0: One("10"), data1: One("02"), data2: One("330A")},
      updateState: _ => initialState(),
    }),
    bindMarker({
      id: "feral-stack",
      eventKind: HeadMarker,
      match: {markerId: One("005D")},
      response: stack(~options={durationMs: 5100.0}, ()),
    }),
    bindMarker({
      id: "buster",
      eventKind: HeadMarker,
      match: {markerId: One("0158")},
      condition: isTarget,
      response: tankBuster({durationMs: 5100.0}),
    }),
    bindMarker({
      id: "feral-spread",
      eventKind: HeadMarker,
      match: {markerId: One("0178")},
      condition: isTarget,
      suppressMs: Fixed(1000.0),
      response: spread(~options={...info, durationMs: 5000.0}, ()),
    }),
    bindMarker({
      id: "lysis-spread",
      eventKind: HeadMarker,
      match: {markerId: One("008B")},
      condition: isTarget,
      suppressMs: Fixed(1000.0),
      response: spread(),
    }),
    cast("fixer", One("B494"), aoe(~options={durationMs: 4700.0}, ())),
    cast("bloodshed-west", One("B465"), callout("east", ~options={durationMs: 7600.0})),
    cast("bloodshed-east", One("B466"), callout("west", ~options={durationMs: 7600.0})),
    bindCastExtra({
      id: "reach",
      eventKind: StartsUsingExtra,
      match: {id: One("B46D")},
      postRun: ({event}: positionContext) => {
        let key = event.x < 100.0 ? "west" : "east"
        {alerts: [authoredAlert(key, ~options={durationMs: 10300.0})]}
      },
    }),
    bindExtraControl({
      id: "burst-blobs-collect",
      eventKind: ActorControlExtra,
      match: burstBlob,
      condition: isBlob,
      updateState: ({state}: npcContext) => {...state, blobs: state.blobs + 1},
    }),
    bindExtraControl({
      id: "burst-blobs",
      eventKind: ActorControlExtra,
      match: burstBlob,
      condition: isBlob,
      task: phaseTwoCancellation,
      delayMs: Fixed(300.0),
      suppressMs: Fixed(1000.0),
      postRun: ({state}: npcContext) => {
        let launch = state.blobs < 3
        let key = launch ? "launchAway" : "moveAway"
        {
          state: launch ? state : {...state, blobs: 0},
          alerts: [authoredAlert(key, ~options={...info, durationMs: 6600.0})],
        }
      },
    }),
    bindExtraControlDecision({
      id: "wyrm-heads",
      eventKind: ActorControlExtra,
      match: {category: One("0197"), param1: One("11D3")},
      postRun: collectHeads,
    }),
    bindEffect({
      id: "launch",
      eventKind: GainsEffect,
      match: {effectId: Many(["128B", "128C"])},
      condition: targetsPlayer,
      postRun: ({event}: effectContext) => {
        let key = event.effectId == "128B" ? "forward" : "back"
        {alerts: [authoredAlert(key, ~options={...info, durationMs: 7000.0})]}
      },
    }),
    bindAbility({
      id: "coil",
      eventKind: ActionEffect,
      match: {abilityId: Many(["B11B", "B11C"]), source: boss},
      delayMs: Fixed(3000.0),
      task: phaseTwoCancellation,
      postRun: ({event}: coilContext) => {
        let direction = event.abilityId == "B11B" ? "NW" : "SE"
        {
          alerts: [
            authoredAlert("coil", ~options={durationMs: 6100.0, values: dict{"dir": direction}}),
          ],
        }
      },
    }),
    bindCountedEffect({
      id: "projection",
      eventKind: GainsEffect,
      match: {effectId: One("808"), count: Many(["408", "409", "40A", "40B"])},
      condition: targetsPlayer,
      postRun: ({event}: effectContext) =>
        switch projection->Map.get(event.count) {
        | None => {diagnostic: InsufficientEvidence}
        | Some(direction) => {
            alerts: [
              authoredAlert(
                "projection",
                ~options={...info, durationMs: 7000.0, values: dict{"dir": direction}},
              ),
            ],
          }
        },
    }),
    cast("splattershed", Many(["B9BD", "B9C0", "BBE0"]), aoe()),
    onActionEffect(
      "fission",
      {abilityId: One("B478"), source: boss},
      callout("fission", ~options={...info, durationMs: 6000.0}),
    ),
    bindAbility({
      id: "mindless-flesh",
      eventKind: StartsUsing,
      match: {
        abilityId: Many(["BBD8", "BBD9", "BBDA", "BBDB", "BBDC", "BBDD", "BBDE"]),
        source: boss,
      },
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("lines", ~options=info),
    }),
    bindCastExtra({
      id: "mindless-flesh-huge",
      eventKind: StartsUsingExtra,
      match: {id: One("BBDF")},
      delayMs: Fixed(9000.0),
      postRun: ({event}: positionContext) => {
        let key = event.x < 100.0 ? "east" : "west"
        {alerts: [authoredAlert(key, ~options={...info, durationMs: 6800.0})]}
      },
    }),
  ],
})
