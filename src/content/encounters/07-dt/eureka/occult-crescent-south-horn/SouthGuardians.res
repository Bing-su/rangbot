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
let towerManticoreHammer_postRun = ({event}: context) =>
  Rules.infoAlert(event.abilityId == "A7BF" ? "global.rightThenLeft" : "global.leftThenRight")
let towerManticoreHammerFollowUp_postRun = ({event}: context) =>
  Rules.alert(event.abilityId == "A7BF" ? "global.goLeft" : "global.goRight")

let rules = [
  onCast(
    "guardian-wraith-scream",
    {abilityId: One("A7CE"), source: "Guardian Wraith"},
    callout("global.getOut"),
  ),
  onGainsEffect(
    "guardian-golem-toxic-minerals",
    {effectId: One("115C")},
    callout("oracleRecuperation", ~options={severity: Info}),
    ~condition=guardianGolemToxicMinerals_condition,
    ~delayMs=Computed(guardianGolemToxicMinerals_delayMs),
    ~suppressMs=1000.0,
  ),
  onCast(
    "guardian-berserker-slice",
    {abilityId: One("A7CF"), source: "Guardian Berserker"},
    callout("global.awayFromFront"),
  ),
  onCast(
    "guardian-knight-line",
    {abilityId: One("A7D5"), source: "Guardian Knight"},
    callout("global.awayFromFront"),
  ),
  onCast(
    "guardian-weapon-smite",
    {abilityId: One("A707"), source: "Guardian Weapon"},
    callout("global.awayFromFront"),
  ),
  onCast(
    "guardian-knight-buster-knuckles",
    {abilityId: One("A7D4"), source: "Guardian Knight"},
    callout("outThenIn"),
  ),
  onCast(
    "guardian-knight-earthquake",
    {abilityId: One("A7D4"), source: "Guardian Knight"},
    callout("global.getIn"),
    ~delayMs=beforeCastEnds(0.0),
  ),
  onCast(
    "guardian-weapon-whirl",
    {abilityId: One("A708"), source: "Guardian Weapon"},
    callout("global.outOfMelee", ~options={severity: Info}),
  ),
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
