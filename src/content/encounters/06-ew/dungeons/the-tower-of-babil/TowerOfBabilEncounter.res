open EncounterDefinition

type polarityMark = {negative: bool, observedAtMs: float}
type state = {playerMark: Null.t<polarityMark>, barnabasMark: Null.t<polarityMark>}
type polarityCast = Scrapline | Pound(bool)
type ability = {abilityId: string}
type castContext = {event: ability, nowMs: float, state: state}
type marker = {markerId: string, targetId: string}
type markerContext = {state: state, event: marker, world: targetWorld, nowMs: float}

let barnabas = "Barnabas"
let lugae = "Lugae"
let anima = "Anima"
let barnabasCast = castFrom(barnabas)
let emptyMarks = (): state => {playerMark: Null.null, barnabasMark: Null.null}
let info = {severity: Info}
let polarityCasts = matchAbility([
  ("6246", Scrapline),
  ("62F0", Scrapline),
  ("6245", Pound(true)),
  ("62EE", Pound(false)),
])
// The 6.7s casts are about 30s apart, so a marker from the previous cast has expired.
let polarityMarkLifetimeMs = 10000.0

let freshPolarity = (mark, nowMs) =>
  mark
  ->Null.toOption
  ->Option.flatMap(mark =>
    nowMs -. mark.observedAtMs >= polarityMarkLifetimeMs ? None : Some(mark.negative)
  )

let resolvePolarity = ({event, nowMs, state}: castContext): decision<state> =>
  switch polarityCasts.get(event.abilityId) {
  | None => {}
  | Some(cast) =>
    let (mechanic, bossNegative) = switch cast {
    | Pound(negative) => ("pound", Some(negative))
    | Scrapline => ("scrapline", freshPolarity(state.barnabasMark, nowMs))
    }
    let playerNegative = freshPolarity(state.playerMark, nowMs)
    switch (playerNegative, bossNegative) {
    | (Some(player), Some(boss)) =>
      let distance = player == boss ? "Close" : "Far"
      {state: emptyMarks(), alerts: [authoredAlert(mechanic ++ distance, ~options=info)]}
    | _ => {state: emptyMarks(), diagnostic: InsufficientEvidence}
    }
  }

let encounter = define({
  id: "ew-dungeon-the-tower-of-babil",
  zoneId: Zone("3C9"),
  initialState: emptyMarks,
  triggers: [
    barnabasCast("ground-and-pound", Many(["6247", "62EA"]), callout("global.awayFromFront")),
    bindMarker({
      id: "player-polarity",
      eventKind: HeadMarker,
      match: {markerId: Many(["00A2", "00A3"])},
      condition: ({event, world}: markerContext) =>
        isTarget({event: {targetId: event.targetId}, world}),
      updateState: ({state, event, nowMs}: markerContext) => {
        ...state,
        playerMark: Null.make({negative: event.markerId == "00A3", observedAtMs: nowMs}),
      },
    }),
    bindMarker({
      id: "barnabas-polarity",
      eventKind: HeadMarker,
      match: {markerId: Many(["0122", "0123"]), target: barnabas},
      updateState: ({state, event, nowMs}: markerContext) => {
        ...state,
        barnabasMark: Null.make({negative: event.markerId == "0122", observedAtMs: nowMs}),
      },
    }),
    bindAbility({
      id: "dynamic-polarity",
      eventKind: StartsUsing,
      match: {abilityId: Many(polarityCasts.keys), source: barnabas},
      delayMs: Fixed(500.0),
      postRun: resolvePolarity,
    }),
    barnabasCast("rolling-scrapline", One("62EB"), callout("global.outOfMelee", ~options=info)),
    bindMarker({
      id: "shocking-force",
      eventKind: HeadMarker,
      match: {markerId: One("003E")},
      response: stack(),
    }),
    onActionEffect(
      "magitek-chakram",
      {abilityId: One("62F3"), source: lugae},
      callout("shrink", ~options=info),
      ~suppressMs=10000.0,
    ),
    onActionEffect(
      "downpour",
      {abilityId: One("62F5"), source: lugae},
      callout("frog", ~options=info),
    ),
    onCast("thermal-suppression", {abilityId: One("62FA"), source: lugae}, aoe()),
    onActionEffect(
      "magitek-explosive",
      {abilityId: One("62F8"), source: lugae},
      callout("avoidBombLines", ~options=info),
    ),
    onActionEffect(
      "lunar-nail",
      {abilityId: One("62FE"), source: anima},
      callout("safeQuadrant", ~options=info),
    ),
    onCast("mega-graviton", {abilityId: One("6300"), source: anima}, aoe()),
    onCast(
      "aetherial-pull",
      {abilityId: One("6301"), source: "Mega-graviton"},
      callout("awayFromTether"),
      ~options={condition: isTarget},
    ),
    onActionEffect(
      "boundless-pain",
      {abilityId: One("6303"), source: anima},
      callout("getToCorner"),
    ),
    bindMarker({
      id: "coffin-scratch",
      eventKind: HeadMarker,
      match: {markerId: One("00C5")},
      condition: isTarget,
      alert: authoredAlert("chasingPuddles"),
    }),
  ],
})
