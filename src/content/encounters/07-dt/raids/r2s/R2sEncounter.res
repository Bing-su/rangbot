open EncounterDefinition

let boss = enemy("Honey B. Lovely")
let assignments = boss.casts([
  ("9185", "partners"),
  ("9B09", "partners"),
  ("9184", "spread"),
  ("9B08", "spread"),
])

type attack = {initial: string, direction: string}
let beeline = {initial: "global.sides", direction: "middle"}
let twist = {initial: "getUnder", direction: "out"}
let attacks = boss.casts([("9186", beeline), ("9B0C", beeline), ("9187", twist), ("9B0D", twist)])

let followup = (id, trigger, key, severity) =>
  Observation.onEach(id, attacks, ~latest=assignments, ~access=Repeat, ~trigger, ((
    attack,
    assignment,
  )) => {
    let move = assignment->Option.getOr("none")
    Observation.show(key ++ "." ++ attack.direction ++ "." ++ move, ~options={severity: severity})
  })

let rules = [
  ...R2sHearts.rules,
  ...R2sVenom.rules,
  boss.cast("raidwide", ["9183", "9C24", "9C25", "9C26", "918F"], aoe()),
  attacks.on("attack", Decide((_, attack) => announce(attack.initial))),
  assignments.on("store", Decide((_, move) => announce("stored." ++ move, ~options=info))),
  followup("attack-reminder", OnCast(AfterStart(1500.0)), "reminder", Info),
  followup("attack-resolve", OnImpact, "resolve", Alert),
  boss.cast("loveseeker", ["9B7D"], callout("global.getOut")),
  boss.cast(
    "centerstage",
    ["91AC"],
    callout("centerstage", ~options={severity: Info, durationMs: 9000.0}),
  ),
  boss.cast(
    "outerstage",
    ["91AD"],
    callout("outerstage", ~options={severity: Info, durationMs: 9000.0}),
  ),
  boss.cast("rotten-heart", ["91AA"], bigAoe()),
]

let encounter = define({
  id: "dt-raid-r2s",
  zoneId: Zone("4CC"),
  initialState: R2sState.initialState,
  triggers: rules,
})
