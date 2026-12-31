open EncounterDefinition

type polarity = Positive | Negative
type movement = In | Out
type attack = {charge: polarity, move: movement}

let boss = enemy("Urna Variabilis")
let charge = Observation.personalEffect(~fromBoss=boss, [("FE7", Positive), ("FE8", Negative)])
let magneticCasts =
  boss.casts([
    ("98C5", {charge: Positive, move: Out}),
    ("98C7", {charge: Negative, move: Out}),
    ("98C6", {charge: Positive, move: In}),
    ("98C8", {charge: Negative, move: In}),
  ])->Observation.latest

let magneticAttack = Observation.pair(magneticCasts, Observation.optional(charge))

let magneticCleave = ((attack, charge)) => {
  let move = switch attack.move {
  | In => "in"
  | Out => "out"
  }
  switch charge {
  | None => Observation.show("move." ++ move, ~options={durationMs: 8000.0})
  | Some(charge) =>
    let magnet = charge == attack.charge ? "repel" : "attract"
    Observation.show(
      "magneticCleave",
      ~options={durationMs: 8000.0, values: dict{"magnet": magnet, "move": move}},
    )
  }
}

let encounter = HuntCasts.encounter(
  ~id="dt-hunt-urna-variabilis",
  ~zones=Zone("4A7"),
  ~rootActor=HuntCasts.identifyCastOrEffectSource,
  [
    boss.cast("proximity-plasma", ["98C2"], callout("global.getOut", ~options=info)),
    boss.cast("ring-lightning", ["98C3"], callout("global.getIn", ~options=info)),
    boss.cast("raidwide", ["98C4", "98CC"], aoe()),
    boss.cast("thunderous-shower", ["98CB"], stack()),
    Observation.on(magneticAttack).consume("magnetic-cleave", magneticCleave),
  ],
)
