open EncounterDefinition
module Data = JeunoState

let boss = "Prishe Of The Distant Chains"
let cast = castFrom(boss)

let chargedAttack = (id, smallCast, table: matchTable<string>) =>
  bindAbility({
    id,
    eventKind: StartsUsing,
    match: {source: boss, abilityId: Many(table.keys)},
    // Wait for the audible charge cue before announcing its size.
    delayMs: Computed(
      ({event}: Data.castContext) => event.abilityId == smallCast ? 4000.0 : 6000.0,
    ),
    postRun: ({event}: Data.castContext) =>
      switch table.get(event.abilityId) {
      | None => {diagnostic: InsufficientEvidence}
      | Some(key) =>
        let duration = event.abilityId == smallCast ? 7700.0 : 5700.0
        {alerts: [authoredAlert(key, ~options=Data.infoFor(duration))]}
      },
  })

let rules = [
  cast("prishe-banishga", One("9FE7"), aoe(~options={durationMs: 3000.0}, ())),
  chargedAttack(
    "prishe-knuckle-sandwich",
    "9FE8",
    matchAbility([
      ("9FE8", "prishe-knuckle-sandwich.smallCircle"),
      ("9FE9", "prishe-knuckle-sandwich.midCircle"),
      ("9FEA", "prishe-knuckle-sandwich.bigCircle"),
    ]),
  ),
  onHeadMarker(
    "prishe-nullifying-dropkick",
    One("023A"),
    sharedTankBuster(~options={durationMs: 3000.0}, ()),
  ),
  onActionExecution(
    "prishe-banish-storm",
    {source: boss, abilityId: One("9FF2")},
    callout("prishe-banish-storm.avoidCircles", ~options=Data.alertFor(3000.0)),
  ),
  onHeadMarker(
    "prishe-holy",
    One("00D7"),
    spread(~options={durationMs: 3000.0}, ()),
    ~condition=isTarget,
  ),
  chargedAttack(
    "prishe-auroral-uppercut",
    "9FF6",
    matchAbility([
      ("9FF6", "prishe-auroral-uppercut.shortKnockback"),
      ("9FF7", "prishe-auroral-uppercut.midKnockback"),
      ("9FF8", "prishe-auroral-uppercut.bigKnockback"),
    ]),
  ),
  cast("prishe-banishga-iv", One("9FFA"), aoe(~options={durationMs: 3000.0}, ())),
  onActionExecution(
    "prishe-banishga-iv-orbs",
    {source: boss, abilityId: One("9FFA")},
    callout("prishe-banishga-iv-orbs.avoidOrbs", ~options=Data.alertFor(6000.0)),
    ~suppressMs=1000.0,
  ),
  cast(
    "prishe-asuran-fists",
    One("9FFC"),
    callout("common.stackMarker", ~options=Data.alertFor(6000.0)),
  ),
  bindAbility({
    id: "aquarius-hundred-fists",
    eventKind: StartsUsing,
    match: {source: "Aquarius", abilityId: One("9EC8")},
    condition: Data.canInterrupt,
    alert: authoredAlert("common.interruptTarget", ~options=Data.alertFor(3000.0)),
    resolve: Data.sourceName,
  }),
]
