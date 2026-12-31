open EncounterDefinition
module Fight = SouthHornState
module Input = CombatContext
module Compass = CompassGeometry
module Query = PositionQueryFields
module Rules = SouthHornRules
type state = Fight.state
type context = Fight.context

let tablet = "Demon Tablet"
let cometeor = enemy(tablet).casts([("A2E4", Fight.Out), ("A2E5", Fight.InKnockback)])
let centerY = 379.0
let meteorNpcId = 2014582.0
let statueNpcId = 2014581.0
let spawnWindowMs = 250.0
let evidenceDeadlineMs = 500.0
let platform = (y): option<Fight.platform> => y == centerY ? None : Some(y < centerY ? N : S)

let meteorPlatform = (meteors: array<Compass.point>): option<Fight.platform> =>
  switch meteors {
  | [meteor] if Math.abs(meteor.x -. 700.0) < 1.0 =>
    if Math.abs(meteor.y -. 349.0) < 1.0 {
      Some(N)
    } else if Math.abs(meteor.y -. 409.0) < 1.0 {
      Some(S)
    } else {
      None
    }
  | _ => None
  }

let frontRightStatues = [(688.0, 352.0), (712.0, 362.5), (688.0, 395.5), (712.0, 406.0)]
let backLeftStatues = [(688.0, 362.5), (712.0, 370.0), (688.0, 388.0), (712.0, 395.5)]
let near = ({x, y}: Compass.point, (slotX, slotY)) =>
  Math.abs(x -. slotX) < 1.0 && Math.abs(y -. slotY) < 1.0

let statueCorner = point =>
  if frontRightStatues->Array.some(near(point, _)) {
    Some(Fight.FrontRight)
  } else if backLeftStatues->Array.some(near(point, _)) {
    Some(Fight.BackLeft)
  } else {
    None
  }

let statueLayout = statues =>
  if statues->Array.length != 4 {
    None
  } else {
    let corners = statues->Array.filterMap(statueCorner)->Set.fromArray
    corners->Set.size == 1 ? corners->Set.values->Array.fromIterator->Array.get(0) : None
  }

let recentSpawns = (tablet: Fight.tablet, npc, startedAt) =>
  tablet.npcs
  ->Dict.valuesToArray
  ->Array.filter(sample => sample.npc == npc && sample.atMs >= startedAt -. spawnWindowMs)
  ->Array.map((sample): Compass.point => {x: sample.x, y: sample.y})

let meteorSide = (tablet: Fight.tablet, startedAt) => {
  let spawns = recentSpawns(tablet, Fight.Meteor, startedAt)
  spawns->Array.length == 0 ? tablet.meteorSide->Null.toOption : meteorPlatform(spawns)
}

type started = {startedAt: float}
type positionContext = Fight.captured<started>
let captureWindow = ({nowMs}: positionContext) => {startedAt: nowMs}
let requestNpc = (id, nowMs) =>
  Query.npc({
    bnpcId: id,
    notBeforeMs: Math.max(0.0, nowMs -. spawnWindowMs),
    maxAgeMs: evidenceDeadlineMs +. spawnWindowMs,
    timeoutMs: evidenceDeadlineMs,
  })
let receivedPoints = outcome =>
  outcome
  ->Query.positions
  ->Option.map(positions =>
    positions->Array.map((point): Compass.point => {x: point.x, y: point.y})
  )

let findMeteor = bindPositionCastDecision({
  id: "tablet-meteor-position",
  eventKind: StartsUsing,
  match: cometeor.match,
  capture: captureWindow,
  task: {key: _ => "meteor", policy: ReplacePending},
  request: ({nowMs, state}: positionContext) =>
    Option.isNone(meteorSide(state.tablet, nowMs)) ? Some(requestNpc(meteorNpcId, nowMs)) : None,
  guard: ({capture, state}: positionContext) =>
    Some(capture.startedAt) == state.tablet.cometeorAt->Null.toOption,
  postRun: ({query, state}: positionContext) =>
    receivedPoints(query)->Option.map((points): decision<state> => {
      state: {
        ...state,
        tablet: {...state.tablet, meteorSide: meteorPlatform(points)->Null.fromOption},
      },
    }),
})

