open EncounterDefinition
module Data = CloudOfDarknessState

type state = Data.state
type player = {
  matches: string => bool,
  hasCapability: string => bool,
  isRole: string => bool,
}
type actor = {matches: string => bool}
type partyMember = {inParty: bool, id: string}
type rosterEvent = {party: array<partyMember>}
type roster = {event: rosterEvent}
type partyWorld = {
  player: player,
  actor: option<string> => actor,
  partyRoster: unit => option<roster>,
}
type effect = {targetId: string, count: string}
type partyEffect = {event: effect, world: partyWorld}
type cast = {abilityId: string}
type bossCast = {state: state, event: cast}
type embraceCapture = {direction: Data.embrace}
type embraceContext = {
  ...targetedEffectContext,
  state: state,
  capture: embraceCapture,
}

@val @scope("Number") external parseInt: (string, int) => float = "parseInt"

let boss = Data.boss
let info = Data.info
let cast = castFrom(boss)
let bladeDirections = matchAbility([("9DFD", Data.Left), ("9DFB", Data.Right), ("9DFF", Data.Out)])

let isLocalParty = ({event, world}: partyEffect) => {
  if world.player.matches(event.targetId) {
    true
  } else {
    let target = world.actor(Some(event.targetId))
    world.partyRoster()->Option.mapOr(false, roster =>
      roster.event.party->Array.some(member => member.inParty && target.matches(member.id))
    )
  }
}

let announceBlade = ({event, state}: bossCast): decision<state> => {
  let direction = bladeDirections.get(event.abilityId)->Option.getOr(Data.Out)->Data.bladeKey
  switch state.bladeFollowup->Null.toOption {
  | None => {alerts: [authoredAlert("blade." ++ direction, ~options=info)]}
  | Some(followup) => {
      state: {...state, bladeFollowup: Null.null},
      alerts: [
        authoredAlert(
          "bladeCombo",
          ~options={
            ...info,
            durationMs: 7000.0,
            values: dict{"direction": direction, "followup": Data.followupKey(followup)},
          },
        ),
      ],
    }
  }
}

let deadlyEmbrace = bindEffectPosition({
  id: "deadly-embrace",
  eventKind: GainsEffect,
  match: {effectId: One("1055")},
  condition: ({event, world}: embraceContext) => isEffectTarget({event, world}),
  capture: ({state}: embraceContext): embraceCapture => {direction: state.embrace},
  delayMs: Computed(
    ({event}: embraceContext) => ReactionTiming.remaining(event.durationMs, 7000.0),
  ),
  postRun: ({capture}: embraceContext) => {
    alerts: [
      authoredAlert(
        "embrace." ++ Data.embraceKey(capture.direction),
        ~options={
          ...info,
          durationMs: 7000.0,
        },
      ),
    ],
  },
})

let rules = [
  bindEffect({
    id: "cleanse-doom",
    eventKind: GainsEffect,
    match: {effectId: One("D24")},
    condition: (context: partyEffect) =>
      context.world.player.hasCapability("cleanse") && isLocalParty(context),
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("cleanseDoom"),
  }),
  bindEffect({
    id: "lightning-resistance-swap",
    eventKind: GainsEffect,
    match: {effectId: One("1122")},
    condition: (context: partyEffect) =>
      context.world.player.isRole("tank") &&
      parseInt(context.event.count, 16) >= 5.0 &&
      isLocalParty(context),
    alert: authoredAlert("tankSwap"),
  }),
  bindAbility({
    id: "blade-followup",
    eventKind: StartsUsing,
    match: {abilityId: Many(["9E53", "9E54"]), source: boss},
    updateState: ({event, state}: bossCast) => {
      ...state,
      bladeFollowup: Null.make(event.abilityId == "9E53" ? Data.Death : Data.Aero),
    },
  }),
  bindAbility({
    id: "blade-of-darkness",
    eventKind: StartsUsing,
    match: {abilityId: Many(["9DFD", "9DFB", "9DFF"]), source: boss},
    suppressMs: Fixed(2000.0),
    postRun: announceBlade,
  }),
  cast("deluge-of-darkness", Many(["9E3D", "9E01"]), callout("bleedAoe")),
  bindAbility({
    id: "grim-embrace",
    eventKind: StartsUsing,
    match: {abilityId: Many(["9E39", "9E3A"]), source: boss},
    updateState: ({event, state}: bossCast) => {
      ...state,
      embrace: event.abilityId == "9E39" ? Data.Back : Data.Front,
    },
  }),
  deadlyEmbrace,
  cast("rapid-sequence-particle-beam", One("9E40"), callout("allianceWildCharge", ~options=info)),
  cast("unholy-darkness", One("A12D"), callout("global.healerGroups", ~options=info)),
  bindMarker({
    id: "flare-marker",
    eventKind: HeadMarker,
    match: {markerId: One("015A")},
    condition: isTarget,
    alert: authoredAlert("flareOnYou"),
  }),
  cast("break-iv", One("9E4F"), callout("lookAway", ~options=info)),
  cast("death-iv", One("9E43"), callout("farThenIn", ~options=info)),
  cast("aero-iv", One("9E4C"), knockback()),
  cast("raidwides", Many(["9E3E", "9E07", "9E08"]), aoe()),
]

let encounter = define({
  id: "dt-alliance-cloud-of-darkness-chaotic",
  zoneId: Zone("4D9"),
  initialState: Data.initialState,
  resetOn: [actorControlReset(One("4000000F"))],
  triggers: rules->Array.concat(CloudOfDarknessTiles.rules),
})
