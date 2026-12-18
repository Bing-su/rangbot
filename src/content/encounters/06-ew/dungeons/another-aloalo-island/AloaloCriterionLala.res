open EncounterDefinition
module Fight = AloaloCriterionState
module Input = CombatContext
module Evidence = AloaloCriterionEvidence
type state = Fight.state
type context = Fight.context
type status = Fight.status

let boss = "Lala"
let directions = ["front", "right", "back", "left"]
let unseenStatuses = dict{"E8E": "front", "E8F": "back", "E90": "right", "E91": "left"}
let radianceIds = [
  "lala/opening/radiance-1-20469",
  "lala/opening/radiance-2-20541",
  "lala/opening/radiance-1-22812",
  "lala/opening/radiance-2-22909",
]

let saferSide = (initial, turns: Fight.turns, inverse) =>
  switch (turns.direction->Null.toOption, turns.count->Null.toOption) {
  | (Some(direction), Some(count)) =>
    let sign = (direction == Cw) == inverse ? -1 : 1
    directions->Array.get(mod(directions->Array.indexOf(initial) + sign * count + 8, 4))
  | _ => None
  }

let planarSmallTwo = (players: array<status>, world: Input.world) =>
  switch players->Array.find(player => !world.player.matches(player.id)) {
  | None => [authoredAlert("planarSmallTwo", ~options={durationMs: 7000.0})]
  | Some(partner) => [
      authoredAlert(
        "planarEitherTwo",
        ~options={durationMs: 7000.0, severity: Alarm, values: dict{"player": partner.name}},
      ),
    ]
  }

type rawMessage = {messageKey: string, severity: severity, values: dict<string>}
external rawAlert: rawMessage => authoredAlert = "%identity"
let planarOtherRoles = (number, players: array<status>) => {
  let key = switch number {
  | 1 => "planarOne"
  | 2 => "planarBigTwo"
  | _ => "planarThree"
  }
  let names = players->Array.map(player => player.name)->Array.join(", ")
  [
    authoredAlert(key, ~options={durationMs: 7000.0}),
    rawAlert({messageKey: "planarSmallTwoOn", severity: Info, values: dict{"players": names}}),
  ]
}

let tacticNumber = count => {
  let number = Input.parseInt(count, 16)
  number >= 1.0 && number <= 4.0 ? Some(Float.toInt(number)) : None
}
let planarWarnings = (statuses: array<status>, world: Input.world) => {
  let stacks = statuses->Array.filter(status => status.effectId == "E8B")
  let numbered = statuses->Array.filter(status => status.effectId == "E8C")
  let number =
    numbered
    ->Array.find(status => world.player.matches(status.id))
    ->Option.flatMap(status => tacticNumber(status.count))
  let one = numbered->Array.find(status => tacticNumber(status.count) == Some(1))
  switch (number, one) {
  | (None, _) => []
  | (Some(number), one) =>
    let generic = [
      authoredAlert("number", ~options={durationMs: 7000.0})->withValues(
        dict{"number": Numeric(Int.toFloat(number))},
      ),
    ]
    switch one {
    | Some(one) if numbered->Array.length == 4 && stacks->Array.length == 2 =>
      let isStack = (player: status) => stacks->Array.some(stack => stack.id == player.id)
      let oneStack = isStack(one)
      let smallTwos =
        numbered->Array.filter(status =>
          tacticNumber(status.count) == Some(2) && isStack(status) != oneStack
        )
      if smallTwos->Array.length == 0 {
        generic
      } else if smallTwos->Array.some(status => world.player.matches(status.id)) {
        planarSmallTwo(smallTwos, world)
      } else {
        planarOtherRoles(number, smallTwos)
      }
    | _ => generic
    }
  }
}

let radiance =
  directions
  ->Array.concat(["unknown"])
  ->Array.map(direction =>
    bindTimelineCue({
      id: "radiance-" ++ direction,
      on: {kind: TimelineCue, eventId: Many(radianceIds), beforeMs: 4000.0},
      condition: ({state}: timelineContext<state>) =>
        state->Option.flatMap(state => state.lala.unseen->Null.toOption)->Option.getOr("unknown") ==
          direction,
      alert: authoredAlert("radiance." ++ direction),
    })
  )

let bossRotation_updateState = ({state, event}: context) => {
  let direction: Fight.direction = event.markerId == "01E4" ? Cw : Ccw
  {...state, lala: {...state.lala, boss: {...state.lala.boss, direction: Null.make(direction)}}}
}
let angularAddition_updateState = triple =>
  ({state, event}: context) => {
    let count = event.abilityId == triple ? 3 : 5
    {...state, lala: {...state.lala, boss: {...state.lala.boss, count: Null.make(count)}}}
  }
let arcaneBlight_postRun = safe =>
  ({state, event}: context): decision<state> => {
    let direction =
      safe
      ->Dict.get(event.abilityId)
      ->Option.flatMap(initial => saferSide(initial, state.lala.boss, false))
    let alerts =
      direction->Option.mapOr([], direction => [authoredAlert("direction." ++ direction)])
    {state: {...state, lala: {...state.lala, boss: Fight.emptyTurns}}, alerts}
  }
