open EncounterDefinition
module Data = ZodiarkState

let eclipseFlags = Many(["00020001", "00200010", "00800040", "10000800"])
let thirdFlag = Map.fromArray([
  ("00020001,00200010", "00800040"),
  ("10000800,00800040", "00020001"),
  ("00020001,10000800", "00200010"),
  ("10000800,00200010", "00800040"),
  ("00200010,10000800", "00800040"),
  ("00200010,00800040", "00020001"),
])

let eclipseDirection = (index, flags) => {
  switch (index, flags) {
  | (0, "00020001") => "W"
  | (0, _) => "NW"
  | (_, "00200010") => "middle"
  | (1, "10000800") => "N"
  | (1, _) => "W"
  | (_, "00020001") => "N"
  | _ => "NE"
  }
}

let recordStars = ({state, event}: Data.mapContext): decision<Data.state> => {
  let eclipse = state.eclipse
  let observed = eclipse.flags->Array.concat([event.flags])
  let third = thirdFlag->Map.get(observed->Array.join(","))
  let flags = third->Option.mapOr(observed, third => observed->Array.concat([third]))
  let next = {
    ...state,
    eclipse: {...eclipse, flags, locations: eclipse.locations->Array.concat([event.location])},
  }
  if flags->Array.length == 1 {
    {
      state: next,
      alerts: [
        authoredAlert(
          "eclipseDirection",
          ~options={
            values: dict{"dir": eclipseDirection(0, event.flags)},
          },
        ),
      ],
    }
  } else {
    switch (eclipse.flags->Array.get(0), third) {
    | (Some(first), Some(third)) => {
        state: next,
        alerts: [
          authoredAlert(
            "eclipseRoute",
            ~options={
              severity: Info,
              durationMs: 19000.0,
              values: dict{
                "first": eclipseDirection(0, first),
                "second": eclipseDirection(1, event.flags),
                "third": eclipseDirection(2, third),
              },
            },
          ),
        ],
      }
    | _ => {state: next}
    }
  }
}

let explosion = ({state}: Data.context): decision<Data.state> => {
  let explosions = state.eclipse.explosions + 1
  let next = {...state, eclipse: {...state.eclipse, explosions}}
  if explosions >= 3 {
    {state: next}
  } else {
    let dir =
      state.eclipse.flags
      ->Array.get(explosions)
      ->Option.mapOr("unknown", eclipseDirection(explosions, _))
    {state: next, alerts: [authoredAlert("eclipseDirection", ~options={values: dict{"dir": dir}})]}
  }
}

let rules = [
  bindAbility({
    id: "eclipse-start",
    eventKind: StartsUsing,
    match: {abilityId: One("67C3"), source: Data.zodiark},
    updateState: ({state}: Data.context) => {...state, eclipse: Data.emptyEclipse()},
  }),
  bindMapEffect({
    id: "eclipse-stars",
    eventKind: MapEffect,
    match: {location: Many(["06", "07", "08"]), flags: eclipseFlags},
    condition: ({state, event}: Data.mapContext) =>
      state.eclipse.explosions == 0 &&
      state.eclipse.flags->Array.length < 2 &&
      !(state.eclipse.locations->Array.includes(event.location)),
    postRun: recordStars,
  }),
  bindExecution({
    id: "eclipse-explosion",
    eventKind: ActionExecution,
    match: {abilityId: One("67E7"), source: Data.zodiark},
    condition: ({state}: Data.context) => state.eclipse.explosions < 3,
    suppressMs: Fixed(2000.0),
    postRun: explosion,
  }),
]
