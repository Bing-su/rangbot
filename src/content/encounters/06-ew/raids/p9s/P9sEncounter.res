open EncounterDefinition
module Cut = P9sLimitCut
type state = Cut.state
type context = Cut.context
let boss = enemy(Cut.boss)
let initialState = Cut.initialState

type formation = Partners | Protean
type symbol = Ice | PartnersOut | ProteanOut
let dualspell = boss.casts([
  ("8154", Partners),
  ("8184", Partners),
  ("8155", Protean),
  ("8185", Protean),
])
let symbols = boss.casts([("8122", PartnersOut), ("8123", Ice), ("815C", ProteanOut)])

let warnSymbol = ((symbol, formation)) => {
  let key = switch (symbol, formation) {
  | (Ice, Some(Partners)) => "inPartners"
  | (Ice, Some(Protean)) => "inProtean"
  | (Ice, None) => "global.getIn"
  | (PartnersOut, Some(Partners)) => "outPartners"
  | (ProteanOut, Some(Protean)) => "outProtean"
  | _ => "global.getOut"
  }
  Observation.show(key)
}

type facing = Front | Rear
type combination = {facing: facing, message: string}
type range = In | Out
let combination = boss.casts([
  ("8167", {facing: Front, message: "outThenBack"}),
  ("8168", {facing: Front, message: "inThenBack"}),
  ("8169", {facing: Rear, message: "outThenFront"}),
  ("816A", {facing: Rear, message: "inThenFront"}),
])
let roundhouse = boss.casts([("8238", In), ("8239", Out)])

let warnRoundhouse = ((range, move)) => {
  let out = range == Out
  let key = switch move {
  | Some({facing: Front}) => out ? "outAndBack" : "inAndBack"
  | Some({facing: Rear}) => out ? "outAndFront" : "inAndFront"
  | None => out ? "global.getOut" : "global.getIn"
  }
  Observation.show(key)
}

let unknownOffset = ({state}: context) => state.offset->Null.toOption->Option.isNone
let rememberOffset = ({state, event}: context) => {
  ...state,
  offset: Null.make(Float.parseInt(event.markerId, ~radix=16) -. Cut.firstMarker),
}

let dualityMarker = (context: context) =>
  Cut.personal(context) &&
  Cut.markerNumber(context.state, context.event.markerId) == Cut.firstMarker
let rememberBuster = ({state}: context) => {...state, busterOnYou: true}

let warnDuality = ({state, world}: context): decision<state> => {
  let player = world.player
  let alert = if !state.busterOnYou {
    authoredAlert("tankBusters", ~options=info)
  } else if player.isRole("tank") || player.isJob("BLU") {
    authoredAlert("global.tankSwap")
  } else {
    authoredAlert("global.tankBusterOnYou", ~options=alarm)
  }
  {state: {...state, busterOnYou: false}, alerts: [alert]}
}

let rules = [
  bindMarkerObserver({
    id: "marker-offset",
    eventKind: HeadMarker,
    condition: unknownOffset,
    updateState: rememberOffset,
  }),
  bindMarkerObserver({
    id: "duality-marker",
    eventKind: HeadMarker,
    condition: dualityMarker,
    updateState: rememberBuster,
  }),
  bindAbility({
    id: "duality-of-death",
    eventKind: StartsUsing,
    match: {abilityId: One("8151"), source: boss.name},
    postRun: warnDuality,
  }),
  onCast("raidwide", {abilityId: Many(["814C", "8186"]), source: boss.name}, aoe()),
  onActionExecution(
    "soul-surge",
    {abilityId: Many(["8118", "8119", "817B", "811A"]), source: boss.name},
    aoe(),
  ),
  dualspell.on(
    "dualspell",
    Decide(
      (_, formation) => {
        let key = formation == Partners ? "partnersDonut" : "proteanDonut"
        announce(key, ~options={severity: Info, durationMs: 5000.0})
      },
    ),
  ),
  Observation.onEach(
    "dualspell-symbol",
    symbols,
    ~latest=dualspell,
    ~access=Once,
    ~trigger=OnImpact,
    warnSymbol,
  ),
  onCast(
    "ascendant-fist",
    {abilityId: One("816F"), source: boss.name},
    tankBusterSwap(~options={swapWithoutTarget: true}, ()),
  ),
  onCast(
    "rockbreaker",
    {abilityId: One("815F"), source: boss.name},
    callout("knockbackIntoWall", ~options=info),
  ),
  onCast("demolish", {abilityId: One("816D"), source: boss.name}, callout("global.healerGroups")),
  onCast("charybdis", {abilityId: One("8170"), source: boss.name}, callout("getMiddle")),
  combination.on("combination", Decide((_, move) => announce(move.message))),
  Observation.onEach(
    "roundhouse",
    roundhouse,
    ~latest=combination,
    ~access=Once,
    ~trigger=OnImpact,
    ~suppressMs=15000.0,
    warnRoundhouse,
  ),
  onCast("front-firestrikes", {abilityId: One("878E"), source: boss.name}, callout("chargeStay")),
  onCast(
    "rear-firestrikes",
    {abilityId: One("878F"), source: boss.name},
    callout("chargeRunThrough"),
  ),
]->Array.concat(Cut.rules)

let encounter = define({
  id: "ew-raid-p9s",
  zoneId: Zone("47C"),
  initialState,
  triggers: rules,
})
