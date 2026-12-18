open EncounterDefinition

type phase = | @as("messengers") Messengers | @as("darkLight") DarkLight | @as("letter") Letter
type color = | @as("dark") Dark | @as("light") Light
type range = Near | Far
type upheld = {sourceId: string, targetId: string, name: string}
type bond = {buddyId: string, buddyName: string, name: string, range: range}
type dike = {atMs: float, abilityId: string, onYou: bool, called: bool}
type state = {
  offset: Null.t<float>,
  phase: Null.t<phase>,
  upheld: array<upheld>,
  divisive: Null.t<color>,
  colors: dict<color>,
  bonds: dict<bond>,
  darkLightCalled: bool,
  cylinders: dict<int>,
  styx: int,
  dike: Null.t<dike>,
}
type actor = {id: option<string>, matches: string => bool, role: unit => option<string>}
type player = {id: option<string>, matches: string => bool, isRole: string => bool}
type world = {actor: string => actor, player: player}
type event = {
  abilityId: string,
  targetId: string,
  target: string,
  sourceId: string,
  source: string,
  markerId: string,
  effectId: string,
  id: string,
}
type context = {state: state, event: event, world: world, nowMs: float}
@val @scope("Number") external parseInt: (string, int) => float = "parseInt"

let boss = "Themis"
let firstMarker = Int.toFloat(0x01db)
let phaseByCast = Map.fromArray([("8219", Messengers), ("81FE", DarkLight), ("87D2", Letter)])
let directionByPattern = Map.fromArray([
  ("001", "NW"),
  ("010", "E"),
  ("011", "NE"),
  ("100", "SW"),
  ("101", "W"),
  ("110", "SE"),
])
let info = {severity: Info}
let initialState = (): state => {
  offset: Null.null,
  phase: Null.null,
  upheld: [],
  divisive: Null.null,
  colors: Dict.make(),
  bonds: Dict.make(),
  darkLightCalled: false,
  cylinders: Dict.make(),
  styx: 4,
  dike: Null.null,
}

let unknownOffset = ({state}: context) => state.offset->Null.toOption->Option.isNone
let rememberOffset = ({state, event}: context) => {
  ...state,
  offset: Null.make(parseInt(event.markerId, 16) -. firstMarker),
}
let changePhase = ({state, event}: context) => {
  ...state,
  phase: phaseByCast->Map.get(event.abilityId)->Null.fromOption,
  upheld: [],
  colors: Dict.make(),
  bonds: Dict.make(),
  darkLightCalled: false,
}

let dike = ({event, state, world, nowMs}: context): decision<state> => {
  let isYou = world.player.matches(event.targetId)
  switch state.dike->Null.toOption {
  | Some(first) if nowMs -. first.atMs < 1000.0 =>
    if first.called || first.abilityId == event.abilityId {
      {}
    } else {
      let alert = if !first.onYou && !isYou {
        authoredAlert("tankBusters", ~options=info)
      } else if world.player.isRole("tank") {
        authoredAlert("tankBusterAndSwap")
      } else {
        authoredAlert("global.tankBusterOnYou", ~options={severity: Alarm})
      }
      {state: {...state, dike: Null.make({...first, called: true})}, alerts: [alert]}
    }
  | _ => {
      state: {
        ...state,
        dike: Null.make({atMs: nowMs, abilityId: event.abilityId, onYou: isYou, called: false}),
      },
    }
  }
}

let upheldDark = ({state, world}: context): decision<state> => {
  let alert = switch state.upheld {
  | [first] if world.player.matches(first.targetId) =>
    authoredAlert("upheldPersonal", ~options={durationMs: 6000.0, severity: Alarm})
  | [first] =>
    authoredAlert("upheldNamed", ~options={durationMs: 6000.0, values: dict{"player": first.name}})
  | _ => authoredAlert("upheldGeneric", ~options={durationMs: 6000.0})
  }
  {state: {...state, upheld: []}, alerts: [alert]}
}

