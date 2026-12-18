open EncounterDefinition

type state = {roarCount: int, stakeCount: int, personalFlare: bool}
type stateContext = {state: state}
type namedTarget = {sourceId: string, targetId: string}
type actor = {matches: string => bool}
type player = {isRole: string => bool, isJob: string => bool}
type world = {actor: string => actor, player: player}
type abilityContext = {event: namedTarget, state: state, world: world}
type roleContext = {state: state, world: world}
type countedCast = {
  id: string,
  eventKind: abilityEvent,
  match: castMatch,
  updateState: stateContext => state,
  resolve: stateContext => dict<int>,
  alert: authoredAlert,
}

@module("#src/content/Responses.res.js") external tankOrBlueMage: player => bool = "tankOrBlueMage"
external asTargetWorld: world => targetWorld = "%identity"
external bindCountedCast: countedCast => trigger = "%identity"

let source = "Byakko"
let cast = castFrom(source)
let info = {severity: Info}

let encounter = define({
  id: "dt-trial-byakko-un",
  zoneId: Zone("4D7"),
  initialState: () => {roarCount: 0, stakeCount: 0, personalFlare: false},
  triggers: [
    bindTimelineCue({
      id: "fell-swoop",
      on: {kind: TimelineCue, eventId: One("fight/main/fell-swoop-2651"), beforeMs: 5000.0},
      alert: authoredAlert("global.bigAoe"),
    }),
    cast("heavenly-strike", One("9BFB"), tankCleave(~options={severity: Alert}, ())),
    cast("sweep-intermission", One("9C15"), callout("global.getIn")),
    cast("sweep-standard", One("9BFC"), getBehind()),
    cast("storm-pulse", One("9BFD"), aoe()),
    bindAbility({
      id: "distant-clap",
      eventKind: StartsUsing,
      match: {abilityId: One("9BFE"), source, target: source},
      condition: ({event, state, world}: abilityContext) =>
        world.actor(event.sourceId).matches(event.targetId) && !state.personalFlare,
      delayMs: Fixed(100.0),
      alert: authoredAlert("global.getUnder", ~options=info),
    }),
    bindAbility({
      id: "state-of-shock",
      eventKind: StartsUsing,
      match: {abilityId: One("9C01"), source},
      condition: ({world}: abilityContext) => world.player.isRole("tank"),
      delayMs: Computed(
        ({event, world}: abilityContext) =>
          isTarget({event: {targetId: event.targetId}, world: asTargetWorld(world)})
            ? 12000.0
            : 0.0,
      ),
      alert: authoredAlert("provokeBoss"),
    }),
    bindAbility({
      id: "roar-of-thunder",
      eventKind: StartsUsing,
      match: {abilityId: One("9C19"), source: "Hakutei"},
      updateState: ({state}: roleContext) => {...state, roarCount: state.roarCount + 1},
      delayMs: Fixed(14000.0),
      guard: ({state, world}: roleContext) => state.roarCount == 2 && tankOrBlueMage(world.player),
      alert: authoredAlert("tankLimitBreak", ~options={severity: Alarm}),
    }),
    bindMarker({
      id: "gale-force",
      eventKind: HeadMarker,
      match: {markerId: One("0065")},
      condition: isTarget,
      alert: authoredAlert("dropBubble"),
    }),
    bindEffect({
      id: "ominous-wind",
      eventKind: GainsEffect,
      match: {effectId: One("5C9")},
      condition: isTarget,
      alert: authoredAlert("pinkBubble"),
    }),
    bindMarker({
      id: "aratama",
      eventKind: HeadMarker,
      match: {markerId: One("0004")},
      condition: isTarget,
      alert: authoredAlert("puddlesOnYou", ~options={severity: Alarm}),
    }),
    bindMarker({
      id: "white-herald",
      eventKind: HeadMarker,
      match: {markerId: One("0057")},
      condition: ({event, world}: abilityContext) =>
        isTarget({event: {targetId: event.targetId}, world: asTargetWorld(world)}),
      updateState: ({state}: abilityContext) => {...state, personalFlare: true},
      alert: authoredAlert("awayFromGroup"),
    }),
    bindAbility({
      id: "white-herald-resolved",
      eventKind: ActionEffect,
      match: {abilityId: One("9C1A"), source: "Hakutei"},
      updateState: ({state}: stateContext) => {...state, personalFlare: false},
    }),
    bindBattleTalk({
      id: "tiger-add",
      eventKind: BattleTalk2,
      match: {instanceContentTextId: One("48AE")},
      condition: ({world}: roleContext) => tankOrBlueMage(world.player),
      alert: authoredAlert("tigerAdd", ~options=info),
    }),
    bindCountedCast({
      id: "highest-stakes",
      eventKind: StartsUsing,
      match: {abilityId: One("9C03"), source},
      updateState: ({state}: stateContext) => {...state, stakeCount: state.stakeCount + 1},
      resolve: ({state}: stateContext) => dict{"num": state.stakeCount},
      alert: authoredAlert("stackNumber", ~options=info),
    }),
    bindAbility({
      id: "highest-stakes-cleanup",
      eventKind: StartsUsing,
      match: {abilityId: One("9C03"), source},
      delayMs: Fixed(20000.0),
      postRun: ({state}: stateContext) => {state: {...state, stakeCount: 0}},
    }),
  ],
})
