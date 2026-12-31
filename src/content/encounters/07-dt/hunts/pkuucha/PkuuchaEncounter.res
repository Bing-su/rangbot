open EncounterDefinition

let source = "Pkuucha"
let cast = castFrom(source)

let marchingSamba: executionMatch = {abilityId: One("9B75"), source}

let encounter = HuntCasts.encounter(
  ~id="dt-hunt-pkuucha",
  ~zones=Zone("4A4"),
  ~rootActor=HuntCasts.identifyActionSource,
  [
    cast("mesmerizing-march", One("9BB7"), callout("outThenBehind", ~options=info)),
    cast("stirring-samba", One("9BB8"), getBehind()),
    cast("gliding-swoop", One("9B4D"), callout("followJump", ~options=info)),
    onCast(
      "marching-samba",
      asCastMatch(marchingSamba),
      callout("outBehind", ~options={durationMs: 6000.0}),
    ),
    onActionExecution("march-followup", marchingSamba, getBehind(), ~delayMs=1200.0),
    cast("pecking-flurry", One("9B50"), aoe(~options={durationMs: 10000.0}, ())),
  ],
)