let upheldAdd = ({state, event, world}: context): decision<state> => {
  let tether =
    state.upheld->Array.find(entry => world.actor(entry.sourceId).matches(event.sourceId))
  let alert = switch tether {
  | Some(tether) if world.player.matches(tether.targetId) =>
    authoredAlert("tankTether", ~options={severity: Alarm})
  | Some(tether) => authoredAlert("partyStackNamed", ~options={values: dict{"player": tether.name}})
  | None => authoredAlert("partyStack")
  }
  {state: {...state, upheld: []}, alerts: [alert]}
}

let colorLabel = color =>
  switch color {
  | Light => "light"
  | Dark => "dark"
  }
let rangeLabel = range =>
  switch range {
  | Near => "Near"
  | Far => "Far"
  }

let darkLight = ({state, world}: context): decision<state> => {
  switch world.player.id {
  | None => {diagnostic: InsufficientEvidence}
  | Some(me) =>
    switch (state.bonds->Dict.get(me), state.colors->Dict.get(me)) {
    | (Some(bond), Some(color)) =>
      let role = world.actor(bond.buddyId).role()->Option.getOr("unknown")
      let own = authoredAlert(
        colorLabel(color) ++ rangeLabel(bond.range),
        ~options={
          durationMs: 6000.0,
          values: dict{"player": bond.buddyName, "role": role},
        },
      )
      let others =
        state.bonds
        ->Dict.toArray
        ->Array.filter(((id, other)) => id != me && id != bond.buddyId && other.range == bond.range)
        ->Array.map(((_, other)) => other.name)
        ->Array.toSorted(String.compare)
      let alerts = switch (others->Array.get(0), others->Array.get(1)) {
      | (Some(player1), Some(player2)) => [
          own,
          silentAlert(
            "other" ++ rangeLabel(bond.range),
            {
              severity: Info,
              durationMs: 6000.0,
              values: dict{"player1": player1, "player2": player2},
            },
          ),
        ]
      | _ => [own]
      }
      {state: {...state, darkLightCalled: true}, alerts}
    | _ => {diagnostic: InsufficientEvidence}
    }
  }
}

let ordinaryCasts =
  [
    ("jury-light", "81E6", "proteanHealers", 6000.0),
    ("jury-dark", "81E7", "proteanPartners", 6000.0),
    ("messenger-light", "87B3", "healersOut", 8000.0),
    ("messenger-dark", "87B4", "partnersIn", 8000.0),
    ("dismissal-light", "8784", "knockbackHealers", 6000.0),
    ("dismissal-dark", "8785", "knockbackPartners", 6000.0),
    ("dark-portals", "820D", "darkPortals", 3000.0),
    ("light-portals", "820E", "lightPortals", 3000.0),
    ("dark-orbs", "820F", "darkOrbs", 6000.0),
    ("light-orbs", "8210", "lightOrbs", 6000.0),
    ("twofold-dark", "8211", "twofoldDark", 3000.0),
    ("twofold-light", "8212", "twofoldLight", 3000.0),
  ]->Array.map(((id, abilityId, key, durationMs)) =>
    onCast(
      id,
      {abilityId: One(abilityId), source: boss},
      callout(key, ~options={durationMs: durationMs}),
    )
  )
let followupRules = [
  ("jury-light-followup", "81E8", "healerStacks"),
  ("jury-dark-followup", "81E9", "partners"),
  ("upheld-light-followup", "81F2", "outHealers"),
  ("upheld-dark-followup", "81F3", "inPartners"),
  ("dismissal-dark-followup", "8785", "inPartners"),
  ("dismissal-light-followup", "8784", "healersOut"),
]->Array.map(((id, abilityId, key)) =>
  bindAbility({
    id,
    eventKind: ActionEffect,
    match: {abilityId: Many([abilityId])},
    suppressMs: Fixed(5000.0),
    alert: authoredAlert(key, ~options={severity: Info, durationMs: 4000.0}),
  })
)

