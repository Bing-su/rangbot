open EncounterDefinition
module Data = JeunoState

type tether = {sourceId: string, targetId: string, source: string, target: string}
type tetherContext = {event: tether, world: Data.world}

let personalTether = ({event, world}: tetherContext) =>
  world.player.matches(event.sourceId) || world.player.matches(event.targetId)

let decisiveBattle = ({event}: tetherContext): decision<Data.state> => {
  let options = Data.alertFor(3000.0)
  let angel = if event.sourceId->String.startsWith("4") {
    Some(event.source)
  } else if event.targetId->String.startsWith("4") {
    Some(event.target)
  } else {
    None
  }
  let cue = switch angel {
  | None => authoredAlert("angels-decisive-battle.unknownAngel", ~options)
  | Some(angel) =>
    authoredAlert(
      "angels-decisive-battle.attackAngel",
      ~options={...options, values: dict{"angel": angel}},
    )
  }
  {alerts: [cue]}
}

let interruptCast = (id, source, abilityId) =>
  bindAbility({
    id,
    eventKind: StartsUsing,
    match: {source, abilityId: One(abilityId)},
    condition: Data.canInterrupt,
    alert: authoredAlert("common.interruptTarget", ~options=Data.alarmFor(5000.0)),
    resolve: Data.sourceName,
  })

let rules = [
  bindTether({
    id: "angels-decisive-battle",
    eventKind: Tether,
    match: {id: One("012B")},
    condition: personalTether,
    postRun: decisiveBattle,
  }),
  bindMarker({
    id: "angels-cloudsplitter-collect",
    eventKind: HeadMarker,
    match: {markerId: One("01D0")},
    updateState: ({state, event}: Data.targetMarkerContext) => {
      ...state,
      splitterTargets: state.splitterTargets->Array.concat([event.targetId]),
    },
  }),
  bindAbility({
    id: "angels-cloudsplitter-call",
    eventKind: StartsUsing,
    match: {source: "Ark Angel MR", abilityId: One("A076")},
    suppressMs: Fixed(1000.0),
    delayMs: Fixed(500.0),
    postRun: ({state, world}: Data.playerContext) => {
      state: {...state, splitterTargets: []},
      alerts: [
        Data.cleaveWarning(
          world,
          state.splitterTargets,
          "angels-cloudsplitter-call.avoidCleave",
          3000.0,
        ),
      ],
    },
  }),
  bindAbility({
    id: "angels-gekko",
    eventKind: StartsUsing,
    match: {source: "Ark Angel GK", abilityId: One("A07A")},
    condition: Data.otherCaster,
    postRun: ({event}: Data.castContext) => {
      alerts: [
        authoredAlert(
          "common.lookAwayFromTarget",
          ~options={
            ...Data.alertFor(event.castTimeMs),
            values: dict{"name": event.source},
          },
        ),
      ],
    },
  }),
  interruptCast("angels-meteor", "Ark Angel TT", "A08A"),
  bindAbility({
    id: "spiral-finish",
    eventKind: StartsUsing,
    match: {source: "Ark Angel MR", abilityId: One("A06C")},
    delayMs: Fixed(5500.0),
    response: knockback(~options={durationMs: 3000.0}, ()),
  }),
  bindMarker({
    id: "angels-havoc-spiral-clockwise",
    eventKind: HeadMarker,
    match: {markerId: One("00A7")},
    alert: authoredAlert("angels-havoc-spiral-clockwise.clockwise", ~options=Data.infoFor(5000.0)),
  }),
  bindMarker({
    id: "angels-havoc-spiral-counterclockwise",
    eventKind: HeadMarker,
    match: {markerId: One("00A8")},
    alert: authoredAlert(
      "angels-havoc-spiral-counterclockwise.counterclockwise",
      ~options=Data.infoFor(5000.0),
    ),
  }),
  onCast(
    "angels-dragonfall",
    {source: "Ark Angel GK", abilityId: One("A07E")},
    callout("angels-dragonfall.stacks", ~options=Data.alertFor(3000.0)),
  ),
  bindMarker({
    id: "angels-arrogance-incarnate",
    eventKind: HeadMarker,
    match: {markerId: One("0131")},
    response: stack(~options={durationMs: 3000.0}, ()),
  }),
  onCast(
    "angels-guillotine",
    {source: "Ark Angel TT", abilityId: One("A067")},
    getBehind(~options={durationMs: 10000.0}, ()),
  ),
  onCast(
    "angels-dominion-slash",
    {source: "Ark Angel EV", abilityId: One("A085")},
    aoe(~options={durationMs: 3000.0}, ()),
  ),
  onCast(
    "angels-holy",
    {source: "Ark Angel EV", abilityId: One("A089")},
    aoe(~options={durationMs: 3000.0}, ()),
  ),
  bindCombatant({
    id: "angels-proud-palisade",
    eventKind: AddedCombatant,
    match: {npcBaseId: One("18260")},
    alert: authoredAlert("angels-proud-palisade.killShield", ~options=Data.alertFor(3000.0)),
  }),
  bindEffect({
    id: "angels-mijin-gakure",
    eventKind: LosesEffect,
    match: {effectId: One("1140")},
    condition: Data.canInterrupt,
    alert: authoredAlert("angels-mijin-gakure.interruptHM", ~options=Data.alarmFor(3000.0)),
  }),
  bindTether({
    id: "angels-chasing-tether",
    eventKind: Tether,
    match: {id: One("0125")},
    condition: personalTether,
    alert: authoredAlert("angels-chasing-tether.runFromTether", ~options=Data.alertFor(10000.0)),
  }),
  interruptCast("angels-critical-reaver", "Ark Angel HM", "A13B"),
]
