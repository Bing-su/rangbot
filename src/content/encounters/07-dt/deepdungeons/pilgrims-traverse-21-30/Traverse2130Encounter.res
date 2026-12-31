open EncounterDefinition

type cast = {abilityId: string, castTimeMs: float}
type context = {event: cast}

let source = "Forgiven Treachery"
type gripMove = {initial: string, followup: string}
let gripMoves = matchAbility([
  ("9E67", {initial: "global.goLeft", followup: "rightBehindHand"}),
  ("AF7F", {initial: "global.goRight", followup: "leftBehindHand"}),
])

let grip: executionMatch = {abilityId: Many(gripMoves.keys), source}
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
      match: asCastMatch(grip),
      postRun: ({event}: context) => {
        let key = gripMoves.require(event.abilityId).initial
        {alerts: [authoredAlert(key, ~options={durationMs: event.castTimeMs})]}
      },
    }),
    bindExecution({
      id: "salvations-reach",
      eventKind: ActionExecution,
      match: grip,
      postRun: ({event}: context) => {
        let key = gripMoves.require(event.abilityId).followup
        {alerts: [authoredAlert(key, ~options={durationMs: 8000.0})]}
      },
    }),
    onHeadMarker(
      "divine-favor",
      One("00C5"),
      callout("chasingAoeOnYou", ~options={durationMs: 12000.0}),
      ~condition=isTarget,
    ),
  ],
)
