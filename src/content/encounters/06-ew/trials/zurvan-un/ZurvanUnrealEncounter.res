open EncounterDefinition

type element = | @as("fire") Fire | @as("ice") Ice
type seal = {expiresAtMs: float, buddy: Null.t<string>, element: Null.t<element>}
type waveTarget = {id: string, name: string}
type state = {waveTarget: Null.t<waveTarget>, coolFlameOnYou: bool, sealAssignment: seal}
type stateContext = {nowMs: float, state: state}
type world = targetWorld
type waveContext = {state: state, world: world, event: Responses.target}
type tetherEvent = {sourceId: string, targetId: string, source: string, target: string}
type tetherContext = {nowMs: float, state: state, world: world, event: tetherEvent}
type effect = {effectId: string, targetId: string}
type effectContext = {nowMs: float, state: state, world: targetWorld, event: effect}
type markerContext = {state: state, world: targetWorld, event: targetEvent}
type diveContext = {state: state, world: targetWorld, event: Responses.target}

let boss = "Zurvan"
let cast = castFrom(boss)
let diveStack = Responses.responses.stack(None)
let emptySeal: seal = {expiresAtMs: 0.0, buddy: Null.null, element: Null.null}
// Broken Seal resolves within 45s. If both signals are lost, expire before
// the next Infinite Fire/Ice assignment (at least 66s between rounds).
let currentSeal = (state, nowMs) =>
  nowMs < state.sealAssignment.expiresAtMs
    ? state.sealAssignment
    : {...emptySeal, expiresAtMs: nowMs +. 60000.0}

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
    eventId: Many(keys),
    beforeMs: 4000.0,
    suppressMs,
    alert: tankCleaveCue(),
  })
}

let waveWarning = context => {
  let target = classifyTarget(context)
  let alert = switch (target.relation, target.name) {
  | (Self, _) => authoredAlert("waveCannonTarget", ~options=alarm)
  | (Other, Some(name)) => authoredAlert("avoidWaveCannon", ~options={values: dict{"target": name}})
  | _ => authoredAlert("waveCannon")
  }
  {alerts: [alert]}
}

let demonClaw = ({event, state, world}: waveContext): decision<state> => {
  let id = world.actor(Some(event.targetId)).id
  let context: Responses.context<Responses.target> = {event, world}
  let name = classifyTarget(context).name->Option.getOr("")
  let waveTarget = id->Option.map(id => {id, name})->Null.fromOption
  {
    state: {...state, waveTarget},
    alerts: Responses.isYou(context) ? [authoredAlert("demonClawYou")] : [],
  }
}

let guideCannon = ({state, world}: waveContext): decision<state> => {
  let next = {...state, waveTarget: Null.null}
  switch state.waveTarget->Null.toOption {
  | Some(target) if world.player.matches(Some(target.id)) => {state: next}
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

let guideDive = (context: diveContext): decision<state> =>
  context.state.coolFlameOnYou
    ? {state: {...context.state, coolFlameOnYou: false}}
    : diveStack.evaluate({world: context.world, event: context.event})->responseDecision

let guideSeal = ({state, nowMs}: stateContext): decision<state> => {
  let next = {...state, sealAssignment: emptySeal}
  let assignment = currentSeal(state, nowMs)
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
    bindExecution({
      id: "wave-cannon-resolved",
      eventKind: ActionExecution,
      match: {abilityId: One("857B"), source: boss},
      updateState: ({state}: stateContext) => {...state, waveTarget: Null.null},
    }),
    onHeadMarker("flaming-halberd", One("002C"), spread(), ~condition=isTarget, ~suppressMs=1000.0),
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
    bindExecution({
      id: "cool-flame-boundary",
      eventKind: ActionExecution,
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
    onCast(
      "southern-cross-bait",
      {abilityId: One("8565"), source: boss},
      callout("baitSouthernCross", ~options=alarm),
      ~suppressMs=1000.0,
    ),
    onCast(
      "southern-cross-move",
      {abilityId: One("8566"), source: boss},
      moveAway(),
      ~suppressMs=5000.0,
    ),
    bindTether({
      id: "infinite-tether",
      eventKind: Tether,
      match: {id: Many(["0005", "0008"])},
      condition: ({event, state, world, nowMs}: tetherContext) =>
        currentSeal(state, nowMs).buddy == Null.null &&
          (world.player.matches(Some(event.sourceId)) ||
          world.player.matches(Some(event.targetId))),
      postRun: ({event, state, world, nowMs}: tetherContext) => {
        let name = world.player.matches(Some(event.sourceId)) ? event.target : event.source
        let buddy = name == "" ? Null.null : Null.make(name)
        let alert =
          name == ""
            ? authoredAlert("tethered")
            : authoredAlert("tetherBuddy", ~options={values: dict{"buddy": name}})
        {state: {...state, sealAssignment: {...currentSeal(state, nowMs), buddy}}, alerts: [alert]}
      },
    }),
    bindEffect({
      id: "infinite-debuff",
      eventKind: GainsEffect,
      match: {effectId: Many(["477", "478"])},
      condition: ({event, state, world, nowMs}: effectContext) =>
        currentSeal(state, nowMs).element == Null.null &&
          isTarget({event: {targetId: event.targetId}, world}),
      delayMs: Fixed(2000.0),
      task: {cancelOn: {triggerId: Many(["broken-seal", "broken-seal-resolved"])}},
      updateState: ({event, state, nowMs}: effectContext) => {
        ...state,
        sealAssignment: {
          ...currentSeal(state, nowMs),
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
    bindExecution({
      id: "broken-seal-resolved",
      eventKind: ActionExecution,
      match: {abilityId: One("857D"), source: boss},
      updateState: ({state}: stateContext) => {...state, sealAssignment: emptySeal},
    }),
  ],
})