let findStatues = bindPositionCastDecision({
  id: "tablet-statue-position",
  eventKind: StartsUsing,
  match: {source: tablet, abilityId: One("A2E9")},
  updateState: ({nowMs, state}: positionContext) => {
    ...state,
    tablet: {
      ...state.tablet,
      statueSummonAt: Null.make(nowMs),
      statueCorner: Null.null,
      towers: Null.null,
    },
  },
  capture: captureWindow,
  task: {key: _ => "statues", policy: ReplacePending},
  request: ({nowMs, state}: positionContext) =>
    Option.isNone(statueLayout(recentSpawns(state.tablet, Fight.Statue, nowMs)))
      ? Some(requestNpc(statueNpcId, nowMs))
      : None,
  guard: ({capture, state}: positionContext) =>
    Some(capture.startedAt) == state.tablet.statueSummonAt->Null.toOption,
  postRun: ({query, state}: positionContext) =>
    receivedPoints(query)->Option.map((points): decision<state> => {
      state: {
        ...state,
        tablet: {...state.tablet, statueCorner: statueLayout(points)->Null.fromOption},
      },
    }),
})

let npcKind = (event: Fight.event): option<Fight.tabletNpc> =>
  switch MemoryFields.memoryNpcId(event->Fight.asMemory) {
  | Some("1EBD76") => Some(Meteor)
  | Some("1EBD75") => Some(Statue)
  | _ => None
  }

let tabletStatueAndMeteorSpawn_condition = ({event, state}: context) =>
  state.tablet.npcs->Dict.has(event.id) || (event.change == "Add" && Option.isSome(npcKind(event)))
let tabletStatueAndMeteorSpawn_postRun = ({event, state, nowMs}: context): Rules.result => {
  let kind = event.change == "Add" ? npcKind(event) : None
  let npcs = switch (kind, MemoryFields.memoryPosition(event->Fight.asMemory)) {
  | (Some(npc), Some({x, y})) =>
    Input.collect(state.tablet.npcs, event.id, {Fight.x, y, npc, atMs: nowMs})
  | _ => Input.remove(state.tablet.npcs, event.id)
  }
  Some({state: {...state, tablet: {...state.tablet, npcs}}})
}
let tabletStatueCorner_postRun = ({state, nowMs}: context): decision<state> => {
  let spawns = recentSpawns(state.tablet, Fight.Statue, nowMs -. evidenceDeadlineMs)
  let corner =
    spawns->Array.length == 4 ? statueLayout(spawns) : state.tablet.statueCorner->Null.toOption
  switch corner {
  | None => Rules.insufficient
  | Some(corner) => {
      state: {...state, tablet: {...state.tablet, statueCorner: Null.make(corner)}},
      alerts: [
        authoredAlert(
          Fight.statueKey(corner) ++ "Later",
          ~options={severity: Info, durationMs: 21000.0},
        ),
      ],
    }
  }
}

let rules = [
  bindMemory({
    id: "tablet-statue-and-meteor-spawn",
    eventKind: CombatantMemory,
    match: {change: Many(["Add", "Remove"])},
    condition: tabletStatueAndMeteorSpawn_condition,
    postRun: tabletStatueAndMeteorSpawn_postRun,
  }),
  findMeteor,
  findStatues,
  bindAbility({
    id: "tablet-statue-corner",
    eventKind: StartsUsing,
    match: {source: tablet, abilityId: One("A2E9")},
    delayMs: Fixed(evidenceDeadlineMs),
    postRun: tabletStatueCorner_postRun,
  }),
]
