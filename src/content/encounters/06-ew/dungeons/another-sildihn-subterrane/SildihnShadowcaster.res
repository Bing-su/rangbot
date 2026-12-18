open EncounterDefinition
module Fight = SildihnState
module Input = CombatContext
type context = Fight.context
type state = Fight.state
type shadow = Fight.shadow
type color = Fight.color

let shadowcaster = "Shadowcaster Zeless Gah"
let infernBrand = "Infern Brand"
let brandNumbers = ["CC4", "CC5", "CC6", "CC7"]
let orangeCounts = ["1C2", "1C3", "1C4", "1C5"]
let blueCounts = ["1C6", "1C7", "1C8", "1C9"]
let lineCounts = orangeCounts->Array.concat(blueCounts)
let portalMessages = dict{
  "1CD": "blueEast",
  "1CE": "orangeWest",
  "1D2": "orangeEast",
  "1D3": "blueWest",
}
let info = {severity: Info}

let brandColor = (fonts): option<color> =>
  switch fonts {
  | 3 => Some(Blue)
  | 2 => Some(Orange)
  | _ => None
  }
let otherColor = (color: color): color => color == Blue ? Orange : Blue

let startCorner = (brands, num) => {
  let effects = brands->Dict.toArray
  effects->Array.sort(((a, _), (b, _)) =>
    Float.compare(Input.parseInt(b, 16), Input.parseInt(a, 16))
  )
  let counts = effects->Array.map(((_, count)) => count)
  if counts->Array.length != 8 || counts->Set.fromArray->Set.size != 8 {
    None
  } else {
    let blue =
      counts
      ->Array.slice(~start=0, ~end=4)
      ->Array.indexOf(blueCounts->Array.get(num - 1)->Option.getOr(""))
    let orange =
      counts
      ->Array.slice(~start=4, ~end=8)
      ->Array.indexOf(orangeCounts->Array.get(num - 1)->Option.getOr(""))
    blue < 0 || orange < 0 ? None : Some((orange < 2 ? "S" : "N") ++ (blue < 2 ? "E" : "W"))
  }
}

let cut = (color, num, ~prepare=false, ()) => {
  let key = switch color {
  | None => prepare ? "prepareCut" : "cutBrand"
  | Some(Fight.Blue) => prepare ? "moveBlue" : "cutBlue"
  | Some(Fight.Orange) => prepare ? "moveOrange" : "cutOrange"
  }
  authoredAlert(key, ~options={severity: prepare ? Info : Alert})->withValues(
    dict{"num": Numeric(Int.toFloat(num))},
  )
}
let cutAfterWard = (shadow: shadow) => {
  let {fifthWaves, fifthCuts, fifthColor, brand} = shadow
  let color = fifthColor->Null.toOption
  switch brand->Null.toOption {
  | Some(num)
    if (num == 3 || num == 4) && ((fifthWaves == 1 && fifthCuts == 1) || fifthWaves == 3) =>
    Some(cut(color, num, ~prepare=num == 4, ()))
  | Some(1) if fifthWaves == 2 => Some(cut(color, 1, ()))
  | _ => None
  }
}
let fifthCut = (shadow: shadow) => {
  let {fifthCuts, fifthWaves, fifthColor, brand} = shadow
  let color = fifthColor->Null.toOption
  switch (brand->Null.toOption, fifthCuts) {
  | (Some(2), 1 | 6) => Some(cut(color, 2, ()))
  | (Some((3 | 4) as num), 2) if fifthWaves == 1 => Some(cut(color, num, ~prepare=num == 4, ()))
  | (Some(4), 3 | 7) => Some(cut(color, 4, ()))
  | (Some(1 | 2), 4) => Some(authoredAlert("baitWardTwo"))
  | (_, 4) => Some(authoredAlert("global.baitPuddles", ~options=info))
  | (Some(3 | 4), 6) => Some(authoredAlert("baitWardThree"))
  | _ => None
  }
}

let infernBrandRound_updateState = ({state}: context) => {
  ...state,
  shadow: {...Fight.initialShadow(), round: state.shadow.round + 1},
}
let inSecond = ({state}: context) => state.shadow.round == 2
let inFifth = ({state}: context) => state.shadow.round == 5
let arcaneFont_condition = (context: context) =>
  inSecond(context) && Option.isNone(context.state.shadow.brand->Null.toOption)
let arcaneFont_updateState = ({state}: context) => {
  ...state,
  shadow: {...state.shadow, fonts: state.shadow.fonts + 1},
}

type brandMatch = {effectId: abilities, target: string, count: abilities}
external bindBrand: logRule<effectEvent, brandMatch, context, state, 'result> => trigger =
  "%identity"
external effectDecision: logRule<
  effectEvent,
  effectMatch,
  context,
  state,
  option<decision<state>>,
> => trigger = "%identity"
let brandMatch: brandMatch = {effectId: One("95D"), target: infernBrand, count: Many(lineCounts)}

