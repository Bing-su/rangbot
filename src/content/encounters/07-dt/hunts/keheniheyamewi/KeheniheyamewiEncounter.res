open EncounterDefinition

let source = "Keheniheyamewi"
let cast = castFrom(source)
let march = DawntrailMarch.directions

let marchMatch: effectMatch = {effectId: Many(march.keys), source}
let announceMarch = (key, {event}: EffectReminder.context<'state>): decision<'state> =>
  switch march.get(event.effectId) {
  | None => {}
  | Some(direction) => {
      alerts: [authoredAlert(key, ~options={severity: Info, values: dict{"direction": direction}})],
    }
  }

let encounter = casts(
  ~id="dt-hunt-keheniheyamewi",
  ~zoneId="4A6",
  [
    cast("scatterscourge", One("9B7F"), callout("global.getIn")),
    cast("body-press", Many(["9C7F", "96FB"]), callout("global.outOfMelee")),
    cast("slippery-scatterscourge", One("96F8"), callout("followDash", ~options={severity: Info})),
    bindEffect({
      id: "march-later",
      eventKind: GainsEffect,
      match: marchMatch,
      condition: EffectReminder.isTarget,
      postRun: announceMarch("marchLater", _),
    }),
    EffectReminder.personalDecision(
      "march-soon",
      marchMatch,
      ~leadMs=4000.0,
      announceMarch("march", _),
    ),
    cast("malignant-mucus", One("96FD"), interrupt()),
  ],
)
