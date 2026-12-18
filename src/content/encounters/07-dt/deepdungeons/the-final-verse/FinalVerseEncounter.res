open EncounterDefinition
module Mechanics = FinalVerseMechanics

type state = {
  blade: Null.t<string>,
  followup: Null.t<string>,
  abyssalFrontBack: Null.t<string>,
  abyssalLeftRight: Null.t<string>,
  collectingExaflares: bool,
  exaflares: array<CompassGeometry.point>,
  firstWall: Null.t<int>,
  wallResolved: bool,
}
type context<'event> = {event: 'event, state: state}
type cast = {abilityId: string, castTimeMs: float}

let initialState = () => {
  blade: Null.null,
  followup: Null.null,
  abyssalFrontBack: Null.null,
  abyssalLeftRight: Null.null,
  collectingExaflares: false,
  exaflares: [],
  firstWall: Null.null,
  wallResolved: false,
}

let comboState: Mechanics.comboState<state> = {
  read: state => {blade: state.blade, followup: state.followup},
  update: (state, combo) => {...state, blade: combo.blade, followup: combo.followup},
}

let bladeAndFollowup = Mechanics.comboTriggers(
  {
    durationMs: 9000.0,
    triggerIds: {
      blade: "blade-of-first-light",
      followup: "ball-of-fire-or-chains",
      move: "ball-of-fire-move",
    },
    bladeFirst: {blade: {sides: "AC21", middle: "AC22"}, followup: {ball: "AC24", chains: "AC26"}},
    followupFirst: {
      blade: {sides: "AC27", middle: "AC28"},
      followup: {ball: "AC1D", chains: "AC20"},
    },
    bladeFinisher: "AC29",
  },
  comboState,
)

let abyssalPreview = (frontBack, leftRight) =>
  switch (frontBack, leftRight) {
  | (Some(frontBack), Some(leftRight)) => [
      authoredAlert(
        "abyssalPreview",
        ~options={severity: Info, values: dict{"frontBack": frontBack, "leftRight": leftRight}},
      ),
    ]
  | _ => []
  }

let resolveExaflares = ({event, state}: context<Mechanics.exaflare>): decision<state> =>
  switch Mechanics.newExaflarePoint(state.exaflares, event) {
  | None => {}
  | Some(point) =>
    let exaflares = state.exaflares->Array.concat([point])
    let next = {...state, exaflares}
    if exaflares->Array.length < 4 {
      {state: next}
    } else {
      switch Mechanics.exaflareSide(exaflares, Abyssal) {
      | None => {state: {...next, abyssalLeftRight: Null.null}, diagnostic: InsufficientEvidence}
      | Some(side) =>
        let leftRight = side == Mechanics.West ? "right" : "left"
        {
          state: {...next, abyssalLeftRight: Null.make(leftRight)},
          alerts: abyssalPreview(state.abyssalFrontBack->Null.toOption, Some(leftRight)),
        }
      }
    }
  }

let observeWall = ({event, state}: context<CompassGeometry.point>): decision<state> =>
  if event.x == 0.0 && event.y == 0.0 {
    {}
  } else {
    switch CompassGeometry.bearingRadians(Mechanics.center, event) {
    | None => {}
    | Some(bearing) =>
      let current = Mechanics.wallSector(bearing)
      switch state.firstWall->Null.toOption {
      | None => {state: {...state, firstWall: Null.make(current)}}
      | Some(first) if first == current => {}
      | Some(first) =>
        let direction =
          Mechanics.wallDodge(first, current)->Option.mapOr("Unknown", dodge =>
            Mechanics.direction(dodge.safe)
          )
        {
          state: {...state, wallResolved: true},
          alerts: [
            authoredAlert(
              "dodgeWalls",
              ~options={severity: Info, values: dict{"direction": direction}},
            ),
          ],
        }
      }
    }
  }

