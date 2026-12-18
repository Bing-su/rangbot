open EncounterDefinition

type element = | @as("fire") Fire | @as("ice") Ice
type seal = {buddy: Null.t<string>, element: Null.t<element>}
type waveTarget = {id: string, name: string}
type state = {waveTarget: Null.t<waveTarget>, coolFlameOnYou: bool, sealAssignment: seal}
type stateContext = {state: state}
type actor = {id: option<string>}
type player = {matches: string => bool}
type world = {actor: string => actor, player: player}
type waveContext = {state: state, world: world, event: targetEvent}
type tetherEvent = {sourceId: string, targetId: string, source: string, target: string}
type tetherContext = {state: state, world: world, event: tetherEvent}
type effect = {effectId: string, targetId: string}
type effectContext = {state: state, world: targetWorld, event: effect}
type markerContext = {state: state, world: targetWorld, event: targetEvent}
external asTargetWorld: world => targetWorld = "%identity"
external evaluate: castOutput => response<markerContext, state> = "%identity"

let boss = "Zurvan"
let cast = castFrom(boss)
let diveStack = evaluate(stack())
let info = {severity: Info}
let emptySeal: seal = {buddy: Null.null, element: Null.null}
let openingCutters = [64, 105, 219, 280]
let laterCutters = [
  617,
  668,
  800,
  851,
  902,
  953,
  1085,
  1136,
  1187,
  1238,
  1370,
  1421,
  2061,
  2112,
  2416,
  2467,
  2680,
  2731,
  3034,
  3247,
  3298,
  4072,
  4112,
  4152,
  4346,
  4488,
  4529,
  4570,
  4765,
  4949,
  10562,
  10863,
  11241,
  11540,
  12343,
  12645,
  13043,
  13348,
  14171,
  14474,
  14872,
  15177,
]

let metalCutter = (id, cutters, suppressMs) => {
  let keys = cutters->Array.map(time => "fight/main/metal-cutter-" ++ Int.toString(time))
  bindTimelineCue({
    id,
    on: {kind: TimelineCue, eventId: Many(keys), beforeMs: 4000.0, suppressMs},
    alert: tankCleaveCue(),
  })
}

let waveWarning = context => {
  let target = classifyTarget(context)
  let alert = switch (target.relation, target.name) {
  | (Self, _) => authoredAlert("waveCannonTarget", ~options={severity: Alarm})
  | (Other, Some(name)) => authoredAlert("avoidWaveCannon", ~options={values: dict{"target": name}})
  | _ => authoredAlert("waveCannon")
  }
  {alerts: [alert]}
}

let demonClaw = ({event, state, world}: waveContext): decision<state> => {
  let id = world.actor(event.targetId).id
  let context: targetContext = {event, world: asTargetWorld(world)}
  let name = classifyTarget(context).name->Option.getOr("")
  let waveTarget = id->Option.map(id => {id, name})->Null.fromOption
  {
    state: {...state, waveTarget},
    alerts: isTarget(context) ? [authoredAlert("demonClawYou")] : [],
  }
}

let guideCannon = ({state, world}: waveContext): decision<state> => {
  let next = {...state, waveTarget: Null.null}
  switch state.waveTarget->Null.toOption {
  | Some(target) if world.player.matches(target.id) => {state: next}
  | Some(target) if target.name != "" => {
      state: next,
      alerts: [
        authoredAlert("global.stackOnPlayer", ~options={values: dict{"player": target.name}}),
      ],
    }
  | _ => {state: next, alerts: [authoredAlert("global.stackMarker")]}
  }
}

let clearFlame = ({state}: stateContext) => {...state, coolFlameOnYou: false}

let guideDive = (context: markerContext): decision<state> =>
  context.state.coolFlameOnYou
    ? {state: {...context.state, coolFlameOnYou: false}}
    : diveStack.evaluate(context)

let guideSeal = ({state}: stateContext): decision<state> => {
  let next = {...state, sealAssignment: emptySeal}
  let assignment = state.sealAssignment
  let alert = switch (assignment.buddy->Null.toOption, assignment.element->Null.toOption) {
  | (Some(buddy), Some(element)) =>
    let message = element == Fire ? "sealFire" : "sealIce"
    authoredAlert(message, ~options={values: dict{"buddy": buddy}})
  | _ => authoredAlert("checkSeal")
  }
  {state: next, alerts: [alert]}
}

