open EncounterDefinition
module Fight = SildihnState
module Input = CombatContext
module Compass = CompassGeometry
type context = Fight.context
type state = Fight.state

let gladiator = "Gladiator of Sil'dih"
let visage = "Hateful Visage"
let info = {severity: Info}
let fateSquares = [
  "outsideNW",
  "outsideNNW",
  "outsideNNE",
  "outsideNE",
  "outsideWNW",
  "insideNW",
  "insideNE",
  "outsideENE",
  "outsideWSW",
  "insideSW",
  "insideSE",
  "outsideESE",
  "outsideSW",
  "outsideSSW",
  "outsideSSE",
  "outsideSE",
]

let rushRoute = (first: Fight.mirage, second: Fight.mirage) => {
  let firstOnLeft = first.y < -268.0 == (first.x > second.x)
  let (left, right) = firstOnLeft ? (first.line, second.line) : (second.line, first.line)
  if left == right || first.x == second.x {
    None
  } else {
    Some(
      switch (left, right) {
      | (3, 1) => "rushLeft3Line"
      | (3, _) => "rushLeft3Right2"
      | (1, 3) => "rushRight3Line"
      | (_, 3) => "rushRight3Left2"
      | (2, _) => "rushLeft2Line"
      | _ => "rushRight2Line"
      },
    )
  }
}

let struckSquares = (x, y, heading, silver) => {
  let direction = Input.direction4(
    Compass.headingBearingRadians(heading) +. (silver ? Compass.pi : 0.0),
  )
  if x == -35.0 {
    let row = Float.toInt(Compass.round((y +. 286.0) /. 10.0))
    switch direction {
    | "W" if row >= 0 && row <= 3 => [row * 4, row * 4 + 1]
    | "E" if row >= 0 && row <= 3 => [row * 4 + 2, row * 4 + 3]
    | _ => []
    }
  } else if y == -271.0 {
    let column = Float.toInt(Compass.round((x +. 50.0) /. 10.0))
    switch direction {
    | "N" if column >= 0 && column <= 3 => [column, column + 4]
    | "S" if column >= 0 && column <= 3 => [column + 8, column + 12]
    | _ => []
    }
  } else {
    []
  }
}

let visageGrid = (beams: dict<Fight.beams>) => {
  let beams = beams->Dict.valuesToArray

  // An incomplete set of the four gold and silver beam pairs can make a covered tile look safe.
  if (
    beams->Array.length != 4 ||
      !(beams->Array.every(beam => Option.isSome(beam.gold) && Option.isSome(beam.silver)))
  ) {
    None
  } else {
    let gold = Array.make(~length=16, 0.0)
    let silver = Array.make(~length=16, 0.0)
    let hits = (tiles, index) => tiles->Array.get(index)->Option.getOr(0.0)
    let increment = (tiles, index) => tiles->Array.set(index, hits(tiles, index) +. 1.0)
    beams->Array.forEach(beam => {
      beam.gold->Option.forEach(cells => cells->Array.forEach(increment(gold, _)))
      beam.silver->Option.forEach(cells => cells->Array.forEach(increment(silver, _)))
    })
    Some((gold, silver))
  }
}

let cursePreview = (state: Fight.gladiator, spreadFirst, playerId) => {
  let options: calloutOptions = {severity: Info, durationMs: 10000.0}
  switch (state.lingering, state.echo->Null.toOption) {
  | (true, _) =>
    authoredAlert(spreadFirst ? "curseSpreadThenBait" : "curseBaitThenSpread", ~options)
  | (_, Some(echo)) if Some(echo.id) == playerId =>
    authoredAlert(spreadFirst ? "curseSpreadThenSelf" : "curseSelfThenSpread", ~options)
  | (_, Some(echo)) =>
    authoredAlert(
      spreadFirst ? "curseSpreadThenPlayer" : "cursePlayerThenSpread",
      ~options={...options, values: dict{"player": echo.name}},
    )
  | _ => authoredAlert(spreadFirst ? "curseSpreadThenStack" : "curseStackThenSpread", ~options)
  }
}

