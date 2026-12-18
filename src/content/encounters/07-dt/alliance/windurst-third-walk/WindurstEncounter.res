open EncounterDefinition
module Data = WindurstState

type stone = {location: string}
type stoneContext = {event: stone}
type systemReset = {eventKind: systemEvent, match: systemMatch}
external asReset: systemReset => resetRule = "%identity"

let info = Data.info
let alert = {severity: Alert}
let alarm = {severity: Alarm}
let shantotto = Data.shantotto
let alexander = Data.alexander
let promathia = Data.promathia
let hollowKing = "Hollow King"
let shinryu = "Shinryu Paradox"
let medusa = "Medusa Swarmsinger"
let shantottoCast = castFrom(shantotto)
let alexanderCast = castFrom(alexander)
let promathiaCast = castFrom(promathia)
let kingCast = castFrom(hollowKing)
let shinryuCast = castFrom(shinryu)
let medusaCast = castFrom(medusa)

let personalEffect = ({event, world}: Data.effectContext) =>
  isTarget({event: {targetId: event.targetId}, world})

let stoneCrusher = ({event}: stoneContext): decision<Data.state> => {
  let direction = event.location == "3E" || event.location == "42" ? "E" : "W"
  let distance = event.location == "3E" || event.location == "40" ? "close" : "far"
  {
    alerts: [
      authoredAlert(
        "stoneCrusher",
        ~options={
          durationMs: 7000.0,
          values: dict{"direction": direction, "distance": distance},
        },
      ),
    ],
  }
}

let observeAspect = ({event, state}: Data.effectContext): decision<Data.state> => {
  let light = event.effectId == "14E8"
  {
    state: {...state, aspect: Null.make(light ? Data.Light : Data.Dark)},
    alerts: [authoredAlert(light ? "lightLater" : "darkLater", ~options=info)],
  }
}

let nebula = ({state}: Data.context): decision<Data.state> => {
  let key = switch state.aspect->Null.toOption {
  | Some(Light) => "upLightSafe"
  | Some(Dark) => "downDarkSafe"
  | None => "unknownSafe"
  }
  {alerts: [authoredAlert(key)]}
}

