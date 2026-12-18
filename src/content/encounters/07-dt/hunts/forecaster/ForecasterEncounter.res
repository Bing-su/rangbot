open EncounterDefinition

type state = {safe: array<string>}
type yell = {npcYellId: string}
type context = {event: yell, state: state}

let source = "The Forecaster"
let cast = castFrom(source)
let initialState = () => {safe: []}

let forecasts = Map.fromArray([
  ("425E", ["under", "out", "intercards"]),
  ("425F", ["out", "behind", "under"]),
  ("4260", ["intercards", "out", "behind"]),
  ("4261", ["behind", "under", "out"]),
])
let changes = Map.fromArray([
  ("428A", ("intercards", "under")),
  ("428B", ("behind", "intercards")),
  ("428C", ("under", "out")),
  ("428D", ("out", "behind")),
])

// Yells revise retained observations independently of player combat and the clock.
let encounter = HuntCasts.encounter(
  ~id="dt-hunt-forecaster",
  ~zones=Zone("4A8"),
  ~rootActor=HuntCasts.identifyYellOrCaster,
  ~initialState,
  [
    cast("wildfire", One("9684"), callout("global.getUnder")),
    cast("hyperelectricity", One("9685"), callout("outOfMelee")),
    cast("gale-force-winds", One("9686"), callout("global.getBehind")),
    cast("blizzard", One("9687"), callout("global.intercards")),
    bindYell({
      id: "forecast",
      eventKind: NpcYell,
      match: {npcNameId: "347D", npcYellId: Many(forecasts->Map.keys->Array.fromIterator)},
      updateState: ({event}: context) => {
        safe: forecasts->Map.get(event.npcYellId)->Option.mapOr([], Array.copy),
      },
    }),
    bindYell({
      id: "change",
      eventKind: NpcYell,
      match: {npcNameId: "347D", npcYellId: Many(changes->Map.keys->Array.fromIterator)},
      updateState: ({state, event}: context) =>
        switch changes->Map.get(event.npcYellId) {
        | Some((previous, replacement)) => {
            safe: state.safe->Array.map(safe => safe == previous ? replacement : safe),
          }
        | None => state
        },
    }),
    bindAbility({
      id: "weather-channel",
      eventKind: StartsUsing,
      match: {abilityId: Many(["967C", "967E", "9680", "9682"]), source},
      postRun: ({state}: context) =>
        switch state.safe {
        | [first, second, third] => {
            state: initialState(),
            alerts: [
              authoredAlert(
                "sequence",
                ~options={
                  durationMs: 11000.0,
                  values: dict{"first": first, "second": second, "third": third},
                },
              ),
            ],
          }
        | _ => {state: initialState(), diagnostic: InsufficientEvidence}
        },
    }),
  ],
)