let analysisDirection_updateState = ({state, event}: context) => {
  ...state,
  lala: {...state.lala, unseen: unseenStatuses->Dict.get(event.effectId)->Null.fromOption},
}
let personalAngularAddition_updateState = ({state, event}: context) => {
  let count = event.effectId == "E89" ? 3 : 5
  {...state, lala: {...state.lala, player: {...state.lala.player, count: Null.make(count)}}}
}
let personalRotation_updateState = ({state, event}: context) => {
  let direction: Fight.direction = event.markerId == "01ED" ? Ccw : Cw
  {...state, lala: {...state.lala, player: {...state.lala.player, direction: Null.make(direction)}}}
}
let targetedLight_postRun = ({state}: context): decision<state> => {
  let {unseen, player} = state.lala
  let direction = unseen->Null.toOption->Option.flatMap(initial => saferSide(initial, player, true))
  let alerts = direction->Option.mapOr([], direction => [authoredAlert("faceLala." ++ direction)])
  {
    state: {
      ...state,
      lala: {...state.lala, unseen: Null.null, player: {...player, count: Null.null}},
    },
    alerts,
  }
}
let planarTactics_condition = ({state, event}: context) =>
  !state.lala.planarResolved &&
  (event.effectId != "E8C" || Option.isSome(tacticNumber(event.count)))
let planarTactics_postRun = ({state, event, world}: context): decision<state> => {
  let planar = Evidence.addStatus(state.lala.planar, event)
  let planarResolved = planar->Array.length == 6
  {
    state: {...state, lala: {...state.lala, planar, planarResolved}},
    alerts: planarResolved ? planarWarnings(planar, world) : [],
  }
}
let forwardMarch_delayMs = ({event}: context) => ReactionTiming.remaining(event.durationMs, 8000.0)
let forwardMarch_postRun = ({state}: context): decision<state> => {
  let direction = saferSide("front", state.lala.player, true)
  {
    state: {...state, lala: {...state.lala, player: Fight.emptyTurns}},
    alerts: direction->Option.mapOr([], direction => [
      authoredAlert("march." ++ direction, ~options={durationMs: 4000.0}),
    ]),
  }
}
let spatialTactics_condition = (context: context) =>
  Input.isYou(context) && !context.state.lala.spatialResolved
let spatialTactics_postRun = ({state, event}: context): decision<state> =>
  switch tacticNumber(event.count) {
  | None => {}
  | Some(number) => {
      state: {...state, lala: {...state.lala, spatialResolved: true}},
      alerts: [authoredAlert("spatial." ++ Int.toString(number))],
    }
  }

let rules = (idFor: CriterionActions.idFor) => {
  let safe = Dict.fromArray([
    (idFor("888B"), "back"),
    (idFor("888C"), "front"),
    (idFor("888D"), "right"),
    (idFor("888E"), "left"),
  ])
  radiance->Array.concat([
    bindMarker({
      id: "boss-rotation",
      eventKind: HeadMarker,
      match: {markerId: Many(["01E4", "01E5"]), target: boss},
      updateState: bossRotation_updateState,
    }),
    bindAbility({
      id: "angular-addition",
      eventKind: ActionEffect,
      match: {abilityId: Many([idFor("8889"), idFor("8D2E")]), source: boss},
      updateState: angularAddition_updateState(idFor("8889")),
    }),
    bindAbility({
      id: "arcane-blight",
      eventKind: StartsUsing,
      match: {
        abilityId: Many([idFor("888B"), idFor("888C"), idFor("888D"), idFor("888E")]),
        source: boss,
      },
      postRun: arcaneBlight_postRun(safe),
    }),
    bindEffect({
      id: "analysis-direction",
      eventKind: GainsEffect,
      match: {effectId: Many(["E8E", "E8F", "E90", "E91"])},
      condition: Input.isYou,
      updateState: analysisDirection_updateState,
    }),
    bindEffect({
      id: "personal-angular-addition",
      eventKind: GainsEffect,
      match: {effectId: Many(["E89", "ECE"])},
      condition: Input.isYou,
      updateState: personalAngularAddition_updateState,
    }),
    bindMarker({
      id: "personal-rotation",
      eventKind: HeadMarker,
      match: {markerId: Many(["01ED", "01EE"])},
      condition: Input.isYou,
      updateState: personalRotation_updateState,
    }),
    bindAbility({
      id: "targeted-light",
      eventKind: StartsUsing,
      match: {abilityId: One(idFor("8CDE")), source: boss},
      postRun: targetedLight_postRun,
    }),
    bindEffect({
      id: "planar-tactics",
      eventKind: GainsEffect,
      match: {effectId: Many(["E8B", "E8C"])},
      condition: planarTactics_condition,
      postRun: planarTactics_postRun,
    }),
    bindEffect({
      id: "forward-march",
      eventKind: GainsEffect,
      match: {effectId: One("E83")},
      condition: Input.isYou,
      delayMs: Computed(forwardMarch_delayMs),
      postRun: forwardMarch_postRun,
    }),
    bindEffect({
      id: "spatial-tactics",
      eventKind: GainsEffect,
      match: {effectId: One("E8D")},
      condition: spatialTactics_condition,
      postRun: spatialTactics_postRun,
    }),
  ])
}