let displayName = name => name == "" ? "???" : name
let rememberUpheld = ({state, event, world}: context) =>
  switch (world.actor(event.sourceId).id, world.actor(event.targetId).id) {
  | (Some(sourceId), Some(targetId)) =>
    let earlier = state.upheld->Array.filter(tether => tether.sourceId != sourceId)
    {
      ...state,
      upheld: earlier->Array.concat([{sourceId, targetId, name: displayName(event.target)}]),
    }
  | _ => state
  }
let clearUpheld = ({state}: context) => {...state, upheld: []}
let upheldDelay = ({state}: context) =>
  state.phase->Null.toOption == Some(Messengers) ? 5700.0 : 0.0
let inLetter = ({state}: context) => state.phase->Null.toOption == Some(Letter)

let warnDivisive = ({state, event}: context): decision<state> => {
  let light = event.abilityId == "81EC"
  let key = light ? "sidesHealers" : "sidesPartners"
  {
    state: {...state, divisive: Null.make(light ? Light : Dark)},
    alerts: [authoredAlert(key, ~options={durationMs: 6000.0})],
  }
}
let warnDivisiveFollowup = ({state}: context): decision<state> =>
  switch state.divisive->Null.toOption {
  | Some(color) => {
      state: {...state, divisive: Null.null},
      alerts: [
        authoredAlert(
          color == Light ? "healersOut" : "inPartners",
          ~options={severity: Info, durationMs: 4000.0},
        ),
      ],
    }
  | None => {}
  }

let rememberColor = ({state, event, world}: context) =>
  switch world.actor(event.targetId).id {
  | Some(id) =>
    let colors = Dict.copy(state.colors)
    let light = event.effectId == "DE1" || event.effectId == "DE3"
    colors->Dict.set(id, light ? Light : Dark)
    {...state, colors}
  | None => state
  }

let needsCall = ({state}: context) => !state.darkLightCalled
let rememberPair = ({state, event, world}: context) =>
  switch (world.actor(event.sourceId).id, world.actor(event.targetId).id) {
  | (Some(left), Some(right)) =>
    let range = event.id == "00F0" || event.id == "00F1" ? Near : Far
    let bonds = Dict.copy(state.bonds)
    let sourceName = displayName(event.source)
    let targetName = displayName(event.target)
    bonds->Dict.set(left, {buddyId: right, buddyName: targetName, name: sourceName, range})
    bonds->Dict.set(right, {buddyId: left, buddyName: sourceName, name: targetName, range})
    {...state, bonds}
  | _ => state
  }

let warnLightstream = ({state, event, world}: context): decision<state> => {
  let marker = parseInt(event.markerId, 16) -. state.offset->Null.toOption->Option.getOr(0.0)
  switch world.actor(event.targetId).id {
  | Some(id) if marker == Int.toFloat(0x009c) || marker == Int.toFloat(0x009d) =>
    let cylinders = Dict.copy(state.cylinders)
    cylinders->Dict.set(id, marker == Int.toFloat(0x009d) ? 1 : 0)
    let ordered =
      cylinders
      ->Dict.toArray
      ->Array.toSorted(((left, _), (right, _)) => String.compare(left, right))
    if ordered->Array.length < 3 {
      {state: {...state, cylinders}}
    } else {
      let pattern = ordered->Array.map(((_, value)) => Int.toString(value))->Array.join("")
      let alerts =
        directionByPattern
        ->Map.get(pattern)
        ->Option.mapOr([], direction => [authoredAlert("global.direction." ++ direction)])
      {state: {...state, cylinders: Dict.make()}, alerts}
    }
  | _ => {}
  }
}

let hasCylinders = ({state}: context) => state.cylinders->Dict.keysToArray->Array.length > 0
let clearCylinders = ({state}: context) => {...state, cylinders: Dict.make()}
let warnStyx = ({state}: context): decision<state> => {
  let styx = state.styx + 1
  let alert =
    authoredAlert("styx", ~options=info)->withValues(dict{"num": Numeric(Int.toFloat(styx))})
  {state: {...state, styx}, alerts: [alert]}
}