let positionTriggers = [
  bindAbility({
    id: "abyssal-blaze-front-back",
    eventKind: ActionEffect,
    match: {abilityId: Many(["AC2A", "AC2C"]), source: Mechanics.grief},
    postRun: ({event, state}: context<cast>) => {
      let frontBack = event.abilityId == "AC2A" ? "front" : "back"
      {
        state: {...state, abyssalFrontBack: Null.make(frontBack), collectingExaflares: false},
        alerts: abyssalPreview(Some(frontBack), state.abyssalLeftRight->Null.toOption),
      }
    },
  }),
  bindAbility({
    id: "abyssal-blaze-left-right",
    eventKind: ActionEffect,
    match: {abilityId: Many(["AC2B", "AC2D"]), source: Mechanics.grief},
    updateState: ({state}: context<cast>) => {
      ...state,
      collectingExaflares: true,
      abyssalLeftRight: Null.null,
      exaflares: [],
    },
  }),
  bindCastExtra({
    id: "abyssal-blaze-exaflare-positions",
    eventKind: AbilityExtra,
    match: {id: One("AC2E")},
    condition: ({state}: context<Mechanics.exaflare>) =>
      state.collectingExaflares && state.exaflares->Array.length < 4,
    postRun: resolveExaflares,
  }),
  bindAbility({
    id: "abyssal-blaze",
    eventKind: StartsUsing,
    match: {abilityId: One("AC2F"), source: Mechanics.grief},
    suppressMs: Fixed(1000.0),
    postRun: ({state}: context<cast>) => {
      let frontBack = state.abyssalFrontBack->Null.toOption->Option.getOr("unknown")
      let leftRight = state.abyssalLeftRight->Null.toOption->Option.getOr("unknown")
      {
        state: {
          ...state,
          abyssalFrontBack: Null.null,
          abyssalLeftRight: Null.null,
          collectingExaflares: false,
          exaflares: [],
        },
        alerts: [
          authoredAlert(
            "abyssalDodge",
            ~options={
              durationMs: 16000.0,
              values: dict{"frontBack": frontBack, "leftRight": leftRight},
            },
          ),
        ],
      }
    },
  }),
  bindCastExtra({
    id: "bounds-of-sin-walls",
    eventKind: StartsUsingExtra,
    match: {id: One("AC33")},
    condition: ({state}: context<CompassGeometry.point>) => !state.wallResolved,
    postRun: observeWall,
  }),
  bindAbility({
    id: "bounds-of-sin-walls-cleanup",
    eventKind: ActionEffect,
    match: {abilityId: One("AC34"), source: Mechanics.eater},
    updateState: ({state}: context<cast>) => {...state, firstWall: Null.null, wallResolved: false},
  }),
]

let drain = (id, abilityId, lateId, source, lead, alert) =>
  bindAbility({
    id,
    eventKind: StartsUsing,
    match: {abilityId: Many([abilityId, lateId]), source},
    delayMs: Computed(
      ({event}: context<cast>) =>
        event.abilityId == abilityId ? 0.0 : ReactionTiming.remaining(event.castTimeMs, lead),
    ),
    alert,
  })

let encounter = define({
  id: "dt-deep-dungeon-the-final-verse",
  zoneId: Zones(["50A", "535"]),
  initialState,
  resetOn: [actorControlReset(One("4000000F"))],
  triggers: Mechanics.vengeanceTriggers
  ->Array.concat(bladeAndFollowup)
  ->Array.concat([
    onActionEffect(
      "bounds-of-sin-move",
      {abilityId: One("AC32"), source: Mechanics.eater},
      callout("global.move"),
      ~delayMs=3000.0,
    ),
    bindMarker({
      id: "spinelash-bait",
      eventKind: HeadMarker,
      match: {markerId: One("00EA")},
      condition: isTarget,
      alert: authoredAlert("laserOnYou"),
    }),
    onCast(
      "spinelash",
      {abilityId: One("B03E"), source: Mechanics.grief},
      callout("avoidLaser", ~options={severity: Info}),
    ),
    bindCombatant({
      id: "vodoriga-minion",
      eventKind: AddedCombatant,
      match: {npcNameId: One("14039")},
      alert: authoredAlert("killExtraAdd", ~options={severity: Info}),
    }),
    drain("light-drain-aether", "AC38", "AC39", Mechanics.grief, 5000.0, authoredAlert("getLight")),
    drain("dark-drain-aether", "AC3A", "AC3C", Mechanics.eater, 4000.0, authoredAlert("getDark")),
  ])
  ->Array.concat(positionTriggers),
})