let rules = [
  bindMapEffect({
    id: "stone-crusher",
    eventKind: MapEffect,
    match: {flags: One("00800040"), location: Many(["3E", "40", "41", "42"])},
    postRun: stoneCrusher,
  }),
  bindMarker({
    id: "comet-collect",
    eventKind: HeadMarker,
    match: {markerId: One("0158")},
    condition: ({event, world}: Data.personal) => isTarget({event, world}),
    updateState: ({state}: Data.personal) => {...state, cometOnYou: true},
  }),
  bindMarker({
    id: "comet-call",
    eventKind: HeadMarker,
    match: {markerId: One("0158")},
    delayMs: Fixed(500.0),
    suppressMs: Fixed(5000.0),
    postRun: ({state}: Data.context) => {
      state: {...state, cometOnYou: false},
      alerts: [
        authoredAlert(state.cometOnYou ? "global.tankCleaveOnYou" : "global.avoidTankCleaves"),
      ],
    },
  }),
  bindEffect({
    id: "shinryu-aspect",
    eventKind: GainsEffect,
    match: {effectId: Many(["14E8", "14E9"])},
    condition: personalEffect,
    postRun: observeAspect,
  }),
  bindAbility({
    id: "shinryu-nebula",
    eventKind: StartsUsing,
    match: {abilityId: One("BFD9"), source: shinryu},
    postRun: nebula,
  }),
  bindEffect({
    id: "king-clashing",
    eventKind: GainsEffect,
    match: {effectId: One("4F7")},
    condition: ({event, world}: Data.personal) => isTarget({event, world}),
    updateState: ({state}: Data.personal) => {...state, tookTrailTower: true},
  }),
  bindAbility({
    id: "king-trail-towers",
    eventKind: StartsUsing,
    match: {abilityId: One("BFF4"), source: hollowKing},
    condition: ({state}: Data.context) => !state.tookTrailTower,
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("global.getTowers", ~options=info),
  }),
  medusaCast("medusa-petrifaction", One("C3B6"), callout("medusaGaze")),
  bindMarker({
    id: "arrow-clockwise",
    eventKind: HeadMarker,
    match: {markerId: Many(["02B3", "02B4", "02B5", "02B6"])},
    delayMs: Fixed(6000.0),
    alert: authoredAlert("arrowClockwise", ~options=info),
  }),
  bindMarker({
    id: "arrow-counterclockwise",
    eventKind: HeadMarker,
    match: {markerId: Many(["02B7", "02B8", "02B9", "02BA"])},
    delayMs: Fixed(6000.0),
    alert: authoredAlert("arrowCounterclockwise", ~options=info),
  }),
  kingCast("king-northwest", One("C000"), callout("northwest", ~options=info)),
  kingCast("king-northeast", One("BFFF"), callout("northeast", ~options=info)),
  kingCast("king-in-left", One("C005"), callout("inLeft", ~options=info)),
  kingCast("king-in-right", One("C006"), callout("inRight", ~options=info)),
  shantottoCast("shantotto-flare-play", One("C427"), aoe()),
  bindMarker({
    id: "shantotto-vidohunir",
    eventKind: HeadMarker,
    match: {markerId: One("023A")},
    response: tankCleave(),
  }),
  shantottoCast("shantotto-empirical-research", One("C41E"), callout("awayFront", ~options=alert)),
  shantottoCast("shantotto-superior-stone-aoe", One("C411"), aoe()),
  shantottoCast(
    "shantotto-circumscribed-fire-initial-call",
    One("C419"),
    callout("global.getUnder", ~options=info),
  ),
  bindMarker({
    id: "shantotto-thunder-and-error",
    eventKind: HeadMarker,
    match: {markerId: One("022E")},
    condition: isTarget,
    response: spread(),
  }),
  bindAbility({
    id: "shantotto-large-specimen",
    eventKind: StartsUsing,
    match: {abilityId: One("C40A"), source: shantotto},
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("shantotto-large-specimen", ~options=info),
  }),
  bindMarker({
    id: "shantotto-stardust-specimen",
    eventKind: HeadMarker,
    match: {markerId: One("013E")},
    response: stack(),
  }),
  bindAbility({
    id: "shantotto-shockwave",
    eventKind: StartsUsing,
    match: {abilityId: One("C40B"), source: shantotto},
    delayMs: Computed(ReactionTiming.beforeCastEnds(5000.0)),
    response: aoe(),
  }),
  bindMarker({
    id: "shantotto-hollow-king-final-exam-super-nova",
    eventKind: HeadMarker,
    match: {markerId: One("0131")},
    response: stack(),
  }),
  bindEffect({
    id: "shantotto-easterly-winds",
    eventKind: GainsEffect,
    match: {effectId: One("1516")},
    condition: isTarget,
    alert: authoredAlert("shantotto-easterly-winds", ~options=info),
  }),
  bindEffect({
    id: "shantotto-westerly-winds",
    eventKind: GainsEffect,
    match: {effectId: One("1517")},
    condition: isTarget,
    alert: authoredAlert("shantotto-westerly-winds", ~options=info),
  }),
  bindMarker({
    id: "lamia-no-2-pinning-shot",
    eventKind: HeadMarker,
    match: {markerId: One("01F2")},
    response: tankCleave(),
  }),
  onCast(
    "nemean-lion-fulmination-khalkeos",
    {abilityId: One("C3AC"), source: "Nemean Lion"},
    aoe(),
  ),
  medusaCast("medusa-swarmsinger-left-shadow-slash", One("C3B3"), goRight()),
  medusaCast("medusa-swarmsinger-right-shadow-slash", One("C3B2"), goLeft()),
  medusaCast("medusa-swarmsinger-bellowing-grunt", One("C3B7"), aoe()),
  medusaCast("medusa-swarmsinger-disregard", One("C3B4"), aoe()),
  alexanderCast("alexander-banishga-raidwide", One("C427"), aoe()),
  bindMarker({
    id: "alexander-banishga-spread",
    eventKind: HeadMarker,
    match: {markerId: One("00D7")},
    condition: isTarget,
    response: spread(),
  }),
  alexanderCast("alexander-impartial-ruling-left", One("C3E0"), rightThenLeft({})),
  alexanderCast("alexander-impartial-ruling-right", One("C3E1"), leftThenRight({})),
  bindAbility({
    id: "alexander-karmic-shielding",
    eventKind: StartsUsing,
    match: {abilityId: One("C5FE"), source: "Gordius System"},
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("alexander-karmic-shielding", ~options=alarm),
  }),
  alexanderCast("alexander-divine-judgment", One("C3E9"), aoe()),
  bindMarker({
    id: "alexander-divine-bolt",
    eventKind: HeadMarker,
    match: {markerId: One("01D7")},
    response: tankCleave(),
  }),
  bindMarker({
    id: "aw-aern-auroral-wind",
    eventKind: HeadMarker,
    match: {markerId: One("008B")},
    condition: isTarget,
    response: spread(),
  }),
  onCast("aw-aern-impact-stream", {abilityId: One("C535"), source: "Aw'aern"}, aoe()),
  promathiaCast("promathia-empty-salvation", One("C48D"), aoe()),
  bindMarker({
    id: "promathia-meteor",
    eventKind: HeadMarker,
    match: {markerId: One("01D2")},
    condition: isTarget,
    response: spread(),
  }),
  bindAbility({
    id: "promathia-infernal-deliverance-towers",
    eventKind: StartsUsing,
    match: {abilityId: One("C49E"), source: promathia},
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("global.getTowers", ~options=info),
  }),
  bindAbility({
    id: "promathia-infernal-deliverance-puddles",
    eventKind: ActionEffect,
    match: {abilityId: One("C49F"), source: promathia},
    suppressMs: Fixed(5000.0),
    alert: authoredAlert("moveAway", ~options=info),
  }),
  shinryuCast(
    "shinryu-cosmic-breath",
    One("BFD1"),
    callout("shinryu-cosmic-breath", ~options=info),
  ),
  shinryuCast("shinryu-cosmic-tail", One("BFD4"), callout("shinryu-cosmic-tail", ~options=info)),
  bindMarker({
    id: "shinryu-cataclysmic-vortex-look-away",
    eventKind: HeadMarker,
    match: {markerId: One("02A8")},
    condition: isTarget,
    alert: authoredAlert("lookAway", ~options=info),
  }),
  bindMarker({
    id: "shinryu-cataclysmic-vortex-look-towards",
    eventKind: HeadMarker,
    match: {markerId: One("02A9")},
    condition: isTarget,
    alert: authoredAlert("lookTowards", ~options=info),
  }),
  bindMarker({
    id: "shinryu-cataclysmic-vortex-stillness",
    eventKind: HeadMarker,
    match: {markerId: One("02AA")},
    condition: isTarget,
    alert: authoredAlert("stopEverything", ~options=alert),
  }),
  bindMarker({
    id: "shinryu-cataclysmic-vortex-motion",
    eventKind: HeadMarker,
    match: {markerId: One("02AB")},
    condition: isTarget,
    alert: authoredAlert("move", ~options=info),
  }),
  shinryuCast("shinryu-atomic-tail", One("BFEA"), callout("shinryu-atomic-tail", ~options=alert)),
  kingCast("hollow-king-empty-proclamation", One("C01B"), aoe()),
  kingCast(
    "hollow-king-cataclysmic-blade",
    One("C009"),
    callout("hollow-king-cataclysmic-blade", ~options=alert),
  ),
]

let encounter = define({
  id: "dt-alliance-windurst-third-walk",
  zoneId: Zone("558"),
  initialState: Data.initialState,
  resetOn: [
    actorControlReset(One("4000000F")),
    asReset({eventKind: SystemLogMessage, match: {id: One("7DE")}}),
  ],
  triggers: WindurstAlexanderPromathia.rules
  ->Array.concat(WindurstFirePlatforms.rules)
  ->Array.concat(rules),
})
