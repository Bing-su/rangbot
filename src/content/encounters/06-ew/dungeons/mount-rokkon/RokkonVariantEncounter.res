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
let gorai = "Gorai the Uncaged"
let goraiCast = castFrom(gorai)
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
let summonActions = ["84D5", "84D6", "84D7"]

let summonWarning = (summon, followsMelody) =>
  switch summon->Null.toOption {
  | Some("84D5") => Some(followsMelody ? "getMiddle" : "avoidExpandingLines")
  | Some("84D6") => Some(followsMelody ? "standOnRock" : "avoidExpandingRocks")
  | Some("84D7") => Some(followsMelody ? "standOnRockAndLine" : "avoidExpandingRocksAndLines")
  | _ => None
  }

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
  goraiCast("unenlightenment", One("8500"), aoe()),
  goraiCast("fighting-spirits", One("84F8"), aoe()),
  goraiCast("biwa-breaker", One("84FD"), aoe()),
  goraiCast("torching-torment", One("84FE"), tankBuster({})),
  bindAbility({
    id: "gorai-summon",
    eventKind: StartsUsing,
    match: {abilityId: Many(summonActions), source: gorai},
    updateState: ({state, event}: abilityContext) => {...state, summon: Null.make(event.abilityId)},
  }),
  bindAbility({
    id: "gorai-expanding-aoes",
    eventKind: StartsUsing,
    match: {abilityId: Many(["84D8", "84D9"]), source: gorai},
    postRun: ({state, event}: abilityContext) => {
      let warning = summonWarning(state.summon, event.abilityId == "84D9")
      let alerts = warning->Option.mapOr([], message => [authoredAlert(message)])
      {state: {...state, summon: Null.null}, alerts}
    },
  }),
  goraiCast("malformed-prayer", One("84E1"), callout("standInAllTowers")),
]

let enenraRules = [
  bindAbility({
    id: "flagrant-combustion",
    eventKind: StartsUsing,
    match: {abilityId: One("8042"), source: enenra},
    suppressMs: Fixed(5000.0),
    response: aoe(),
  }),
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
    ~options={condition: isTarget},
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