let encounter = define({
  id: "ew-trial-zurvan-un",
  zoneId: Zone("485"),
  initialState: () => {waveTarget: Null.null, coolFlameOnYou: false, sealAssignment: emptySeal},
  triggers: [
    metalCutter("opening-metal-cutter", openingCutters, 10000.0),
    metalCutter("later-metal-cutter", laterCutters, 16000.0),
    bindMarker({
      id: "wave-cannon-avoid",
      eventKind: HeadMarker,
      match: {markerId: One("000E")},
      postRun: waveWarning,
    }),
    bindAbility({
      id: "demon-claw",
      eventKind: StartsUsing,
      match: {abilityId: One("857A"), source: boss},
      postRun: demonClaw,
    }),
    bindAbility({
      id: "wave-cannon-stack",
      eventKind: StartsUsing,
      match: {abilityId: One("857B"), source: boss},
      postRun: guideCannon,
    }),
    bindAbility({
      id: "wave-cannon-resolved",
      eventKind: ActionEffect,
      match: {abilityId: One("857B"), source: boss},
      updateState: ({state}: stateContext) => {...state, waveTarget: Null.null},
    }),
    bindMarker({
      id: "flaming-halberd",
      eventKind: HeadMarker,
      match: {markerId: One("002C")},
      condition: isTarget,
      suppressMs: Fixed(1000.0),
      response: spread(),
    }),
    bindMarker({
      id: "demonic-dive",
      eventKind: HeadMarker,
      match: {markerId: One("003E")},
      delayMs: Fixed(1000.0),
      task: {policy: KeepPending, cancelOn: {triggerId: One("cool-flame-boundary")}},
      postRun: guideDive,
    }),
    bindMarker({
      id: "cool-flame",
      eventKind: HeadMarker,
      match: {markerId: One("0017")},
      condition: ({event, world}: markerContext) => isTarget({event, world}),
      updateState: ({state}: markerContext) => {...state, coolFlameOnYou: true},
      alert: authoredAlert("demonicSpread"),
    }),
    bindAbility({
      id: "cool-flame-boundary",
      eventKind: ActionEffect,
      match: {abilityId: Many(["855F", "857E"]), source: boss},
      updateState: clearFlame,
    }),
    cast("biting-halberd", One("8562"), getBehind()),
    cast("tail-end", One("8563"), callout("global.getOut")),
    cast("ciclicle", One("8564"), callout("global.getIn")),
    bindExecution({
      id: "ice-and-fire",
      eventKind: ActionExecution,
      match: {abilityId: One("8561"), source: boss},
      alert: authoredAlert("outsideHitbox"),
    }),
    onCast(
      "meracydian-fear",
      {abilityId: One("856F"), source: "Execrated Wile"},
      lookAwayFromSource(),
    ),
    cast("tyrfing", One("8576"), tankCleave()),
    bindAbility({
      id: "southern-cross-bait",
      eventKind: StartsUsing,
      match: {abilityId: One("8565"), source: boss},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("baitSouthernCross", ~options={severity: Alarm}),
    }),
    bindAbility({
      id: "southern-cross-move",
      eventKind: StartsUsing,
      match: {abilityId: One("8566"), source: boss},
      suppressMs: Fixed(5000.0),
      response: moveAway(),
    }),
    bindTether({
      id: "infinite-tether",
      eventKind: Tether,
      match: {id: Many(["0005", "0008"])},
      condition: ({event, world}: tetherContext) =>
        world.player.matches(event.sourceId) || world.player.matches(event.targetId),
      postRun: ({event, state, world}: tetherContext) => {
        let name = world.player.matches(event.sourceId) ? event.target : event.source
        let buddy = name == "" ? Null.null : Null.make(name)
        let alert =
          name == ""
            ? authoredAlert("tethered")
            : authoredAlert("tetherBuddy", ~options={values: dict{"buddy": name}})
        {state: {...state, sealAssignment: {...state.sealAssignment, buddy}}, alerts: [alert]}
      },
    }),
    bindEffect({
      id: "infinite-debuff",
      eventKind: GainsEffect,
      match: {effectId: Many(["477", "478"])},
      condition: ({event, world}: effectContext) =>
        isTarget({event: {targetId: event.targetId}, world}),
      delayMs: Fixed(2000.0),
      updateState: ({event, state}: effectContext) => {
        ...state,
        sealAssignment: {
          ...state.sealAssignment,
          element: Null.make(event.effectId == "477" ? Fire : Ice),
        },
      },
      postRun: ({state}: effectContext) =>
        switch state.sealAssignment.element->Null.toOption {
        | Some(element) => {
            alerts: [authoredAlert(element == Fire ? "fireOnYou" : "iceOnYou", ~options=info)],
          }
        | None => {}
        },
    }),
    bindAbility({
      id: "broken-seal",
      eventKind: StartsUsing,
      match: {abilityId: One("857D"), source: boss},
      postRun: guideSeal,
    }),
    bindAbility({
      id: "broken-seal-resolved",
      eventKind: ActionEffect,
      match: {abilityId: One("857D"), source: boss},
      updateState: ({state}: stateContext) => {...state, sealAssignment: emptySeal},
    }),
  ],
})
