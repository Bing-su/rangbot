open EncounterDefinition

let source = "Keheniheyamewi"
let cast = castFrom(source)
let march = DawntrailMarch.directions

let marchRule = (id, key, ~delayMs=?) =>
  bindEffect({
    id,
    eventKind: GainsEffect,
    match: {effectId: Many(march.keys), source},
    condition: isEffectTarget,
    ?delayMs,
    postRun: ({event}: targetedEffectContext) =>
      switch march.get(event.effectId) {
      | None => {}
      | Some(direction) => {
          alerts: [
            authoredAlert(key, ~options={severity: Info, values: dict{"direction": direction}}),
          ],
        }
      },
  })

let encounter = casts(
  ~id="dt-hunt-keheniheyamewi",
  ~zoneId="4A6",
  [
    cast("scatterscourge", One("9B7F"), callout("global.getIn")),
    cast("body-press", Many(["9C7F", "96FB"]), callout("global.outOfMelee")),
    cast("slippery-scatterscourge", One("96F8"), callout("followDash", ~options={severity: Info})),
    marchRule("march-later", "marchLater"),
    marchRule("march-soon", "march", ~delayMs=beforeExpiry(4000.0)),
    cast("malignant-mucus", One("96FD"), interrupt()),
  ],
)
