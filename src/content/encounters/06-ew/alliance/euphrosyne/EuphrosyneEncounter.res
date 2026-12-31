open EncounterDefinition
module Data = EuphrosyneState
module Frost = EuphrosyneFrostAndMarch

type marker = {markerId: string}
type markerContext = {event: marker}

let nophica = "Nophica"
let nophicaCast = castFrom(nophica)
let halone = "Halone"
let haloneCast = castFrom(halone)
let menphina = "Menphina"
let menphinaCast = castFrom(menphina)
let nymeia = "Nymeia"
let althykCast = castFrom("Althyk")
let ktenos = "Euphrosynos Ktenos"
let behemothCast = castFrom("Euphrosynos Behemoth")
let arrowDirections = matchMarkers([
  ("0182", "Back"),
  ("0183", "Front"),
  ("0184", "Left"),
  ("0185", "Right"),
])

// Open before the personal rule sees the first row. A late personal warning
// is still useful, but it must not silence a different group.
let busterPair = (
  bind: decisionRule<_, _, Data.personal, Data.state> => trigger,
  eventKind,
  match,
  id,
  personal,
  group,
) => [
  bind({
    id,
    eventKind,
    match,
    delayMs: Fixed(300.0),
    suppressMs: Fixed(5000.0),
    updateState: ({state}) => {...state, busters: CombatContext.collect(state.busters, id, false)},
    postRun: ({state}) => {
      let targeted = state.busters->Dict.get(id) == Some(true)
      {
        state: {...state, busters: CombatContext.remove(state.busters, id)},
        alerts: targeted ? [] : [authoredAlert(group, ~options=info)],
      }
    },
  }),
  bind({
    id: id ++ "-on-you",
    eventKind,
    match,
    condition: ({event, world}) => isTarget({event, world}),
    updateState: ({state}) =>
      state.busters->Dict.has(id)
        ? {...state, busters: CombatContext.collect(state.busters, id, true)}
        : state,
    alert: authoredAlert(personal),
  }),
]

let groupBuster = (id, source, abilityId) =>
  busterPair(
    bindAbility,
    StartsUsing,
    {abilityId: One(abilityId), source},
    id,
    "global.tankBusterOnYou",
    "tankBusters",
  )

let groupedBusters =
  [("heavens-earth", nophica, "7C23"), ("spears-three", halone, "7D78")]->Array.flatMap(((
    id,
    source,
    abilityId,
  )) => groupBuster(id, source, abilityId))

let opening = [
  nophicaCast("nophica-raidwide", Many(["7C24", "7C1D", "7C1E", "7C19"]), aoe()),
  nophicaCast("furrow", One("7C16"), stack()),
]

let firstAdds = [
  onCast("roaring-rumble", {abilityId: One("7D3B"), source: ktenos}, aoe(), ~suppressMs=5000.0),
  onCast(
    "sweeping-gouge",
    {abilityId: One("7D39"), source: ktenos},
    tankBuster(),
    ~condition=isTarget,
  ),
  behemothCast("localized-maelstrom", One("7D37"), sharedTankBuster()),
  behemothCast("trounce", One("7D38"), callout("awayFromFront")),
]

let althykAndKtenos = [
  althykCast("axioma", One("7A47"), aoe()),
  onCast(
    "hydroptosis",
    {abilityId: One("7A44"), source: nymeia},
    callout("spreadAvoidPurple", ~options=info),
  ),
  althykCast("inexorable-pull", One("7A42"), callout("standInPurple")),
  althykCast("petrai", One("7A48"), sharedTankBuster()),
  onCast(
    "rapid-sever",
    {abilityId: One("7D3C"), source: ktenos},
    tankBuster(),
    ~condition=isTarget,
    ~suppressMs=5000.0,
  ),
  haloneCast("rain-of-spears", One("7D79"), aoe()),
]

let laterHaloneAndMenphina = [
  haloneCast("doom-spear", One("80AD"), callout("global.getTowers", ~options=info)),
  bindMarker({
    id: "thousandfold-thrust",
    eventKind: HeadMarker,
    match: {markerId: Many(arrowDirections.keys), target: halone},
    postRun: ({event}: markerContext) =>
      switch arrowDirections.get(event.markerId) {
      | None => {}
      | Some(direction) => {alerts: [authoredAlert("tetra." ++ direction)]}
      },
  }),
  haloneCast("wrath-of-halone", One("7D63"), callout("avoidRing")),
  menphinaCast("blue-moon", Many(["7BFA", "7BFB"]), aoe()),
  onActionExecution(
    "single-moon",
    {abilityId: Many(["7BB8", "7BC2"]), source: menphina},
    callout("sidesOfMoon"),
  ),
  onActionExecution(
    "quadruple-moon",
    {abilityId: Many(["7BB9", "7BC3"]), source: menphina},
    callout("darkMoon", ~options=info),
  ),
  menphinaCast("midnight-frost-front", Many(["7BCC", "7BD0"]), callout("tetra.Front")),
  menphinaCast("midnight-frost-back", Many(["7BCB", "7BCF"]), getBehind()),
]

let finalMenphina = [
  ...busterPair(
    bindMarker,
    HeadMarker,
    {markerId: One("019C")},
    "lunar-kiss",
    "tankLaserOnYou",
    "avoidTankLaser",
  ),
  menphinaCast(
    "winter-halo",
    Many(["7BC6", "7BE8", "7BE9", "7F0E", "7F0F", "7BDB", "7BDC"]),
    callout("global.getIn"),
  ),
  onCast(
    "keen-moonbeam",
    {abilityId: One("7BF4"), source: menphina},
    spread(),
    ~condition=isTarget,
  ),
  menphinaCast("moonset-rays", One("80FA"), stack()),
]

let encounter = define({
  id: "ew-alliance-euphrosyne",
  zoneId: Zone("45E"),
  initialState: Data.initialState,
  triggers: opening
  ->Array.concat(Frost.nophicaMechanics)
  ->Array.concat(groupedBusters)
  ->Array.concat(firstAdds)
  ->Array.concat(EuphrosyneNymeia.rules)
  ->Array.concat(althykAndKtenos)
  ->Array.concat(Frost.haloneMechanics)
  ->Array.concat(laterHaloneAndMenphina)
  ->Array.concat(Frost.menphinaMechanics)
  ->Array.concat(finalMenphina),
})
