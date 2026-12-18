open EncounterDefinition
module Fight = BruteBomberSavageTagTeam
module Geometry = BruteBomberSavageGeometry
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

let warnFuses = ({event}: context): decision<state> => {
  alerts: [
    authoredAlert(event.effectId == "FB8" ? "shortFuse" : "longFuse", ~options={severity: Info}),
  ],
}
let warnFusefield = ({event}: context): decision<state> => {
  alerts: [authoredAlert(event.durationMs < 30000.0 ? "shortFuse" : "longFuse")],
}

let warnLariat = ({event}: context): decision<state> => {
  let safe =
    Geometry.actorDirection(event.x, event.y)->Option.flatMap(dir =>
      Geometry.towerSafeSpots(dir, event.abilityId)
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

let rules = Fight.rules->Array.concat([
  onCast("knuckle-sandwich", {abilityId: One("9423"), source: "Brute Bomber"}, sharedTankBuster()),
  onCast("brutal-impact", {abilityId: One("9425"), source: "Brute Bomber"}, aoe()),
  bindAbility({
    id: "lariat-out-spread",
    eventKind: StartsUsing,
    match: {abilityId: One("93D8"), source: "Brute Bomber"},
    alert: authoredAlert("outSpread", ~options={severity: Info}),
  }),
  bindAbility({
    id: "lariat-in-spread",
    eventKind: StartsUsing,
    match: {abilityId: One("93D9"), source: "Brute Bomber"},
    alert: authoredAlert("inSpread", ~options={severity: Info}),
  }),
  bindAbility({
    id: "dive-away-spread",
    eventKind: StartsUsing,
    match: {abilityId: One("93DE"), source: "Brute Bomber"},
    alert: authoredAlert("awaySpread", ~options={severity: Info}),
  }),
  bindAbility({
    id: "dive-knockback-spread",
    eventKind: StartsUsing,
    match: {abilityId: One("93DF"), source: "Brute Bomber"},
    alert: authoredAlert("knockbackSpread", ~options={severity: Info}),
  }),
  bindAbility({
    id: "lariat-out-partners",
    eventKind: StartsUsing,
    match: {abilityId: One("93DA"), source: "Brute Bomber"},
    alert: authoredAlert("outPartners", ~options={severity: Info}),
  }),
  bindAbility({
    id: "lariat-in-partners",
    eventKind: StartsUsing,
    match: {abilityId: One("93DB"), source: "Brute Bomber"},
    alert: authoredAlert("inPartners", ~options={severity: Info}),
  }),
  bindAbility({
    id: "dive-away-partners",
    eventKind: StartsUsing,
    match: {abilityId: One("93E0"), source: "Brute Bomber"},
    alert: authoredAlert("awayPartners", ~options={severity: Info}),
  }),
  bindAbility({
    id: "dive-knockback-partners",
    eventKind: StartsUsing,
    match: {abilityId: One("93E1"), source: "Brute Bomber"},
    alert: authoredAlert("knockbackPartners", ~options={severity: Info}),
  }),
  bindAbility({
    id: "barbarous-barrage-knockback",
    eventKind: StartsUsing,
    match: {abilityId: One("93FB"), source: "Brute Bomber"},
    condition: needsKnockback,
    delayMs: Computed(knockbackDelay),
    alert: authoredAlert("global.knockback", ~options={severity: Info}),
  }),
  bindAbility({
    id: "murderous-mist",
    eventKind: StartsUsing,
    match: {abilityId: One("93FE"), source: "Brute Bomber"},
    alert: authoredAlert("global.getBehind", ~options={severity: Info}),
  }),
  bindEffect({
    id: "fuses",
    eventKind: GainsEffect,
    match: {effectId: Many(["FB8", "FB9"])},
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
    id: "special-spread",
    eventKind: StartsUsing,
    match: {abilityId: One("9752"), source: "Brute Bomber"},
    alert: authoredAlert("specialSpread", ~options={severity: Info}),
  }),
  bindAbility({
    id: "special-partners",
    eventKind: StartsUsing,
    match: {abilityId: One("940A"), source: "Brute Bomber"},
    alert: authoredAlert("specialPartners", ~options={severity: Info}),
  }),
  bindAbility({
    id: "special-spread-reminder",
    eventKind: StartsUsing,
    match: {abilityId: One("9752"), source: "Brute Bomber"},
    delayMs: Fixed(20000.0),
    alert: authoredAlert("global.spread", ~options={durationMs: 7000.0}),
  }),
  bindAbility({
    id: "special-partners-reminder",
    eventKind: StartsUsing,
    match: {abilityId: One("940A"), source: "Brute Bomber"},
    delayMs: Fixed(20000.0),
    alert: authoredAlert("global.stackWithPartner", ~options={durationMs: 7000.0}),
  }),
  bindAbility({
    id: "towers-lariat",
    eventKind: StartsUsing,
    match: {abilityId: Many(["9AE8", "9AE9", "9AEA", "9AEB"]), source: "Brute Bomber"},
    postRun: warnLariat,
  }),
])

let encounter = define({
  id: "dt-raid-r3s",
  zoneId: Zone("4CE"),
  settings,
  initialState,
  triggers: rules,
})
