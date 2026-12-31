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

let antivirus = enemy("Antivirus X")
let amalgam = enemy("Amalgam")
let eliminator = enemy("Eliminator")

let initialState = () => {
  interferons: [],
  markedForDisinfection: false,
  marker00DA: Null.null,
}

// Either a seal or a cast from the arena boss identifies which mechanic uses 00DA.
let arenaEvidence = [
  {source: antivirus.name, room: "1104", marker: Null.null},
  {source: amalgam.name, room: "118F", marker: Null.make(Tankbuster)},
  {source: eliminator.name, room: "1193", marker: Null.make(Spread)},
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
    DungeonArena.opening(Many(arenaEvidence->Array.map(arena => arena.room)), initialState),
    ...markerEvidence,
    antivirus.cast("immune-response-front", ["8E1A"], callout("global.sides")),
    antivirus.cast("immune-response-sides", ["8E1C"], callout("goFront")),
    bindCombatantDecision({
      id: "interferon-order",
      eventKind: AddedCombatant,
      match: {npcNameId: Many(["12842", "12843"])},
      condition: ({event, state}: purgeContext) =>
        !Array.some(state.interferons, observer => observer.actorId == event.id),
      updateState: collectInterferon,
      delayMs: Fixed(500.0),
      task: {cancelOn: {triggerId: Many([DungeonArena.openingId, "purge-resolved"])}},
      postRun: purgeOrder,
    }),
    bindExecutionSources({
      id: "purge-resolved",
      eventKind: ActionExecution,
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
      task: {cancelOn: DungeonArena.cancelOnOpening},
      guard: ({state}: stateContext) => !state.markedForDisinfection,
      response: stack(),
    }),
    bindExecution({
      id: "disinfection-resolved",
      eventKind: ActionExecution,
      match: {abilityId: One("8E21"), source: antivirus.name},
      updateState: ({state}: stateContext) => {...state, markedForDisinfection: false},
    }),
    antivirus.cast("cytolysis", ["8E23"], aoe()),
    amalgam.cast("amalgam-raidwide", ["8DF1", "8DE3"], aoe()),
    amalgam.cast("supercell-matrix-triangle", ["98E0"], callout("outsideLightningTriangle")),
    amalgam.cast(
      "supercell-matrix-lasers",
      ["98E2"],
      callout("avoidWallLasers"),
      ~suppressMs=1000.0,
    ),
    amalgam.cast("centralized-current", ["8DE7"], callout("global.sides")),
    amalgam.cast("split-current", ["8DEB"], callout("getMiddle")),
    onHeadMarker("static-spark", One("008B"), spread(), ~condition=isTarget),
    onHeadMarker("amalgamight", One("00DA"), tankBuster(), ~condition=({state}: stateContext) =>
      state.marker00DA->Null.toOption == Some(Tankbuster)
    ),
    onHeadMarker("superbolt", One("00A1"), stack()),
    amalgam.cast("ternary-charge", ["9955"], callout("outThenIn", ~options=info)),
    eliminator.cast("disruption", ["8F9D"], aoe()),
    eliminator.cast("partition-left", ["9951"], goRight()),
    eliminator.cast("partition-right", ["985F", "9946"], goLeft()),
    eliminator.cast("terminate", ["9ABF"], callout("avoidHandLaser")),
    eliminator.cast("halo-of-destruction", ["9AC0"], callout("underElimbit"), ~suppressMs=1000.0),
    onHeadMarker("electray", One("00DA"), spread(), ~condition=(context: markContext) =>
      context.state.marker00DA->Null.toOption == Some(Spread) && isOnPlayer(context)
    ),
    eliminator.hit("eliminator-stack", ["8FAA", "8FB2"], stack(), ~targetIndex=0),
    bindExecution({
      id: "holo-ark",
      eventKind: ActionExecution,
      match: {abilityId: One("8FB5"), source: eliminator.name},
      updateState: ({state}: stateContext) => {...state, marker00DA: Null.make(Spread)},
      delayMs: Fixed(5000.0),
      task: {cancelOn: DungeonArena.cancelOnOpening},
      response: aoe(),
    }),
    eliminator.cast("impact", ["8FBA"], knockback()),
    onHeadMarker("light-of-salvation", One("0216"), spread(), ~condition=isTarget),
    eliminator.cast("elimination", ["8FBB"], callout("avoidMultipleLasers")),
  ],
})
