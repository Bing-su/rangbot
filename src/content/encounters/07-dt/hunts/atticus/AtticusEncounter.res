open EncounterDefinition

type state = {yells: array<string>, collectFromMs: float}
type yell = {npcYellId: string}
type ability = {abilityId: string, castTimeMs: float}
type context<'event> = {event: 'event, state: state, nowMs: float}
type breathOrder = {
  sides: (string, string, string),
  opening: array<string>,
  followup: array<string>,
}

@val @scope("Math") external maximum: (float, float) => float = "max"

let source = "Atticus the Primogenitor"
let cast = castFrom(source)
let initialState = () => {yells: [], collectFromMs: 0.0}
let breathWarningDelayMs = 200.0
let castDirections = matchAbility([("985B", "front"), ("985C", "right"), ("985D", "left")])
let breathMatch = {abilityId: Many(castDirections.keys), source}

// Each trio uses distinct dialogue IDs. Two orders can share the opening line.
let orders = [
  {
    sides: ("front", "right", "left"),
    opening: ["41EA", "41EB", "41EC"],
    followup: ["41F9", "41FA", "41FB"],
  },
  {
    sides: ("front", "left", "right"),
    opening: ["41EA", "41ED", "41EE"],
    followup: ["41F9", "41FC", "41FD"],
  },
  {
    sides: ("right", "left", "front"),
    opening: ["41EF", "41F0", "41F1"],
    followup: ["41FE", "41FF", "4200"],
  },
  {
    sides: ("right", "front", "left"),
    opening: ["41EF", "41F2", "41F3"],
    followup: ["41FE", "4201", "4202"],
  },
  {
    sides: ("left", "front", "right"),
    opening: ["41F4", "41F5", "41F6"],
    followup: ["4203", "4204", "4205"],
  },
  {
    sides: ("left", "right", "front"),
    opening: ["41F4", "41F7", "41F8"],
    followup: ["4203", "4206", "4207"],
  },
]

let openingYells = orders->Array.flatMap(order => order.opening)->Set.fromArray
let followupYells = orders->Array.flatMap(order => order.followup)->Set.fromArray
let isBreathYell = id => openingYells->Set.has(id) || followupYells->Set.has(id)

// The second trio's order is relative to the first trio whichever way it starts.
let routes = Map.fromArray([
  ("123", "rotate"),
  ("132", "holdSecondThenFirst"),
  ("213", "holdFirstForTwo"),
  ("231", "holdFirstThenSecond"),
  ("312", "holdSecondThenThird"),
  ("321", "holdFirstThenThird"),
])

let followupRoute = (observed, first, second, third) =>
  switch orders->Array.filter(order =>
    observed->Array.every(id => order.followup->Array.includes(id))
  ) {
  | [{sides: (nextFirst, nextSecond, nextThird)}] =>
    let position = side => side == first ? "1" : side == second ? "2" : side == third ? "3" : ""
    routes->Map.get(position(nextFirst) ++ position(nextSecond) ++ position(nextThird))
  | _ => None
  }

let breathWarning = (yells, firstCast): decision<state> => {
  let observed = yells->Array.filter(id => openingYells->Set.has(id))
  let openings = orders->Array.filter(order => {
    let (first, _, _) = order.sides
    Some(first) == firstCast && observed->Array.every(id => order.opening->Array.includes(id))
  })
  switch openings {
  | [{sides: (first, second, third)}] =>
    let values = dict{"first": first, "second": second, "third": third}
    let followup = yells->Array.filter(id => followupYells->Set.has(id))
    if followup->Array.length == 0 {
      {alerts: [authoredAlert("triple", ~options={durationMs: 9800.0, values})]}
    } else {
      switch followupRoute(followup, first, second, third) {
      | None => {
          diagnostic: InsufficientEvidence,
          alerts: [authoredAlert("openingOnly", ~options={durationMs: 9800.0, values})],
        }
      | Some(key) => {alerts: [authoredAlert(key, ~options={durationMs: 16800.0, values})]}
      }
    }
  | _ => {diagnostic: InsufficientEvidence}
  }
}

let identify = (event: rootEvent) =>
  if event.kind == "NpcYell" {
    event.npcYellId->Option.flatMap(id => isBreathYell(id) ? event.npcId : None)
  } else {
    HuntCasts.identifyActionSource(event)
  }

let collectBreaths = ({state, event, nowMs}: context<yell>) => {
  let id = event.npcYellId
  if nowMs < state.collectFromMs || state.yells->Array.includes(id) || !isBreathYell(id) {
    state
  } else {
    {...state, yells: state.yells->Array.concat([id])}
  }
}

let encounter = HuntCasts.encounter(
  ~id="dt-hunt-atticus",
  ~zones=Zone("4A7"),
  ~rootActor=identify,
  ~initialState,
  [
    cast("intimidation", One("9866"), aoe()),
    cast("pyric-blast", One("9865"), stack()),
    bindYell({
      id: "collect-breaths",
      eventKind: NpcYell,
      match: {npcNameId: "3364"},
      updateState: collectBreaths,
    }),
    bindAbility({
      id: "breath-route",
      eventKind: StartsUsing,
      match: breathMatch,
      delayMs: Fixed(breathWarningDelayMs),
      postRun: ({state, event, nowMs}: context<ability>) => {
        ...breathWarning(state.yells, castDirections.get(event.abilityId)),
        // Late dialogue still belongs to this cast when its impact goes unobserved.
        state: {
          yells: [],
          collectFromMs: nowMs +. maximum(0.0, event.castTimeMs -. breathWarningDelayMs),
        },
      },
    }),
    bindAbility({
      id: "clear-breaths",
      eventKind: ActionEffect,
      match: breathMatch,
      updateState: _ => initialState(),
    }),
  ],
)