let clearMirage = (state: state) => {...state, gladiator: {...state.gladiator, mirage: Null.null}}
let rushOfMight_postRun = firstRush =>
  ({state, event}: context): decision<state> => {
    let line = firstRush->Array.indexOf(event.abilityId) + 1
    switch Input.point(event.x, event.y) {
    | Some(point) if line > 0 =>
      let mirage: Fight.mirage = {line, x: point.x, y: point.y}
      switch state.gladiator.mirage->Null.toOption {
      | None => {state: {...state, gladiator: {...state.gladiator, mirage: Null.make(mirage)}}}
      | Some(previous) =>
        let alerts =
          rushRoute(previous, mirage)->Option.mapOr([], key => [authoredAlert(key, ~options=info)])
        {state: clearMirage(state), alerts}
      }
    | _ => {state: clearMirage(state), diagnostic: InsufficientEvidence}
    }
  }
let rushOfMightThrough_updateState = ({state}: context) => clearMirage(state)

let sculptorPassion_postRun = (context: context): decision<state> => {
  let alert = Input.isYou(context)
    ? authoredAlert("chargeOnYou")
    : authoredAlert("chargeOn", ~options={values: dict{"player": Input.targetName(context.event)}})
  {alerts: [alert]}
}
let lingeringEchoes_updateState = ({state}: context) => {
  ...state,
  gladiator: {...state.gladiator, lingering: true},
}
let lingeringEchoes_delayMs = ({event}: context) =>
  ReactionTiming.remaining(event.durationMs, 2000.0)
let thunderousEcho_updateState = ({state, event}: context) => {
  let echo: Fight.echo = {id: event.targetId, name: Input.targetName(event)}
  {...state, gladiator: {...state.gladiator, echo: Null.make(echo)}}
}
let curseOfTheFallen_postRun = ({state, world, event}: context): decision<state> => {
  let spreadFirst = event.durationMs < 16000.0
  {
    state: {...state, gladiator: {...state.gladiator, spreadFirst: Null.make(spreadFirst)}},
    alerts: [cursePreview(state.gladiator, spreadFirst, world.player.id)],
  }
}

let ringOfMight_postRun = rings =>
  ({event}: context): option<decision<state>> =>
    ["outsideInner", "outsideMiddle", "outsideOuter"]
    ->Array.get(rings->Array.indexOf(event.abilityId))
    ->Option.map(key => {alerts: [authoredAlert(key, ~options=info)]})

let curseReminder_postRun = ({state, world}: context): decision<state> => {
  let {spreadFirst, lingering, echo} = state.gladiator
  let next = {
    ...state,
    gladiator: {...state.gladiator, spreadFirst: Null.null, lingering: false, echo: Null.null},
  }
  let alert = switch (spreadFirst->Null.toOption, lingering, echo->Null.toOption) {
  | (Some(true), true, _) => authoredAlert("curseBaitPuddle", ~options=info)
  | (Some(true), _, None) => authoredAlert("global.stackMarker", ~options=info)
  | (Some(true), _, Some(echo)) =>
    let key = world.player.matches(echo.id) ? "global.stackOnYou" : "global.stackOnPlayer"
    authoredAlert(key, ~options={...info, values: dict{"player": echo.name}})
  | _ => authoredAlert("global.spread", ~options=info)
  }
  {state: next, alerts: [alert]}
}

let accursedVisage_updateState = ({state, event}: context) => {
  let count = Input.parseInt(event.count, 16)
  if !Input.finite(count) {
    state
  } else {
    let fate = state.gladiator.fate
    let fate = event.effectId == "CDF" ? {...fate, gold: count} : {...fate, silver: count}
    {...state, gladiator: {...state.gladiator, fate}}
  }
}
let visageOpening_updateState = accursedVisage =>
  ({state, event}: context) => {
    ...state,
    gladiator: {
      ...state.gladiator,
      accursedVisage: event.abilityId == accursedVisage,
      beams: dict{},
    },
  }
let accursedVisageImpact = accursedVisage =>
  bindAbility({
    id: "accursed-visage-impact",
    eventKind: ActionEffect,
    match: {abilityId: One(accursedVisage), source: gladiator},
    condition: ({state}: context) => !state.gladiator.accursedVisage,
    updateState: ({state}: context) => {
      ...state,
      gladiator: {...state.gladiator, accursedVisage: true},
    },
  })

