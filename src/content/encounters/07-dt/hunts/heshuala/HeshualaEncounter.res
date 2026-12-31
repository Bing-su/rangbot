open EncounterDefinition

let boss = enemy("Heshuala")
type shape = {preview: string, release: string}
let shapes = Observation.effectOn(
  boss,
  GainsEffect,
  [
    ("F89", {preview: "laterIntercards", release: "intercards"}),
    ("F8A", {preview: "laterCardinals", release: "cardinals"}),
  ],
)

let identify = (event: rootEvent) =>
  switch event.kind {
  | "StartsUsing" => event.sourceId
  | "GainsEffect" | "LosesEffect" => event.targetId
  | _ => None
  }

let encounter = HuntCasts.encounter(
  ~id="dt-hunt-heshuala",
  ~zones=Zone("4A7"),
  ~rootActor=identify,
  [
    boss.cast("electrical-overload", ["98C1"], aoe()),
    Observation.on(shapes).consume("stored", shape =>
      Observation.show(shape.preview, ~options=info)
    ),
    Observation.onEffectLoss(boss, "F8B", ~read=shapes).consume("release", shape =>
      Observation.show(shape.release)
    ),
  ],
)
