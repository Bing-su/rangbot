open EncounterDefinition

type state = {roarCount: int, stakeCount: int, personalFlare: bool}
type stateContext = {state: state}
type namedTarget = {sourceId: string, targetId: string}
type actor = {matches: string => bool}
type player = ActorView.t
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
      eventId: One("fight/main/fell-swoop-2651"),
      beforeMs: 5000.0,
      alert: authoredAlert("global.bigAoe"),
    }),
    cast("heavenly-strike", One("9BFB"), tankCleave(~options={severity: Alert}, ())),
    cast("sweep-intermission", One("9C15"), callout("global.getIn")),
    cast("sweep-standard", One("9BFC"), getBehind()),
    cast("storm-pulse", One("9BFD"), aoe()),
    onCast(
      "distant-clap",
      {abilityId: One("9BFE"), source, target: source},
      callout("global.getUnder", ~options=info),
      ~condition=({event, state, world}: abilityContext) =>
        world.actor(event.sourceId).matches(event.targetId) && !state.personalFlare,
      ~delayMs=Fixed(100.0),
    ),
    onCast(
      "state-of-shock",
      {abilityId: One("9C01"), source},
      callout("provokeBoss"),
      ~condition=({world}: abilityContext) => world.player.isRole("tank", None),
      ~delayMs=Computed(
        ({event, world}: abilityContext) =>
          world.player.matches(Some(event.targetId)) ? 12000.0 : 0.0,
      ),
    ),
    bindAbility({
      id: "roar-of-thunder",
      eventKind: StartsUsing,
      match: {abilityId: One("9C19"), source: "Hakutei"},
      updateState: ({state}: roleContext) => {...state, roarCount: state.roarCount + 1},
      delayMs: Fixed(14000.0),
      guard: ({state, world}: roleContext) =>
        state.roarCount == 2 && Responses.tankOrBlueMage(world.player),
      alert: authoredAlert("tankLimitBreak", ~options={severity: Alarm}),
    }),
    onHeadMarker("gale-force", One("0065"), callout("dropBubble"), ~condition=isTarget),
    onGainsEffect(
      "ominous-wind",
      {effectId: One("5C9")},
      callout("pinkBubble"),
      ~condition=isTarget,
    ),
    onHeadMarker(
      "aratama",
      One("0004"),
      callout("puddlesOnYou", ~options={severity: Alarm}),
      ~condition=isTarget,
    ),
    bindMarker({
      id: "white-herald",
      eventKind: HeadMarker,
      match: {markerId: One("0057")},
      condition: ({event, world}: abilityContext) => world.player.matches(Some(event.targetId)),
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
      condition: ({world}: roleContext) => Responses.tankOrBlueMage(world.player),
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