let rules =
  [
    bindMarkerObserver({
      id: "marker-offset",
      eventKind: HeadMarker,
      condition: unknownOffset,
      updateState: rememberOffset,
    }),
    bindAbility({
      id: "phase",
      eventKind: StartsUsing,
      match: {abilityId: Many(["8219", "81FE", "87D2"]), source: boss},
      updateState: changePhase,
    }),
    onCast(
      "eunomia",
      {abilityId: One("822B"), source: boss},
      callout("global.bleedAoe", ~options={severity: Info}),
    ),
    bindAbility({
      id: "dike",
      eventKind: StartsUsing,
      match: {abilityId: Many(["8230", "822F"])},
      postRun: dike,
    }),
  ]
  ->Array.concat(ordinaryCasts)
  ->Array.concat(followupRules)
  ->Array.concat([
    bindTether({
      id: "record-upheld-tether",
      eventKind: Tether,
      match: {id: One("00F9")},
      updateState: rememberUpheld,
    }),
    bindAbility({
      id: "upheld-light",
      eventKind: StartsUsing,
      match: {abilityId: One("87D3"), source: boss},
      updateState: clearUpheld,
      alert: authoredAlert("partyInOutHealers", ~options={durationMs: 6000.0}),
    }),
    bindAbility({
      id: "upheld-dark",
      eventKind: StartsUsing,
      match: {abilityId: One("87D4"), source: boss},
      postRun: upheldDark,
    }),
    bindAbility({
      id: "upheld-add",
      eventKind: StartsUsing,
      match: {abilityId: One("87D1")},
      delayMs: Computed(upheldDelay),
      task: {policy: ReplacePending, cancelOn: {triggerId: One("phase")}},
      postRun: upheldAdd,
    }),
    bindAbility({
      id: "upheld-add-followup",
      eventKind: ActionEffect,
      match: {abilityId: One("8221")},
      suppressMs: Fixed(5000.0),
      alert: authoredAlert("donut", ~options={severity: Info}),
    }),
    bindAbility({
      id: "perimeter-towers",
      eventKind: ActionEffect,
      match: {abilityId: One("8225")},
      condition: inLetter,
      suppressMs: Fixed(5000.0),
      alert: authoredAlert("global.getTowers"),
    }),
    bindAbility({
      id: "divisive",
      eventKind: StartsUsing,
      match: {abilityId: Many(["81EC", "81ED"]), source: boss},
      postRun: warnDivisive,
    }),
    bindAbility({
      id: "divisive-followup",
      eventKind: ActionEffect,
      match: {abilityId: One("81EE")},
      suppressMs: Fixed(5000.0),
      postRun: warnDivisiveFollowup,
    }),
    bindEffect({
      id: "dark-light-color",
      eventKind: GainsEffect,
      match: {effectId: Many(["DE1", "DE2", "DE3", "DE4"])},
      updateState: rememberColor,
    }),
    bindTether({
      id: "dark-light-pair",
      eventKind: Tether,
      match: {id: Many(["00EC", "00ED", "00EE", "00EF", "00F0", "00F1"])},
      condition: needsCall,
      updateState: rememberPair,
      delayMs: Fixed(500.0),
      task: {policy: KeepPending, cancelOn: {triggerId: One("phase")}},
      postRun: darkLight,
    }),
    bindMarker({
      id: "lightstream",
      eventKind: HeadMarker,
      match: {target: "Arcane Cylinder"},
      postRun: warnLightstream,
    }),
    bindAbility({
      id: "lightstream-resolve",
      eventKind: ActionEffect,
      match: {abilityId: One("8207"), source: "Arcane Cylinder"},
      condition: hasCylinders,
      updateState: clearCylinders,
    }),
    bindAbility({
      id: "styx",
      eventKind: StartsUsing,
      match: {abilityId: One("8217"), source: boss},
      postRun: warnStyx,
    }),
  ])

let encounter = define({
  id: "ew-raid-p11s",
  zoneId: Zone("480"),
  initialState,
  triggers: rules,
})
