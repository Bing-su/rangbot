open EncounterDefinition

type interferon = {actorId: string, instruction: string}
type marker = | @as("tankbuster") Tankbuster | @as("spread") Spread
type state = {
  interferons: array<interferon>,
  markedForDisinfection: bool,
  marker00DA: Null.t<marker>,
}
type stateContext = {state: state}
type combatant = {id: string, npcNameId: string}
type purgeContext = {state: state, event: combatant}
type markContext = {state: state, event: targetEvent, world: targetWorld}
type arena = {source: string, room: string, marker: Null.t<marker>}

let antivirus = "Antivirus X"
let amalgam = "Amalgam"
let eliminator = "Eliminator"
let antivirusCast = castFrom(antivirus)
let amalgamCast = castFrom(amalgam)
let eliminatorCast = castFrom(eliminator)

let initialState = () => {
  interferons: [],
  markedForDisinfection: false,
  marker00DA: Null.null,
}

// Either a seal or a cast from the arena boss identifies which mechanic uses 00DA.
let arenaEvidence = [
  {source: antivirus, room: "1104", marker: Null.null},
  {source: amalgam, room: "118F", marker: Null.make(Tankbuster)},
  {source: eliminator, room: "1193", marker: Null.make(Spread)},
]
let markerEvidence = arenaEvidence->Array.flatMap(({source, room, marker}) => {
  let setMarker = ({state}: stateContext) => {...state, marker00DA: marker}
  [
    bindSystemLog({
      id: "marker-arena-" ++ room,
      eventKind: SystemLogMessage,
      match: {id: Many(["7DC", "7DD"]), param1: One(room)},
      updateState: setMarker,
    }),
    bindSourceCast({
      id: "marker-boss-" ++ room,
      eventKind: StartsUsing,
      match: {source: source},
      condition: ({state}: stateContext) =>
        !Null.equal(state.marker00DA, marker, (previous, next) => previous == next),
      updateState: setMarker,
    }),
  ]
})

let collectInterferon = ({event, state}: purgeContext) => {
  let instruction = event.npcNameId == "12843" ? "avoid" : "in"
  let interferons = state.interferons->Array.concat([{actorId: event.id, instruction}])
  {...state, interferons}
}

let purgeOrder = ({state}: purgeContext): option<decision<state>> =>
  switch state.interferons {
  | [first, second, third, fourth, fifth] =>
    Some({
      state: {...state, interferons: []},
      alerts: [
        authoredAlert(
          "interferonOrder",
          ~options={
            severity: Info,
            durationMs: 15000.0,
            values: dict{
              "first": first.instruction,
              "second": second.instruction,
              "third": third.instruction,
              "fourth": fourth.instruction,
              "fifth": fifth.instruction,
            },
          },
        ),
      ],
    })
  | _ => None
  }

let isOnPlayer = ({event, world}: markContext) => isTarget({event, world})

let encounter = define({
  id: "dt-dungeon-alexandria",
  zoneId: Zone("4AF"),
  initialState,
  triggers: [
    ...markerEvidence,
    antivirusCast("immune-response-front", One("8E1A"), callout("global.sides")),
    antivirusCast("immune-response-sides", One("8E1C"), callout("goFront")),
    bindCombatantDecision({
      id: "interferon-order",
      eventKind: AddedCombatant,
      match: {npcNameId: Many(["12842", "12843"])},
      condition: ({event, state}: purgeContext) =>
        !Array.some(state.interferons, observer => observer.actorId == event.id),
      updateState: collectInterferon,
      delayMs: Fixed(500.0),
      postRun: purgeOrder,
    }),
    bindAbilitySources({
      id: "purge-resolved",
      eventKind: ActionEffect,
      match: {abilityId: Many(["8E1E", "8E1F"]), sources: Many(["Interferon R", "Interferon C"])},
      updateState: ({state}: stateContext) => {...state, interferons: []},
    }),
    bindMarkerDecision({
      id: "disinfection",
      eventKind: HeadMarker,
      match: {markerId: One("0158")},
      updateState: (context: markContext) => {
        ...context.state,
        markedForDisinfection: isOnPlayer(context),
      },
      postRun: context =>
        isOnPlayer(context) ? Some({alerts: [authoredAlert("avoidStackWithCleave")]}) : None,
    }),
    bindMarker({
      id: "quarantine",
      eventKind: HeadMarker,
      match: {markerId: One("003E")},
      delayMs: Fixed(500.0),
      guard: ({state}: stateContext) => !state.markedForDisinfection,
      response: stack(),
    }),
    bindAbility({
      id: "disinfection-resolved",
      eventKind: ActionEffect,
      match: {abilityId: One("8E21"), source: antivirus},
      updateState: ({state}: stateContext) => {...state, markedForDisinfection: false},
    }),
    antivirusCast("cytolysis", One("8E23"), aoe()),
    amalgamCast("amalgam-raidwide", Many(["8DF1", "8DE3"]), aoe()),
    amalgamCast("supercell-matrix-triangle", One("98E0"), callout("outsideLightningTriangle")),
    bindAbility({
      id: "supercell-matrix-lasers",
      eventKind: StartsUsing,
      match: {abilityId: One("98E2"), source: amalgam},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("avoidWallLasers"),
    }),
    amalgamCast("centralized-current", One("8DE7"), callout("global.sides")),
    amalgamCast("split-current", One("8DEB"), callout("getMiddle")),
    bindMarker({
      id: "static-spark",
      eventKind: HeadMarker,
      match: {markerId: One("008B")},
      condition: isTarget,
      response: spread(),
    }),
    bindMarker({
      id: "amalgamight",
      eventKind: HeadMarker,
      match: {markerId: One("00DA")},
      condition: ({state}: stateContext) => state.marker00DA->Null.toOption == Some(Tankbuster),
      response: tankBuster({}),
    }),
    bindMarker({
      id: "superbolt",
      eventKind: HeadMarker,
      match: {markerId: One("00A1")},
      response: stack(),
    }),
    amalgamCast("ternary-charge", One("9955"), callout("outThenIn", ~options={severity: Info})),
    eliminatorCast("disruption", One("8F9D"), aoe()),
    eliminatorCast("partition-left", One("9951"), goRight()),
    eliminatorCast("partition-right", Many(["985F", "9946"]), goLeft()),
    eliminatorCast("terminate", One("9ABF"), callout("avoidHandLaser")),
    bindAbility({
      id: "halo-of-destruction",
      eventKind: StartsUsing,
      match: {abilityId: One("9AC0"), source: eliminator},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("underElimbit"),
    }),
    bindMarker({
      id: "electray",
      eventKind: HeadMarker,
      match: {markerId: One("00DA")},
      condition: (context: markContext) =>
        context.state.marker00DA->Null.toOption == Some(Spread) && isOnPlayer(context),
      response: spread(),
    }),
    onActionEffect(
      "eliminator-stack",
      {abilityId: Many(["8FAA", "8FB2"]), source: eliminator},
      stack(),
    ),
    bindAbility({
      id: "holo-ark",
      eventKind: ActionEffect,
      match: {abilityId: One("8FB5"), source: eliminator},
      updateState: ({state}: stateContext) => {...state, marker00DA: Null.make(Spread)},
      delayMs: Fixed(5000.0),
      response: aoe(),
    }),
    eliminatorCast("impact", One("8FBA"), knockback()),
    bindMarker({
      id: "light-of-salvation",
      eventKind: HeadMarker,
      match: {markerId: One("0216")},
      condition: isTarget,
      response: spread(),
    }),
    eliminatorCast("elimination", One("8FBB"), callout("avoidMultipleLasers")),
  ],
})
