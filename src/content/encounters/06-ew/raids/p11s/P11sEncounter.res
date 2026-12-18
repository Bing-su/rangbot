open EncounterDefinition
open! P11sState

@val @scope("Number") external parseInt: (string, int) => float = "parseInt"

let firstMarker = Int.toFloat(0x01db)
let directionByPattern = Map.fromArray([
  ("001", "NW"),
  ("010", "E"),
  ("011", "NE"),
  ("100", "SW"),
  ("101", "W"),
  ("110", "SE"),
])
let info = {severity: Info}
let unknownOffset = ({state}: context) => state.offset->Null.toOption->Option.isNone
let rememberOffset = ({state, event}: context) => {
  ...state,
  offset: Null.make(parseInt(event.markerId, 16) -. firstMarker),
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
let followupRules =
  [
    ("jury-light-followup", "81E8", "healerStacks"),
    ("jury-dark-followup", "81E9", "partners"),
    ("upheld-light-followup", "81F2", "outHealers"),
    ("upheld-dark-followup", "81F3", "inPartners"),
    ("dismissal-dark-followup", "8785", "inPartners"),
    ("dismissal-light-followup", "8784", "healersOut"),
  ]->Array.map(((id, abilityId, key)) =>
    onActionExecution(
      id,
      {abilityId: Many([abilityId])},
      callout(key, ~options={severity: Info, durationMs: 4000.0}),
      ~suppressMs=5000.0,
    )
  )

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
let inLetter = ({state}: executionCheck<state, 'world>) =>
  state.phase->Null.toOption == Some(Letter)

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
  phaseRules
  ->Array.concat([
    bindMarkerObserver({
      id: "marker-offset",
      eventKind: HeadMarker,
      condition: unknownOffset,
      updateState: rememberOffset,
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
  ])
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
      task: {policy: ReplacePending, cancelOn: onPhaseChange},
      postRun: upheldAdd,
    }),
    onActionExecution(
      "upheld-add-followup",
      {abilityId: One("8221")},
      callout("donut", ~options={severity: Info}),
      ~suppressMs=5000.0,
    ),
    onActionExecution(
      "perimeter-towers",
      {abilityId: One("8225")},
      callout("global.getTowers"),
      ~condition=inLetter,
      ~suppressMs=5000.0,
    ),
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
  ])
  ->Array.concat(P11sDarkLight.rules)
  ->Array.concat([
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