let visageGrid_updateState = silverAbility =>
  ({state, event}: context) =>
    switch (Input.point(event.x, event.y), event.heading) {
    | (Some(point), Compass.Measured(heading)) =>
      let silver = event.abilityId == silverAbility
      let cells = struckSquares(Compass.round(point.x), Compass.round(point.y), heading, silver)
      if cells->Array.length == 0 {
        state
      } else {
        let beams = state.gladiator.beams
        let prior = beams->Dict.get(event.sourceId)->Option.getOr(({}: Fight.beams))
        let hits = silver ? {...prior, silver: cells} : {...prior, gold: cells}
        {
          ...state,
          gladiator: {...state.gladiator, beams: Input.collect(beams, event.sourceId, hits)},
        }
      }
    | _ => state
    }

let visageDodge_postRun = ({state}: context): decision<state> => {
  let {fate, beams} = state.gladiator
  let next = {...state, gladiator: {...state.gladiator, beams: dict{}, fate: Fight.emptyFate()}}
  let count = fate.gold +. fate.silver
  if count == 0.0 ? state.gladiator.accursedVisage : count != 2.0 {
    {state: next, diagnostic: InsufficientEvidence}
  } else {
    let key = switch (fate.gold > 0.0, fate.silver > 0.0) {
    | (true, true) => "bothFates"
    | (true, false) => "gildedFate"
    | (false, true) => "silveredFate"
    | _ => "neitherFate"
    }
    let squares = count == 0.0 ? [5, 6, 9, 10] : Array.fromInitializer(~length=16, index => index)
    let loc =
      visageGrid(beams)
      ->Option.flatMap(((gold, silver)) =>
        squares->Array.find(cell =>
          gold->Array.get(cell) == Some(fate.silver) && silver->Array.get(cell) == Some(fate.gold)
        )
      )
      ->Option.flatMap(cell => fateSquares->Array.get(cell))
      ->Option.getOr("unknown")
    {state: next, alerts: [authoredAlert(key, ~options={...info, values: dict{"loc": loc}})]}
  }
}

let screamAssignment_updateState = ({state, event}: context) => {
  let assignment: Fight.scream = {name: event.target, effect: event.effectId}
  {
    ...state,
    gladiator: {
      ...state.gladiator,
      scream: Input.collect(state.gladiator.scream, event.targetId, assignment),
    },
  }
}

external effectDecision: logRule<
  effectEvent,
  effectMatch,
  context,
  state,
  option<decision<state>>,
> => trigger = "%identity"
let screamPreview_postRun = ({state, world}: context): option<decision<state>> =>
  world.player.id->Option.flatMap(mine =>
    state.gladiator.scream
    ->Dict.get(mine)
    ->Option.map(assignment => {
      let partner =
        state.gladiator.scream
        ->Dict.toArray
        ->Array.find(((id, other)) => id != mine && other.effect == assignment.effect)
        ->Option.mapOr("???", ((_, other)) => other.name)
      let key = assignment.effect == "BBC" ? "screamSpreadFirst" : "screamSoakFirst"
      {
        alerts: [
          authoredAlert(
            key,
            ~options={severity: Info, durationMs: 4000.0, values: dict{"player": partner}},
          ),
        ],
      }
    })
  )

let screamAssignment = (effect, context: context) =>
  Input.isYou(context) &&
  context.state.gladiator.scream
  ->Dict.get(context.event.targetId)
  ->Option.mapOr(false, assignment => assignment.effect == effect)
let screamSoakSecond_condition = screamAssignment("BBC", _)
let screamSpreadSecond_condition = screamAssignment("BBD", _)

