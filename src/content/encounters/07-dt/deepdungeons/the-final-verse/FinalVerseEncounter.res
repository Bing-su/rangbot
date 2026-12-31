open EncounterDefinition
module Mechanics = FinalVerseMechanics

type walls = Awaiting | First(int) | Announced
type state = {
  combo: Mechanics.combo,
  abyssalFrontBack: Null.t<string>,
  origins: Mechanics.origins,
  walls: walls,
}
type context<'event> = {event: 'event, state: state}
type cast = {abilityId: string, castTimeMs: float}

let initialState = () => {
  combo: Mechanics.emptyCombo,
  abyssalFrontBack: Null.null,
  origins: Unavailable,
  walls: Awaiting,
}

let comboState: Mechanics.comboState<state> = {
  read: state => state.combo,
  update: (state, combo) => {...state, combo},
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

let abyssalSide = (origins: Mechanics.origins) =>
  switch origins {
  | Resolved(West) => Some("right")
  | Resolved(East) => Some("left")
  | Collecting(_) | Unavailable => None
  }

let resolveExaflares = ({event, state}: context<Mechanics.exaflare>): decision<state> =>
  switch Mechanics.observeOrigin(state.origins, Abyssal, event) {
  | None => {}
  | Some(origins) =>
    let next = {...state, origins}
    switch origins {
    | Collecting(_) => {state: next}
    | Unavailable => {state: next, diagnostic: InsufficientEvidence}
    | Resolved(_) => {
        state: next,
        alerts: abyssalPreview(state.abyssalFrontBack->Null.toOption, abyssalSide(origins)),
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
      switch state.walls {
      | Announced => {}
      | Awaiting => {state: {...state, walls: First(current)}}
      | First(first) if first == current => {}
      | First(first) =>
        let direction =
          Mechanics.wallDodge(first, current)->Option.mapOr("Unknown", dodge =>
            Mechanics.direction(dodge.safe)
          )
        {
          state: {...state, walls: Announced},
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
  bindExecution({
    id: "abyssal-blaze-front-back",
    eventKind: ActionExecution,
    match: {abilityId: Many(["AC2A", "AC2C"]), source: Mechanics.grief},
    postRun: ({event, state}: context<cast>) => {
      let origins = switch state.origins {
      | Collecting(_) => Mechanics.Unavailable
      | other => other
      }
      let frontBack = event.abilityId == "AC2A" ? "front" : "back"
      {
        state: {...state, abyssalFrontBack: Null.make(frontBack), origins},
        alerts: abyssalPreview(Some(frontBack), abyssalSide(state.origins)),
      }
    },
  }),
  bindExecution({
    id: "abyssal-blaze-left-right",
    eventKind: ActionExecution,
    match: {abilityId: Many(["AC2B", "AC2D"]), source: Mechanics.grief},
    updateState: ({state}: context<cast>) => {
      ...state,
      origins: Collecting([]),
    },
  }),
  bindCastExtra({
    id: "abyssal-blaze-exaflare-positions",
    eventKind: AbilityExtra,
    match: {id: One("AC2E")},
    condition: ({state}: context<Mechanics.exaflare>) =>
      switch state.origins {
      | Collecting(_) => true
      | _ => false
      },
    postRun: resolveExaflares,
  }),
  bindAbility({
    id: "abyssal-blaze",
    eventKind: StartsUsing,
    match: {abilityId: One("AC2F"), source: Mechanics.grief},
    suppressMs: Fixed(1000.0),
    postRun: ({state}: context<cast>) => {
      let frontBack = state.abyssalFrontBack->Null.toOption->Option.getOr("unknown")
      let leftRight = abyssalSide(state.origins)->Option.getOr("unknown")
      {
        state: {
          ...state,
          abyssalFrontBack: Null.null,
          origins: Unavailable,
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
    condition: ({state}: context<CompassGeometry.point>) => state.walls != Announced,
    postRun: observeWall,
  }),
  bindExecution({
    id: "bounds-of-sin-walls-cleanup",
    eventKind: ActionExecution,
    match: {abilityId: One("AC34"), source: Mechanics.eater},
    updateState: ({state}: context<cast>) => {...state, walls: Awaiting},
  }),
]

let drain = (id, abilityId, lateId, source, lead, output) =>
  onCast(
    id,
    {abilityId: Many([abilityId, lateId]), source},
    output,
    ~delayMs=Computed(
      ({event}: context<cast>) =>
        event.abilityId == abilityId ? 0.0 : ReactionTiming.remaining(event.castTimeMs, lead),
    ),
  )

let encounter = define({
  id: "dt-deep-dungeon-the-final-verse",
  zoneId: Zones(["50A", "535"]),
  initialState,
  resetOn: [actorControlReset(One("4000000F"))],
  triggers: Mechanics.vengeanceTriggers
  ->Array.concat(bladeAndFollowup)
  ->Array.concat([
    onActionExecution(
      "bounds-of-sin-move",
      {abilityId: One("AC32"), source: Mechanics.eater},
      callout("global.move"),
      ~delayMs=3000.0,
    ),
    onHeadMarker("spinelash-bait", One("00EA"), callout("laserOnYou"), ~condition=isTarget),
    onCast(
      "spinelash",
      {abilityId: One("B03E"), source: Mechanics.grief},
      callout("avoidLaser", ~options=info),
    ),
    bindCombatant({
      id: "vodoriga-minion",
      eventKind: AddedCombatant,
      match: {npcNameId: One("14039")},
      alert: authoredAlert("killExtraAdd", ~options=info),
    }),
    drain("light-drain-aether", "AC38", "AC39", Mechanics.grief, 5000.0, callout("getLight")),
    drain("dark-drain-aether", "AC3A", "AC3C", Mechanics.eater, 4000.0, callout("getDark")),
  ])
  ->Array.concat(positionTriggers),
})
