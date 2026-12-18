open EncounterDefinition
module Fight = SouthHornState
module Rules = SouthHornRules
type context = Fight.context

let guardianGolemToxicMinerals_condition = (context: context) => {
  let job = Fight.phantomJob(context.world)
  Fight.you(context) && job->Option.mapOr(true, job => job.effectId == "1110" && job.level >= 2.0)
}
let guardianGolemToxicMinerals_delayMs = ({event}: context) =>
  ReactionTiming.remaining(event.durationMs, 19500.0)
let guardianKnightEarthquake_delayMs = ReactionTiming.beforeCastEnds(0.0)
let towerManticoreHammer_postRun = ({event}: context) =>
  Rules.infoAlert(event.abilityId == "A7BF" ? "global.rightThenLeft" : "global.leftThenRight")
let towerManticoreHammerFollowUp_postRun = ({event}: context) =>
  Rules.alert(event.abilityId == "A7BF" ? "global.goLeft" : "global.goRight")

let rules = [
  bindAbility({
    id: "guardian-wraith-scream",
    eventKind: StartsUsing,
    match: {abilityId: One("A7CE"), source: "Guardian Wraith"},
    alert: authoredAlert("global.getOut"),
  }),
  bindEffect({
    id: "guardian-golem-toxic-minerals",
    eventKind: GainsEffect,
    match: {effectId: One("115C")},
    condition: guardianGolemToxicMinerals_condition,
    delayMs: Computed(guardianGolemToxicMinerals_delayMs),
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("oracleRecuperation", ~options={severity: Info}),
  }),
  bindAbility({
    id: "guardian-berserker-slice",
    eventKind: StartsUsing,
    match: {abilityId: One("A7CF"), source: "Guardian Berserker"},
    alert: authoredAlert("global.awayFromFront"),
  }),
  bindAbility({
    id: "guardian-knight-line",
    eventKind: StartsUsing,
    match: {abilityId: One("A7D5"), source: "Guardian Knight"},
    alert: authoredAlert("global.awayFromFront"),
  }),
  bindAbility({
    id: "guardian-weapon-smite",
    eventKind: StartsUsing,
    match: {abilityId: One("A707"), source: "Guardian Weapon"},
    alert: authoredAlert("global.awayFromFront"),
  }),
  bindAbility({
    id: "guardian-knight-buster-knuckles",
    eventKind: StartsUsing,
    match: {abilityId: One("A7D4"), source: "Guardian Knight"},
    alert: authoredAlert("outThenIn"),
  }),
  bindAbility({
    id: "guardian-knight-earthquake",
    eventKind: StartsUsing,
    match: {abilityId: One("A7D4"), source: "Guardian Knight"},
    delayMs: Computed(guardianKnightEarthquake_delayMs),
    alert: authoredAlert("global.getIn"),
  }),
  bindAbility({
    id: "guardian-weapon-whirl",
    eventKind: StartsUsing,
    match: {abilityId: One("A708"), source: "Guardian Weapon"},
    alert: authoredAlert("global.outOfMelee", ~options={severity: Info}),
  }),
  bindCombatantName({
    id: "master-lockward",
    eventKind: AddedCombatant,
    match: {name: "Master Lockward"},
    alert: authoredAlert("masterLockwardSpawned", ~options={severity: Info}),
  }),
  bindAbility({
    id: "tower-manticore-hammer",
    eventKind: StartsUsing,
    match: {source: "Tower Manticore", abilityId: Many(["A7BF", "A7C0"])},
    postRun: towerManticoreHammer_postRun,
  }),
  bindAbility({
    id: "tower-manticore-hammer-follow-up",
    eventKind: ActionEffect,
    match: {source: "Tower Manticore", abilityId: Many(["A7BF", "A7C0"])},
    suppressMs: Fixed(1000.0),
    postRun: towerManticoreHammerFollowUp_postRun,
  }),
]