let rules = (idFor: CriterionActions.idFor) => {
  let firstRush = [idFor("7658"), idFor("7659"), idFor("765A")]
  let rings = [idFor("7660"), idFor("7661"), idFor("7662")]
  let faces = [idFor("766F"), idFor("7670")]
  let accursedVisage = idFor("768D")
  let nothingRemains = bindAbility({
    id: "nothing-beside-remains",
    eventKind: StartsUsing,
    match: {abilityId: One(idFor("768C")), source: gladiator},
    response: spread(),
    suppressMs: Fixed(1000.0),
  })
  [
    onCast("flash-of-steel", {abilityId: One(idFor("7671")), source: gladiator}, aoe()),
    bindAbility({
      id: "rush-of-might",
      eventKind: StartsUsing,
      match: {abilityId: Many(firstRush)},
      postRun: rushOfMight_postRun(firstRush),
    }),
    bindAbility({
      id: "rush-of-might-through",
      eventKind: ActionEffect,
      match: {abilityId: One(idFor("765B")), source: gladiator},
      suppressMs: Fixed(1000.0),
      updateState: rushOfMightThrough_updateState,
      alert: authoredAlert("rushThrough", ~options={severity: Info}),
    }),
    bindAbility({
      id: "sculptor-passion",
      eventKind: ActionEffect,
      match: {abilityId: One("6854"), source: gladiator},
      postRun: sculptorPassion_postRun,
    }),
    onCast("mighty-smite", {abilityId: One(idFor("7672")), source: gladiator}, tankBuster({})),
    bindEffect({
      id: "lingering-echoes",
      eventKind: GainsEffect,
      match: {effectId: One("CDC")},
      condition: Input.isYou,
      updateState: lingeringEchoes_updateState,
      delayMs: Computed(lingeringEchoes_delayMs),
      alert: authoredAlert("curseMoveAway", ~options={severity: Info}),
    }),
    bindEffect({
      id: "thunderous-echo",
      eventKind: GainsEffect,
      match: {effectId: One("CDD")},
      updateState: thunderousEcho_updateState,
    }),
    bindEffect({
      id: "curse-of-the-fallen",
      eventKind: GainsEffect,
      match: {effectId: One("CDA")},
      condition: Input.isYou,
      delayMs: Fixed(100.0),
      postRun: curseOfTheFallen_postRun,
    }),
    bindAbilityDecision({
      id: "ring-of-might",
      eventKind: StartsUsing,
      match: {abilityId: Many(rings), source: gladiator},
      postRun: ringOfMight_postRun(rings),
    }),
    bindAbility({
      id: "curse-reminder",
      eventKind: ActionEffect,
      match: {abilityId: Many(rings), source: gladiator},
      suppressMs: Fixed(1000.0),
      postRun: curseReminder_postRun,
    }),
    nothingRemains,
    bindEffect({
      id: "accursed-visage",
      eventKind: GainsEffect,
      match: {effectId: Many(["CDF", "CE0"])},
      condition: Input.isYou,
      updateState: accursedVisage_updateState,
    }),
    bindAbility({
      id: "visage-opening",
      eventKind: StartsUsing,
      match: {abilityId: Many([idFor("766E"), accursedVisage]), source: gladiator},
      updateState: visageOpening_updateState(accursedVisage),
    }),
    accursedVisageImpact(accursedVisage),
    bindAbility({
      id: "visage-grid",
      eventKind: StartsUsing,
      match: {abilityId: Many(faces), source: visage},
      updateState: visageGrid_updateState(idFor("7670")),
    }),
    bindAbility({
      id: "visage-dodge",
      eventKind: StartsUsing,
      match: {abilityId: Many(faces), source: visage},
      suppressMs: Fixed(1000.0),
      delayMs: Fixed(300.0),
      task: {cancelOn: {triggerId: One("visage-opening")}},
      postRun: visageDodge_postRun,
    }),
    onCast(
      "sundered-remains",
      {abilityId: One(idFor("7666")), source: gladiator},
      callout("middleShivaCircles", ~options={severity: Info}),
    ),
    bindAbility({
      id: "curse-of-monument",
      eventKind: ActionEffect,
      match: {abilityId: One(idFor("7666")), source: gladiator},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("breakChains", ~options={severity: Info}),
    }),
    bindEffect({
      id: "scream-assignment",
      eventKind: GainsEffect,
      match: {effectId: Many(["BBC", "BBD"])},
      updateState: screamAssignment_updateState,
    }),
    effectDecision({
      id: "scream-preview",
      eventKind: GainsEffect,
      match: {effectId: Many(["BBC", "BBD"])},
      delayMs: Fixed(8000.0),
      suppressMs: Fixed(1000.0),
      postRun: screamPreview_postRun,
    }),
    bindAbility({
      id: "scream-soak-second",
      eventKind: ActionEffect,
      match: {abilityId: One(idFor("7678")), source: gladiator},
      condition: screamSoakSecond_condition,
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("screamSoakSecond", ~options={severity: Info}),
    }),
    bindAbility({
      id: "scream-spread-second",
      eventKind: ActionEffect,
      match: {abilityId: One(idFor("766A")), source: gladiator},
      condition: screamSpreadSecond_condition,
      suppressMs: Fixed(1000.0),
      response: spread(),
    }),
  ]
}
