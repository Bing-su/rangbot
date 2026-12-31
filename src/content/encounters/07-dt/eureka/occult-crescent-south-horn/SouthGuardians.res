open EncounterDefinition
module Fight = SouthHornState
module Rules = SouthHornRules
type context = Fight.context

let guardianGolemToxicMinerals_condition = (context: context) => {
  let job = PhantomJob.current(context.world)
  Fight.you(context) && job->Option.mapOr(true, job => job.effectId == "1110" && job.level >= 2.0)
}
let guardianGolemToxicMinerals_delayMs = ({event}: context) =>
  ReactionTiming.remaining(event.durationMs, 19500.0)
let knuckles: castMatch = {abilityId: One("A7D4"), source: "Guardian Knight"}
type hammer = {sequence: string, followup: string}
let hammers = matchAbility([
  ("A7BF", {sequence: "global.rightThenLeft", followup: "global.goLeft"}),
  ("A7C0", {sequence: "global.leftThenRight", followup: "global.goRight"}),
])
let hammerHit: executionMatch = {source: "Tower Manticore", abilityId: Many(hammers.keys)}

let rules = [
  onCast(
    "guardian-wraith-scream",
    {abilityId: One("A7CE"), source: "Guardian Wraith"},
    callout("global.getOut"),
  ),
  onGainsEffect(
    "guardian-golem-toxic-minerals",
    {effectId: One("115C")},
    callout("oracleRecuperation", ~options=info),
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
  onCast("guardian-knight-buster-knuckles", knuckles, callout("outThenIn")),
  onCast(
    "guardian-knight-earthquake",
    knuckles,
    callout("global.getIn"),
    ~delayMs=beforeCastEnds(0.0),
  ),
  onCast(
    "guardian-weapon-whirl",
    {abilityId: One("A708"), source: "Guardian Weapon"},
    callout("global.outOfMelee", ~options=info),
  ),
  bindCombatantName({
    id: "master-lockward",
    eventKind: AddedCombatant,
    match: {name: "Master Lockward"},
    alert: authoredAlert("masterLockwardSpawned", ~options=info),
  }),
  bindAbility({
    id: "tower-manticore-hammer",
    eventKind: StartsUsing,
    match: asCastMatch(hammerHit),
    postRun: ({event}: context) =>
      announce(hammers.require(event.abilityId).sequence, ~options=info),
  }),
  bindExecution({
    id: "tower-manticore-hammer-follow-up",
    eventKind: ActionExecution,
    match: hammerHit,
    suppressMs: Fixed(1000.0),
    postRun: ({event}: context) => announce(hammers.require(event.abilityId).followup),
  }),
]
