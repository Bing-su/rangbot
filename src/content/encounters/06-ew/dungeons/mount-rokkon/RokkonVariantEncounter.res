open EncounterDefinition
open RokkonVariantState

type ability = {abilityId: string}
type abilityContext = {state: state, event: ability}
type countedEffect = {count: string}
type kasumiContext = {state: state, event: countedEffect}
type stateContext = {state: state}
type sourceEvent = {sourceId: string}
type player = {matches: string => bool}
type world = {player: player}
type tetherContext = {state: state, event: sourceEvent, world: world}

let moko = "Moko the Restless"
let mokoCast = castFrom(moko)
let gorai = enemy("Gorai the Uncaged")
let enenra = "Enenra"
let enenraCast = castFrom(enenra)
let singleKasumi = ["8587", "8588", "8589", "858A"]
let doubleKasumi = ["858B", "858C", "858D", "858E"]
let kasumiDirections = Map.fromArray([
  ("248", "back"),
  ("249", "left"),
  ("24A", "front"),
  ("24B", "right"),
])
type summon = {expanding: string, melody: string}
let summons = gorai.casts([
  ("84D5", {expanding: "avoidExpandingLines", melody: "getMiddle"}),
  ("84D6", {expanding: "avoidExpandingRocks", melody: "standOnRock"}),
  ("84D7", {expanding: "avoidExpandingRocksAndLines", melody: "standOnRockAndLine"}),
])
let followups = gorai.casts([("84D8", #Expanding), ("84D9", #Melody)])

let guideKasumi = ({state, event}: kasumiContext): decision<state> =>
  switch (kasumiDirections->Map.get(event.count), state.kasumi->Null.toOption) {
  | (None, _) => {}
  | (Some(direction), None) => {
      alerts: [authoredAlert("kasumiDirection", ~options={values: dict{"direction": direction}})],
    }
  | (Some(direction), Some(kasumi)) =>
    switch kasumi.first->Null.toOption {
    | None => {
        state: {...state, kasumi: Null.make({first: Null.make(direction)})},
        alerts: [
          authoredAlert(
            "kasumiFirst",
            ~options={severity: Info, values: dict{"direction": direction}},
          ),
        ],
      }
    | Some(first) => {
        state: {...state, kasumi: Null.null},
        alerts: [
          authoredAlert(
            "kasumiCombo",
            ~options={durationMs: 6000.0, values: dict{"direction": first, "followup": direction}},
          ),
        ],
      }
    }
  }

let mokoAndGorai = [
  mokoCast("kenki-release", One("85AD"), aoe()),
  mokoCast("scarlet-auspice", One("8598"), callout("global.getOut")),
  mokoCast("azure-auspice", One("859C"), callout("global.getIn")),
  bindAbility({
    id: "kasumi-round",
    eventKind: StartsUsing,
    match: {abilityId: Many(singleKasumi->Array.concat(doubleKasumi)), source: moko},
    updateState: ({state, event}: abilityContext) => {
      let kasumi =
        singleKasumi->Array.includes(event.abilityId) ? Null.null : Null.make({first: Null.null})
      {...state, kasumi}
    },
  }),
  bindCountedEffect({
    id: "kasumi-giri",
    eventKind: GainsEffect,
    match: {effectId: One("B9A"), count: Many(["248", "249", "24A", "24B"])},
    postRun: guideKasumi,
  }),
  gorai.cast("unenlightenment", ["8500"], aoe()),
  gorai.cast("fighting-spirits", ["84F8"], aoe()),
  gorai.cast("biwa-breaker", ["84FD"], aoe()),
  gorai.cast("torching-torment", ["84FE"], tankBuster()),
  Observation.onEach("gorai-expanding-aoes", followups, ~latest=summons, ~access=Once, input =>
    switch input {
    | (_, None) => Silent
    | (#Expanding, Some(summon)) => Observation.show(summon.expanding)
    | (#Melody, Some(summon)) => Observation.show(summon.melody)
    }
  ),
  gorai.cast("malformed-prayer", ["84E1"], callout("standInAllTowers")),
]

let enenraRules = [
  onCast(
    "flagrant-combustion",
    {abilityId: One("8042"), source: enenra},
    aoe(),
    ~suppressMs=5000.0,
  ),
  enenraCast("smoke-rings", One("8053"), callout("global.getOut")),
  enenraCast("clearing-smoke", One("8052"), knockback()),
  bindTether({
    id: "pipe-cleaner-tether",
    eventKind: Tether,
    match: {id: One("0011")},
    updateState: ({state, event, world}: tetherContext) =>
      world.player.matches(event.sourceId) ? {...state, piped: true} : state,
  }),
  bindAbility({
    id: "pipe-cleaner",
    eventKind: StartsUsing,
    match: {abilityId: One("8054"), source: enenra},
    postRun: ({state}: stateContext) => {
      state: {...state, piped: false},
      alerts: state.piped ? [authoredAlert("earthshakerOnYou")] : [],
    },
  }),
  enenraCast("snuff", One("8056"), tankCleave()),
  onActionEffect(
    "uplift",
    {abilityId: One("8056"), source: enenra},
    moveAway(),
    ~condition=isTarget,
  ),
]

let encounter = define({
  id: "ew-dungeon-mount-rokkon",
  zoneId: Zone("471"),
  initialState,
  triggers: RokkonVariantYozakura.rules
  ->Array.concat(mokoAndGorai)
  ->Array.concat(RokkonVariantShishio.rules)
  ->Array.concat(enenraRules),
})
