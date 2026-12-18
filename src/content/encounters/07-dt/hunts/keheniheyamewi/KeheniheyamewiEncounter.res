open EncounterDefinition

type event = {effectId: string, durationMs: float}
type context = {event: event, world: HuntForcedMarch.world}

@module("#src/content/Responses.res.js") external isYou: context => bool = "isYou"
let beforeEffectExpires = leadMs =>
  ({event}: context) => ReactionTiming.remaining(event.durationMs, leadMs)

let source = "Keheniheyamewi"
let cast = castFrom(source)
let march = DawntrailMarch.directions

let marchRule = (id, key, ~delayMs=?) =>
  bindEffect({
    id,
    eventKind: GainsEffect,
    match: {effectId: Many(march.keys), source},
    condition: isYou,
    ?delayMs,
    postRun: ({event}: context) =>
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
    marchRule("march-soon", "march", ~delayMs=Computed(beforeEffectExpires(4000.0))),
    cast("malignant-mucus", One("96FD"), interrupt()),
  ],
)
