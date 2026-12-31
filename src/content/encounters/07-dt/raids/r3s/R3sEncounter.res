open EncounterDefinition
module Fight = R3sTagTeam
module Geometry = R3sGeometry
type state = Fight.state
type context = Fight.context

let initialState = Fight.emptyTagTeam
let choices =
  ["none", "first", "two", "all"]->Array.map(value => {EncounterSettings.value, labelKey: value})
let settings: EncounterSettings.definition = {
  titleKey: "title",
  options: [
    EncounterSettings.Select({
      id: "barbarousBarrageKnockback",
      labelKey: "knockback",
      descriptionKey: "description",
      defaultValue: "none",
      choices,
    }),
  ],
}

let knockbackOption = ({context}: context) => context.options.barbarousBarrageKnockback
let needsKnockback = context => knockbackOption(context) != "none"
let knockbackDelay = context =>
  switch knockbackOption(context) {
  | "first" => 9000.0
  | "two" => 12000.0
  | _ => 15000.0
  }

let fuses = matchEffects([("FB8", "shortFuse"), ("FB9", "longFuse")])
let lariats = matchAbility([
  ("9AE8", (Geometry.Right, Geometry.Right)),
  ("9AE9", (Geometry.Right, Geometry.Left)),
  ("9AEA", (Geometry.Left, Geometry.Left)),
  ("9AEB", (Geometry.Left, Geometry.Right)),
])

let warnFuses = ({event}: context): decision<state> => {
  alerts: [authoredAlert(fuses.require(event.effectId), ~options=info)],
}
let warnFusefield = ({event}: context): decision<state> => {
  alerts: [authoredAlert(event.durationMs < 30000.0 ? "shortFuse" : "longFuse")],
}

let warnLariat = ({event}: context): decision<state> => {
  let safe =
    Geometry.actorDirection(event.x, event.y)->Option.flatMap(dir =>
      Geometry.towerSafeSpots(dir, lariats.require(event.abilityId))
    )
  switch safe {
  | Some(safe) => {
      alerts: [
        authoredAlert(
          safe.move ? "comboGo" : "comboStay",
          ~options={
            severity: Info,
            durationMs: 11000.0,
            values: dict{
              "firstDir1": safe.firstDir1,
              "firstDir2": safe.firstDir2,
              "secondDir": safe.secondDir,
            },
          },
        ),
      ],
    }
  | None => {diagnostic: InsufficientEvidence}
  }
}

let special = castPairWithReminder(
  ~source="Brute Bomber",
  ~afterMs=20000.0,
  {
    id: "special-spread",
    abilityId: "9752",
    alert: authoredAlert("specialSpread", ~options=info),
    reminder: authoredAlert("global.spread", ~options={durationMs: 7000.0}),
  },
  {
    id: "special-partners",
    abilityId: "940A",
    alert: authoredAlert("specialPartners", ~options=info),
    reminder: authoredAlert("global.stackWithPartner", ~options={durationMs: 7000.0}),
  },
)

let rules = Fight.rules->Array.concat([
  onCast("knuckle-sandwich", {abilityId: One("9423"), source: "Brute Bomber"}, sharedTankBuster()),
  onCast("brutal-impact", {abilityId: One("9425"), source: "Brute Bomber"}, aoe()),
  onCast(
    "lariat-out-spread",
    {abilityId: One("93D8"), source: "Brute Bomber"},
    callout("outSpread", ~options=info),
  ),
  onCast(
    "lariat-in-spread",
    {abilityId: One("93D9"), source: "Brute Bomber"},
    callout("inSpread", ~options=info),
  ),
  onCast(
    "dive-away-spread",
    {abilityId: One("93DE"), source: "Brute Bomber"},
    callout("awaySpread", ~options=info),
  ),
  onCast(
    "dive-knockback-spread",
    {abilityId: One("93DF"), source: "Brute Bomber"},
    callout("knockbackSpread", ~options=info),
  ),
  onCast(
    "lariat-out-partners",
    {abilityId: One("93DA"), source: "Brute Bomber"},
    callout("outPartners", ~options=info),
  ),
  onCast(
    "lariat-in-partners",
    {abilityId: One("93DB"), source: "Brute Bomber"},
    callout("inPartners", ~options=info),
  ),
  onCast(
    "dive-away-partners",
    {abilityId: One("93E0"), source: "Brute Bomber"},
    callout("awayPartners", ~options=info),
  ),
  onCast(
    "dive-knockback-partners",
    {abilityId: One("93E1"), source: "Brute Bomber"},
    callout("knockbackPartners", ~options=info),
  ),
  onCast(
    "barbarous-barrage-knockback",
    {abilityId: One("93FB"), source: "Brute Bomber"},
    callout("global.knockback", ~options=info),
    ~condition=needsKnockback,
    ~delayMs=Computed(knockbackDelay),
  ),
  onCast(
    "murderous-mist",
    {abilityId: One("93FE"), source: "Brute Bomber"},
    callout("global.getBehind", ~options=info),
  ),
  bindEffect({
    id: "fuses",
    eventKind: GainsEffect,
    match: {effectId: Many(fuses.keys)},
    condition: Fight.personal,
    postRun: warnFuses,
  }),
  bindEffect({
    id: "fusefield",
    eventKind: GainsEffect,
    match: {effectId: One("FB4")},
    condition: Fight.personal,
    postRun: warnFusefield,
  }),
  bindAbility({
    id: "towers-lariat",
    eventKind: StartsUsing,
    match: {abilityId: Many(lariats.keys), source: "Brute Bomber"},
    postRun: warnLariat,
  }),
])

let encounter = define({
  id: "dt-raid-r3s",
  zoneId: Zone("4CE"),
  settings,
  initialState,
  triggers: rules->Array.concat(special),
})
