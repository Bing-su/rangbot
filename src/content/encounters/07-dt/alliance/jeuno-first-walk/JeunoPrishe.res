open EncounterDefinition
module Data = JeunoState

let boss = enemy("Prishe Of The Distant Chains")

type charge = {key: string, delayMs: float}
// The audible cue changes with charge size, but all warnings end at the same point.
let shortCharge = key => {key, delayMs: 4000.0}
let longCharge = key => {key, delayMs: 6000.0}
let chargedAttack = DecideAfter(
  (charge: charge) => charge.delayMs,
  (_, {key, delayMs}) => announce(key, ~options=Data.infoFor(11700.0 -. delayMs)),
)

let rules = [
  boss.cast("prishe-banishga", ["9FE7"], aoe(~options={durationMs: 3000.0}, ())),
  boss.mappedCast(
    "prishe-knuckle-sandwich",
    [
      ("9FE8", shortCharge("prishe-knuckle-sandwich.smallCircle")),
      ("9FE9", longCharge("prishe-knuckle-sandwich.midCircle")),
      ("9FEA", longCharge("prishe-knuckle-sandwich.bigCircle")),
    ],
    chargedAttack,
  ),
  onHeadMarker(
    "prishe-nullifying-dropkick",
    One("023A"),
    sharedTankBuster(~options={durationMs: 3000.0}, ()),
  ),
  onActionExecution(
    "prishe-banish-storm",
    {source: boss.name, abilityId: One("9FF2")},
    callout("prishe-banish-storm.avoidCircles", ~options=Data.alertFor(3000.0)),
  ),
  onHeadMarker(
    "prishe-holy",
    One("00D7"),
    spread(~options={durationMs: 3000.0}, ()),
    ~condition=isTarget,
  ),
  boss.mappedCast(
    "prishe-auroral-uppercut",
    [
      ("9FF6", shortCharge("prishe-auroral-uppercut.shortKnockback")),
      ("9FF7", longCharge("prishe-auroral-uppercut.midKnockback")),
      ("9FF8", longCharge("prishe-auroral-uppercut.bigKnockback")),
    ],
    chargedAttack,
  ),
  boss.cast("prishe-banishga-iv", ["9FFA"], aoe(~options={durationMs: 3000.0}, ())),
  onActionExecution(
    "prishe-banishga-iv-orbs",
    {source: boss.name, abilityId: One("9FFA")},
    callout("prishe-banishga-iv-orbs.avoidOrbs", ~options=Data.alertFor(6000.0)),
    ~suppressMs=1000.0,
  ),
  boss.cast(
    "prishe-asuran-fists",
    ["9FFC"],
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
