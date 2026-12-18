open EncounterDefinition
module Data = WindurstState

type stone = {location: string}
type stoneContext = {event: stone}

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
  onCast(
    "king-trail-towers",
    {abilityId: One("BFF4"), source: hollowKing},
    callout("global.getTowers", ~options=info),
    ~condition=({state}: Data.context) => !state.tookTrailTower,
    ~suppressMs=1000.0,
  ),
  medusaCast("medusa-petrifaction", One("C3B6"), callout("medusaGaze")),
  onHeadMarker(
    "arrow-clockwise",
    Many(["02B3", "02B4", "02B5", "02B6"]),
    callout("arrowClockwise", ~options=info),
    ~delayMs=6000.0,
  ),
  onHeadMarker(
    "arrow-counterclockwise",
    Many(["02B7", "02B8", "02B9", "02BA"]),
    callout("arrowCounterclockwise", ~options=info),
    ~delayMs=6000.0,
  ),
  kingCast("king-northwest", One("C000"), callout("northwest", ~options=info)),
  kingCast("king-northeast", One("BFFF"), callout("northeast", ~options=info)),
  kingCast("king-in-left", One("C005"), callout("inLeft", ~options=info)),
  kingCast("king-in-right", One("C006"), callout("inRight", ~options=info)),
  shantottoCast("shantotto-flare-play", One("C427"), aoe()),
  onHeadMarker("shantotto-vidohunir", One("023A"), tankCleave()),
  shantottoCast("shantotto-empirical-research", One("C41E"), callout("awayFront", ~options=alert)),
  shantottoCast("shantotto-superior-stone-aoe", One("C411"), aoe()),
  shantottoCast(
    "shantotto-circumscribed-fire-initial-call",
    One("C419"),
    callout("global.getUnder", ~options=info),
  ),
  onHeadMarker("shantotto-thunder-and-error", One("022E"), spread(), ~condition=isTarget),
  onCast(
    "shantotto-large-specimen",
    {abilityId: One("C40A"), source: shantotto},
    callout("shantotto-large-specimen", ~options=info),
    ~suppressMs=1000.0,
  ),
  onHeadMarker("shantotto-stardust-specimen", One("013E"), stack()),
  onCast(
    "shantotto-shockwave",
    {abilityId: One("C40B"), source: shantotto},
    aoe(),
    ~delayMs=beforeCastEnds(5000.0),
  ),
  onHeadMarker("shantotto-hollow-king-final-exam-super-nova", One("0131"), stack()),
  onGainsEffect(
    "shantotto-easterly-winds",
    {effectId: One("1516")},
    callout("shantotto-easterly-winds", ~options=info),
    ~condition=isTarget,
  ),
  onGainsEffect(
    "shantotto-westerly-winds",
    {effectId: One("1517")},
    callout("shantotto-westerly-winds", ~options=info),
    ~condition=isTarget,
  ),
  onHeadMarker("lamia-no-2-pinning-shot", One("01F2"), tankCleave()),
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
  onHeadMarker("alexander-banishga-spread", One("00D7"), spread(), ~condition=isTarget),
  alexanderCast("alexander-impartial-ruling-left", One("C3E0"), rightThenLeft()),
  alexanderCast("alexander-impartial-ruling-right", One("C3E1"), leftThenRight()),
  onCast(
    "alexander-karmic-shielding",
    {abilityId: One("C5FE"), source: "Gordius System"},
    callout("alexander-karmic-shielding", ~options=alarm),
    ~suppressMs=1000.0,
  ),
  alexanderCast("alexander-divine-judgment", One("C3E9"), aoe()),
  onHeadMarker("alexander-divine-bolt", One("01D7"), tankCleave()),
  onHeadMarker("aw-aern-auroral-wind", One("008B"), spread(), ~condition=isTarget),
  onCast("aw-aern-impact-stream", {abilityId: One("C535"), source: "Aw'aern"}, aoe()),
  promathiaCast("promathia-empty-salvation", One("C48D"), aoe()),
  onHeadMarker("promathia-meteor", One("01D2"), spread(), ~condition=isTarget),
  onCast(
    "promathia-infernal-deliverance-towers",
    {abilityId: One("C49E"), source: promathia},
    callout("global.getTowers", ~options=info),
    ~suppressMs=1000.0,
  ),
  onActionExecution(
    "promathia-infernal-deliverance-puddles",
    {abilityId: One("C49F"), source: promathia},
    callout("moveAway", ~options=info),
    ~suppressMs=5000.0,
  ),
  shinryuCast(
    "shinryu-cosmic-breath",
    One("BFD1"),
    callout("shinryu-cosmic-breath", ~options=info),
  ),
  shinryuCast("shinryu-cosmic-tail", One("BFD4"), callout("shinryu-cosmic-tail", ~options=info)),
  onHeadMarker(
    "shinryu-cataclysmic-vortex-look-away",
    One("02A8"),
    callout("lookAway", ~options=info),
    ~condition=isTarget,
  ),
  onHeadMarker(
    "shinryu-cataclysmic-vortex-look-towards",
    One("02A9"),
    callout("lookTowards", ~options=info),
    ~condition=isTarget,
  ),
  onHeadMarker(
    "shinryu-cataclysmic-vortex-stillness",
    One("02AA"),
    callout("stopEverything", ~options=alert),
    ~condition=isTarget,
  ),
  onHeadMarker(
    "shinryu-cataclysmic-vortex-motion",
    One("02AB"),
    callout("move", ~options=info),
    ~condition=isTarget,
  ),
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
  resetOn: [actorControlReset(One("4000000F")), systemLogReset({id: One("7DE")})],
  triggers: WindurstAlexanderPromathia.rules
  ->Array.concat(WindurstFirePlatforms.rules)
  ->Array.concat(rules),
})