let infernBrandColor_rule = bindBrand({
  id: "infern-brand-color",
  eventKind: GainsEffect,
  match: brandMatch,
  condition: inSecond,
  updateState: ({state, event}: context) => {
    ...state,
    shadow: {
      ...state.shadow,
      brands: Input.collect(state.shadow.brands, event.targetId, event.count),
    },
  },
})

let secondBrandStart_condition = context => inSecond(context) && Input.isYou(context)
let secondBrandStart_guard = inSecond
let secondBrandStart_postRun = ({state, event}: context): decision<state> => {
  let num = brandNumbers->Array.indexOf(event.effectId) + 1
  let color = brandColor(state.shadow.fonts)->Option.mapOr("unknown", Fight.colorKey)
  let corner = startCorner(state.shadow.brands, num)
  let durationMs = Math.max(event.durationMs -. 100.0, 0.0)
  let values = switch corner {
  | Some(corner) =>
    dict{"color": Text(color), "num": Numeric(Int.toFloat(num)), "corner": Text(corner)}
  | None => dict{"color": Text(color), "num": Numeric(Int.toFloat(num))}
  }
  let key = Option.isNone(corner) ? "brandNumber" : "brandNumberCorner"
  {
    state: {...state, shadow: {...state.shadow, brand: Null.make(num), brands: dict{}}},
    alerts: [authoredAlert(key, ~options={severity: Info, durationMs})->withValues(values)],
  }
}
let secondBrandFirstCut_condition = secondBrandStart_condition
let secondBrandFirstCut_postRun = ({state}: context): decision<state> => {
  let color = brandColor(state.shadow.fonts)
  let nextSecondColor = color->Option.map(otherColor)->Null.fromOption
  let alert = Option.isNone(color) ? authoredAlert("firstCut") : cut(color, 1, ())
  {state: {...state, shadow: {...state.shadow, nextSecondColor}}, alerts: [alert]}
}

let secondBrandNextCut_rule = bindBrand({
  id: "second-brand-next-cut",
  eventKind: LosesEffect,
  match: brandMatch,
  condition: (context: context) => {
    let next = mod(lineCounts->Array.indexOf(context.event.count) + 1, 4) + 1
    inSecond(context) && context.state.shadow.brand->Null.toOption == Some(next)
  },
  guard: inSecond,
  delayMs: Computed(
    ({state, nowMs}: context) =>
      state.shadow.lastPersonalCut
      ->Null.toOption
      ->Option.mapOr(0.0, last => Math.max(0.0, last +. 7960.0 -. nowMs)),
  ),
  postRun: ({state, event}: context): option<decision<state>> => {
    let shadow = state.shadow
    let color = shadow.nextSecondColor->Null.toOption->Option.orElse(brandColor(shadow.fonts))
    switch (shadow.brand->Null.toOption, color) {
    | (Some(brand), Some(color)) =>
      let prior: color = blueCounts->Array.includes(event.count) ? Blue : Orange
      let follows = brand == 1 ? prior != color : prior == color
      if follows {
        let nextSecondColor = Null.make(brand == 1 ? color : otherColor(color))
        Some({
          state: {...state, shadow: {...shadow, nextSecondColor}},
          alerts: [cut(Some(color), brand, ())],
        })
      } else {
        None
      }
    | _ => None
    }
  },
})

let personalCrypticFlame_updateState = ({state, nowMs}: context) => {
  ...state,
  shadow: {...state.shadow, lastPersonalCut: Null.make(nowMs)},
}
let banishment_postRun = ({event}: context): option<decision<state>> =>
  portalMessages
  ->Dict.get(event.count)
  ->Option.map(key => {alerts: [authoredAlert(key, ~options=info)]})
let fifthBrandStart_condition = context => inFifth(context) && Input.isYou(context)
let fifthBrandStart_guard = inFifth
let fifthBrandStart_postRun = ({state, event}: context): decision<state> => {
  let num = brandNumbers->Array.indexOf(event.effectId) + 1
  let key = num <= 2 ? "brandMiddle" : "brandOutBait"
  {
    state: {...state, shadow: {...state.shadow, brand: Null.make(num)}},
    alerts: [authoredAlert(key, ~options=info)->withValues(dict{"num": Numeric(Int.toFloat(num))})],
  }
}
let fifthBrandFirstCut_condition = fifthBrandStart_condition
let fifthBrandWave_condition = inFifth
let fifthBrandWave_updateState = ({state}: context) => {
  ...state,
  shadow: {...state.shadow, fifthWaves: state.shadow.fifthWaves + 1},
}
let fifthBrandCutAfterBait_condition = (context: context) =>
  inFifth(context) && context.event.durationMs <= 2000.0 && Input.isYou(context)
