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

let boss = Data.boss
let cast = castFrom(boss)
let cloud = enemy(boss)
let bladeDirections = cloud.casts([("9DFD", "left"), ("9DFB", "right"), ("9DFF", "out")])
let bladeFollowups = cloud.casts([("9E53", "death"), ("9E54", "aero")])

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

let announceBlade = ((direction, followup)) =>
  switch followup {
  | None => Observation.show("blade." ++ direction, ~options=info)
  | Some(followup) =>
    Observation.show(
      "bladeCombo",
      ~options={
        ...info,
        durationMs: 7000.0,
        values: dict{"direction": direction, "followup": followup},
      },
    )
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
  onGainsEffect(
    "cleanse-doom",
    {effectId: One("D24")},
    callout("cleanseDoom"),
    ~condition=(context: partyEffect) =>
      context.world.player.hasCapability("cleanse") && isLocalParty(context),
    ~suppressMs=1000.0,
  ),
  onGainsEffect(
    "lightning-resistance-swap",
    {effectId: One("1122")},
    callout("tankSwap"),
    ~condition=(context: partyEffect) =>
      context.world.player.isRole("tank") &&
      Float.parseInt(context.event.count, ~radix=16) >= 5.0 &&
      isLocalParty(context),
  ),
  Observation.onEach(
    "blade-of-darkness",
    bladeDirections,
    ~latest=bladeFollowups,
    ~access=Once,
    ~suppressMs=2000.0,
    announceBlade,
  ),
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
  onHeadMarker("flare-marker", One("015A"), callout("flareOnYou"), ~condition=isTarget),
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
