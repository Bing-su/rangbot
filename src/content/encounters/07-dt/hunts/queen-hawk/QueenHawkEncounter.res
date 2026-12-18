open EncounterDefinition

type event = {effectId: string}
type context = {event: event, world: HuntForcedMarch.world}

@module("#src/content/Responses.res.js") external isYou: context => bool = "isYou"

let source = "Queen Hawk"
let cast = castFrom(source)
let march = DawntrailMarch.directions

let encounter = casts(
  ~id="dt-hunt-queen-hawk",
  ~zoneId="4A3",
  [
    cast("bee-be-gone", One("9A3A"), callout("stayOut", ~options={durationMs: 13000.0})),
    cast("bee-be-here", One("9A3B"), callout("stayIn", ~options={durationMs: 13000.0})),
    cast("resonant-buzz", One("9A3E"), aoe()),
    bindEffect({
      id: "forced-march",
      eventKind: GainsEffect,
      match: {effectId: Many(march.keys), source},
      condition: isYou,
      postRun: ({event}: context) =>
        switch march.get(event.effectId) {
        | None => {}
        | Some(direction) => {
            alerts: [
              authoredAlert("march." ++ direction, ~options={severity: Info, durationMs: 8000.0}),
            ],
          }
        },
    }),
    cast("straight-spindle", One("9A42"), callout("global.awayFromFront")),
    cast("frenzied-sting", One("9A41"), tankBuster({})),
  ],
)