let fifthBrandCutAfterBait_guard = inFifth
let fifthBrandCutAfterBait_delayMs = ({event}: context) => event.durationMs
let fifthBrandCutAfterBait_postRun = ({state}: context): option<decision<state>> =>
  cutAfterWard(state.shadow)->Option.map(alert => {alerts: [alert]})

let fifthBrandNextCut_rule = bindBrand({
  id: "fifth-brand-next-cut",
  eventKind: LosesEffect,
  match: brandMatch,
  condition: inFifth,
  postRun: ({state, event}: context): decision<state> => {
    let fifthCuts = state.shadow.fifthCuts + 1
    let previous = state.shadow.fifthColor->Null.toOption
    let fifthColor = switch (fifthCuts, event.count) {
    | (1, "1C2") => Some(Fight.Orange)
    | (1, "1C6") => Some(Fight.Blue)
    | (4, _) => previous->Option.map(otherColor)
    | _ => previous
    }
    let shadow = {...state.shadow, fifthCuts, fifthColor: fifthColor->Null.fromOption}
    let alerts = fifthCut(shadow)->Option.mapOr([], alert => [alert])
    {state: {...state, shadow}, alerts}
  },
})

let rules = (idFor: CriterionActions.idFor) => [
  onCast("show-of-strength", {abilityId: One(idFor("74AF")), source: shadowcaster}, aoe()),
  onCast("firesteel-fracture", {abilityId: One(idFor("74AD")), source: shadowcaster}, tankCleave()),
  bindAbility({
    id: "infern-brand-round",
    eventKind: StartsUsing,
    match: {abilityId: One("7491"), source: shadowcaster},
    updateState: infernBrandRound_updateState,
  }),
  bindCombatantName({
    id: "arcane-font",
    eventKind: AddedCombatant,
    match: {name: "Arcane Font"},
    condition: arcaneFont_condition,
    updateState: arcaneFont_updateState,
  }),
  infernBrandColor_rule,
  bindEffect({
    id: "second-brand-start",
    eventKind: GainsEffect,
    match: {effectId: Many(["CC4", "CC5", "CC6", "CC7"])},
    condition: secondBrandStart_condition,
    guard: secondBrandStart_guard,
    delayMs: Fixed(200.0),
    postRun: secondBrandStart_postRun,
  }),
  bindEffect({
    id: "second-brand-first-cut",
    eventKind: GainsEffect,
    match: {effectId: One("CC8")},
    condition: secondBrandFirstCut_condition,
    postRun: secondBrandFirstCut_postRun,
  }),
  secondBrandNextCut_rule,
  bindAbility({
    id: "personal-cryptic-flame",
    eventKind: ActionEffect,
    match: {abilityId: One(idFor("74B7")), source: infernBrand},
    condition: Input.isYou,
    updateState: personalCrypticFlame_updateState,
  }),
  effectDecision({
    id: "banishment",
    eventKind: GainsEffect,
    match: {effectId: One("B9A")},
    condition: Input.isYou,
    postRun: banishment_postRun,
  }),
  bindEffect({
    id: "banishment-first-ward",
    eventKind: LosesEffect,
    match: {effectId: One("CCC")},
    condition: Input.isYou,
    delayMs: Fixed(750.0),
    alert: authoredAlert("baitFirstWard", ~options={severity: Info}),
  }),
  bindEffect({
    id: "banishment-second-ward",
    eventKind: LosesEffect,
    match: {effectId: One("CCD")},
    condition: Input.isYou,
    delayMs: Fixed(2000.0),
    alert: authoredAlert("baitSecondWard", ~options={severity: Info}),
  }),
  bindEffect({
    id: "fifth-brand-start",
    eventKind: GainsEffect,
    match: {effectId: Many(["CC4", "CC5", "CC6", "CC7"])},
    condition: fifthBrandStart_condition,
    guard: fifthBrandStart_guard,
    delayMs: Fixed(100.0),
    postRun: fifthBrandStart_postRun,
  }),
  bindEffect({
    id: "fifth-brand-first-cut",
    eventKind: GainsEffect,
    match: {effectId: One("CC8")},
    condition: fifthBrandFirstCut_condition,
    alert: authoredAlert("firstCut"),
  }),
  bindAbility({
    id: "fifth-brand-wave",
    eventKind: ActionEffect,
    match: {abilityId: One(idFor("74BB")), source: infernBrand},
    condition: fifthBrandWave_condition,
    suppressMs: Fixed(1000.0),
    updateState: fifthBrandWave_updateState,
  }),
  effectDecision({
    id: "fifth-brand-cut-after-bait",
    eventKind: GainsEffect,
    match: {effectId: One("B7D")},
    condition: fifthBrandCutAfterBait_condition,
    guard: fifthBrandCutAfterBait_guard,
    delayMs: Computed(fifthBrandCutAfterBait_delayMs),
    postRun: fifthBrandCutAfterBait_postRun,
  }),
  fifthBrandNextCut_rule,
]
