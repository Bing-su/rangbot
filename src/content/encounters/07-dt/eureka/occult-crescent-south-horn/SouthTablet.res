open EncounterDefinition
module Fight = SouthHornState
module Position = SouthTabletPositions
module Rules = SouthHornRules
module Input = CombatContext
type context = Fight.context
type state = Fight.state
let tablet = Position.tablet

let tabletRoomSeal_condition = ({state}: context) =>
  Option.isNone(state.tablet.rotation->Null.toOption)
let tabletRoomSeal_updateState = ({state}: context) => {
  ...state,
  tablet: {...Fight.initialTablet(), rotation: Null.make(0.0)},
}
let tabletKnockbackReminder_delayMs = ReactionTiming.beforeCastEnds(6000.0)
let tabletOccultChisel_condition = ({event, state}: context) =>
  state.tablet.chisel->Dict.keysToArray->Array.length < 3 &&
    !Dict.has(state.tablet.chisel, event.targetId)
let tabletOccultChisel_postRun = ({event, state, world}: context): decision<state> => {
  let chisel = Input.collect(state.tablet.chisel, event.targetId, event.target)
  let next = {...state, tablet: {...state.tablet, chisel}}
  switch chisel->Dict.valuesToArray {
  | [first, second, third] =>
    let alert =
      chisel->Dict.keysToArray->Array.some(world.player.matches)
        ? authoredAlert("global.tankBusterOnYou")
        : authoredAlert(
            "chiselTargets",
            ~options={
              severity: Info,
              values: dict{"first": first, "second": second, "third": third},
            },
          )
    {state: next, alerts: [alert]}
  | _ => {state: next}
  }
}
let tabletChiselResolved_updateState = ({state}: context) => {
  ...state,
  tablet: {...state.tablet, chisel: dict{}},
}
let tabletGravityTowersCollect_updateState = ({event, state}: context) => {
  let towers =
    CompassGeometry.measured(Some(event.y))->Option.flatMap(Position.platform)->Null.fromOption
  {...state, tablet: {...state.tablet, towers}}
}
let tabletGravityTowersSide_postRun = ({event, state}: context): decision<state> => {
  let near = event.abilityId == "A2EA"
  switch state.tablet.towers->Null.toOption {
  | Some(direction) => {
      alerts: [
        authoredAlert(
          near ? "towersOut" : "towersIn",
          ~options={values: dict{"direction": Fight.platformKey(direction)}},
        ),
      ],
    }
  | None => Rules.alert(near ? "towersSideOut" : "towersSideIn")
  }
}
let tabletGravityStatueCollect_updateState = ({event, state}: context) =>
  switch Input.point(event.x, event.y)->Option.flatMap(Position.statueCorner) {
  | Some(corner) => {...state, tablet: {...state.tablet, statueCorner: Null.make(corner)}}
  | None => state
  }
let tabletGravityTowersAndStatues_delayMs = Rules.beforeCastEnds(0.0)
let tabletGravityTowersAndStatues_postRun = ({state}: context): decision<state> => {
  let corner = state.tablet.statueCorner->Null.toOption->Option.mapOr("safeCorner", Fight.statueKey)
  {
    alerts: [
      authoredAlert("towersThenCorner", ~options={severity: Info, values: dict{"corner": corner}}),
    ],
  }
}
let tabletGravityExplosion_postRun = ({state}: context) =>
  Rules.alert(
    "tabletCorner." ++
    state.tablet.statueCorner->Null.toOption->Option.mapOr("avoidStatues", Fight.statueKey),
  )

let rules =
  [
    bindSystemLog({
      id: "tablet-room-seal",
      eventKind: SystemLogMessage,
      match: {id: One("7DC"), param1: One("1450")},
      condition: tabletRoomSeal_condition,
      updateState: tabletRoomSeal_updateState,
    }),
    onCast("tablet-demonic-dark", {source: tablet, abilityId: One("A306")}, bigAoe()),
    bindAbility({
      id: "tablet-ray-out",
      eventKind: StartsUsing,
      match: {source: tablet, abilityId: Many(["A2F3", "A2F6"])},
      alert: authoredAlert("global.getOut"),
    }),
    bindAbility({
      id: "tablet-ray-in",
      eventKind: StartsUsing,
      match: {source: tablet, abilityId: Many(["A2F4", "A2F7"])},
      alert: authoredAlert("tabletMovement.inKnockback"),
    }),
    bindAbility({
      id: "tablet-knockback-reminder",
      eventKind: StartsUsing,
      match: {source: tablet, abilityId: Many(["A2F4", "A2F7", "A2E5", "AA01"])},
      delayMs: Computed(tabletKnockbackReminder_delayMs),
      response: knockback(),
    }),
    bindMarker({
      id: "tablet-occult-chisel",
      eventKind: HeadMarker,
      match: {markerId: One("01F1")},
      condition: tabletOccultChisel_condition,
      postRun: tabletOccultChisel_postRun,
    }),
    bindAbility({
      id: "tablet-chisel-resolved",
      eventKind: ActionEffect,
      match: {source: tablet, abilityId: One("A308")},
      updateState: tabletChiselResolved_updateState,
    }),
    SouthTabletRotation.tabletRotation,
  ]
  ->Array.concat(SouthTabletCometeor.rules)
  ->Array.concat(SouthTabletPositions.rules)
  ->Array.concat([
    bindAbility({
      id: "tablet-add-summon",
      eventKind: StartsUsing,
      match: {source: tablet, abilityId: One("A30D")},
      alert: authoredAlert("addPositionsOut", ~options={severity: Info}),
    }),
    bindCastExtra({
      id: "tablet-gravity-towers-collect",
      eventKind: StartsUsingExtra,
      match: {id: One("A2F1")},
      suppressMs: Fixed(1000.0),
      updateState: tabletGravityTowersCollect_updateState,
    }),
    bindAbility({
      id: "tablet-gravity-towers-side",
      eventKind: StartsUsing,
      match: {source: tablet, abilityId: Many(["A2EA", "AA01"])},
      postRun: tabletGravityTowersSide_postRun,
    }),
    bindCastExtra({
      id: "tablet-gravity-statue-collect",
      eventKind: StartsUsingExtra,
      match: {id: One("A2EB")},
      suppressMs: Fixed(1000.0),
      updateState: tabletGravityStatueCollect_updateState,
    }),
    bindAbility({
      id: "tablet-gravity-towers-and-statues",
      eventKind: StartsUsing,
      match: {source: tablet, abilityId: Many(["A2EA", "AA01"])},
      delayMs: Computed(tabletGravityTowersAndStatues_delayMs),
      postRun: tabletGravityTowersAndStatues_postRun,
    }),
    bindAbility({
      id: "tablet-gravity-explosion",
      eventKind: ActionEffect,
      match: {source: tablet, abilityId: Many(["A2F1", "A2EF"])},
      suppressMs: Fixed(1000.0),
      postRun: tabletGravityExplosion_postRun,
    }),
  ])
