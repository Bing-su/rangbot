open EncounterDefinition
module Mechanics = FinalVerseMechanics

type walls = Awaiting | First(int) | Announced
type blaze = {abyssalFrontBack: Null.t<string>, origins: Mechanics.origins}
type bounds = {walls: walls}
type cast = {abilityId: string, castTimeMs: float}
type castContext = {event: cast}
let emptyBlaze = () => {abyssalFrontBack: Null.null, origins: Unavailable}

let bladeAndFollowup = Mechanics.comboTriggers({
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
})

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

let resolveExaflares = (
  {event, localState}: Mechanic.context<blaze, Mechanics.exaflare>,
): Mechanic.decision<blaze> =>
  switch Mechanics.observeOrigin(localState.origins, Abyssal, event) {
  | None => {}
  | Some(origins) =>
    let next = {...localState, origins}
    switch origins {
    | Collecting(_) => {localState: next}
    | Unavailable => {localState: next, diagnostic: InsufficientEvidence}
    | Resolved(_) => {
        localState: next,
        alerts: abyssalPreview(localState.abyssalFrontBack->Null.toOption, abyssalSide(origins)),
      }
    }
  }

let observeWall = (
  {event, localState}: Mechanic.context<bounds, CompassGeometry.point>,
): Mechanic.decision<bounds> =>
  if event.x == 0.0 && event.y == 0.0 {
    {}
  } else {
    switch CompassGeometry.bearingRadians(Mechanics.center, event) {
    | None => {}
    | Some(bearing) =>
      let current = Mechanics.wallSector(bearing)
      switch localState.walls {
      | Announced => {}
      | Awaiting => {localState: {walls: First(current)}}
      | First(first) if first == current => {}
      | First(first) =>
        let direction =
          Mechanics.wallDodge(first, current)->Option.mapOr("Unknown", dodge =>
            Mechanics.direction(dodge.safe)
          )
        {
          localState: {walls: Announced},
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
  Mechanic.make(
    ~id="abyssal",
    ~initial=emptyBlaze,
    [
      Mechanic.execution({
        id: "abyssal-blaze-front-back",
        match: {abilityId: Many(["AC2A", "AC2C"]), source: Mechanics.grief},
        postRun: ({event, localState}: Mechanic.context<blaze, cast>) => {
          let origins = switch localState.origins {
          | Collecting(_) => Mechanics.Unavailable
          | other => other
          }
          let frontBack = event.abilityId == "AC2A" ? "front" : "back"
          {
            localState: {abyssalFrontBack: Null.make(frontBack), origins},
            alerts: abyssalPreview(Some(frontBack), abyssalSide(localState.origins)),
          }
        },
      }),
      Mechanic.execution({
        id: "abyssal-blaze-left-right",
        match: {abilityId: Many(["AC2B", "AC2D"]), source: Mechanics.grief},
        collect: ({localState}: Mechanic.context<blaze, cast>) => {
          ...localState,
          origins: Collecting([]),
        },
      }),
      Mechanic.hitExtra({
        id: "abyssal-blaze-exaflare-positions",
        match: {id: One("AC2E")},
        condition: ({localState}: Mechanic.context<blaze, Mechanics.exaflare>) =>
          switch localState.origins {
          | Collecting(_) => true
          | _ => false
          },
        postRun: resolveExaflares,
      }),
      Mechanic.cast({
        id: "abyssal-blaze",
        match: {abilityId: One("AC2F"), source: Mechanics.grief},
        suppressMs: 1000.0,
        postRun: ({localState}: Mechanic.context<blaze, cast>) => {
          let frontBack = localState.abyssalFrontBack->Null.toOption->Option.getOr("unknown")
          let leftRight = abyssalSide(localState.origins)->Option.getOr("unknown")
          {
            localState: emptyBlaze(),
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
    ],
  ),
  Mechanic.make(
    ~id="bounds",
    ~initial=() => {walls: Awaiting},
    [
      Mechanic.castExtra({
        id: "bounds-of-sin-walls",
        match: {id: One("AC33")},
        condition: ({localState}: Mechanic.context<bounds, CompassGeometry.point>) =>
          localState.walls != Announced,
        postRun: observeWall,
      }),
      Mechanic.execution({
        id: "bounds-of-sin-walls-cleanup",
        match: {abilityId: One("AC34"), source: Mechanics.eater},
        collect: _ => {walls: Awaiting},
      }),
    ],
  ),
]

let drain = (id, abilityId, lateId, source, lead, output) =>
  onCast(
    id,
    {abilityId: Many([abilityId, lateId]), source},
    output,
    ~delayMs=Computed(
      ({event}: castContext) =>
        event.abilityId == abilityId ? 0.0 : ReactionTiming.remaining(event.castTimeMs, lead),
    ),
  )

let encounter = define({
  id: "dt-deep-dungeon-the-final-verse",
  zoneId: Zones(["50A", "535"]),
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
