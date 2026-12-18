open EncounterDefinition

type cast = {abilityId: string, castTimeMs: float}
type context = {event: cast}

let source = "Forgiven Treachery"
let grip = {abilityId: Many(["9E67", "AF7F"]), source}
let halo = matchAbility([
  ("9ADA", "middleOrOuter"),
  ("9ADB", "innerOrOuter"),
  ("9AFA", "innerOrMiddle"),
  ("9B3F", "innerOrMiddle"),
])

let encounter = casts(
  ~id="dt-deep-dungeon-pilgrims-traverse-21-30",
  ~zoneId="503",
  [
    bindAbility({
      id: "parasitism",
      eventKind: StartsUsing,
      match: {abilityId: One("AE89"), source: "Traverse Clionid"},
      postRun: TraverseFloor.targetedNotice("parasitism", Alert, _),
    }),
    onCast(
      "swinge",
      {abilityId: One("AE8C"), source: "Forgiven Intolerance"},
      callout("global.getOut"),
    ),
    onCast(
      "ripper-claw",
      {abilityId: One("AE7D"), source: "Forgiven Ambition"},
      callout("global.awayFromFront"),
    ),
    bindAbility({
      id: "brutal-halo",
      eventKind: StartsUsing,
      match: {abilityId: Many(halo.keys), source},
      delayMs: Computed(({event}: context) => ReactionTiming.remaining(event.castTimeMs, 4000.0)),
      postRun: ({event}: context) => {
        let alerts =
          halo.get(event.abilityId)->Option.mapOr([], key => [
            authoredAlert(key, ~options={severity: Info, durationMs: 4000.0, countdownMs: 4000.0}),
          ])
        {alerts: alerts}
      },
    }),
    bindAbility({
      id: "grip-of-salvation",
      eventKind: StartsUsing,
      match: grip,
      postRun: ({event}: context) => {
        let key = event.abilityId == "9E67" ? "global.goLeft" : "global.goRight"
        {alerts: [authoredAlert(key, ~options={durationMs: event.castTimeMs})]}
      },
    }),
    bindAbility({
      id: "salvations-reach",
      eventKind: ActionEffect,
      match: grip,
      postRun: ({event}: context) => {
        let key = event.abilityId == "9E67" ? "rightBehindHand" : "leftBehindHand"
        {alerts: [authoredAlert(key, ~options={durationMs: 8000.0})]}
      },
    }),
    bindMarker({
      id: "divine-favor",
      eventKind: HeadMarker,
      match: {markerId: One("00C5")},
      condition: isTarget,
      alert: authoredAlert("chasingAoeOnYou", ~options={durationMs: 12000.0}),
    }),
  ],
)
