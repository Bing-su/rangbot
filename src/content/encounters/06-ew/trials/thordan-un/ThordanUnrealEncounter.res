open EncounterDefinition
module Compass = CompassGeometry

type recipient = {id: string, name: string}
type state = {
  phase: int,
  mainTank: Null.t<string>,
  thrusts: dict<string>,
  thrustResolved: bool,
  swordKnight: Null.t<string>,
  shieldKnight: Null.t<string>,
  swordTarget: Null.t<recipient>,
  shieldTarget: Null.t<recipient>,
  defamationCount: int,
}
type stateContext = {state: state}
type actor = {id: option<string>, matches: string => bool}
type player = {matches: string => bool}
type world = {actor: string => actor, player: player}
type castEvent = {sourceId: string, targetId: string, target: string}
type castContext = {state: state, event: castEvent, world: world}
type effectEvent = {effectId: string, targetId: string, target: string}
type effectContext = {state: state, event: effectEvent, world: world}
type tetherEvent = {sourceId: string, targetId: string, source: string, target: string}
type tetherContext = {event: tetherEvent, world: world}
type markerEvent = {targetId: string, target: string}
type markerContext = {state: state, event: markerEvent, world: world}
type personalMarker = {state: state, event: targetEvent, world: targetWorld}
type coordinate = option<Compass.logCoordinate>
type snapshot = {heading: coordinate, x: coordinate, y: coordinate}
type snapshotEvent = {source: string, sourceSnapshot: snapshot}
type snapshotContext = {state: state, event: snapshotEvent}

let direction8 = CompassGeometry.direction8
let rotate8 = CompassGeometry.rotate8

let boss = "King Thordan"
let cast = castFrom(boss)
let knights = Many(["Ser Adelphel", "Ser Janlenoux"])
let sortedDirections = ["E", "N", "NE", "NW", "S", "SE", "SW", "W"]
let tripleThrust: abilitySourceMatch = {
  abilityId: One("89B7"),
  sources: Many(["Ser Ignasse", "Ser Paulecrain", "Ser Vellguine"]),
}
let info = {severity: Info}
let alarm = {severity: Alarm}
let cues = ThordanCueEvents.cues
let opposite = direction => rotate8(direction, 4.0)

let resolveThrusts = thrusts => {
  let headings = thrusts->Dict.valuesToArray
  if headings->Array.length != 3 {
    []
  } else {
    let unsafe =
      headings->Array.flatMap(direction => [direction, opposite(direction)])->Set.fromArray
    let safe = sortedDirections->Array.filter(direction => !(unsafe->Set.has(direction)))
    switch safe {
    | [first, second] => [
        authoredAlert(
          "safeThrust",
          ~options={...info, values: dict{"first": first, "second": second}},
        ),
      ]
    | _ => []
    }
  }
}

let bladedanceAlert = state =>
  switch (state.swordTarget->Null.toOption, state.shieldTarget->Null.toOption) {
  | (Some(sword), Some(shield)) if sword.id == shield.id =>
    authoredAlert("singleDance", ~options={values: dict{"target": sword.name}})
  | (Some(sword), Some(shield)) =>
    authoredAlert(
      "doubleDance",
      ~options={values: dict{"sword": sword.name, "shield": shield.name}},
    )
  | _ => authoredAlert("unknownDance")
  }

let selectDanceTarget = ({state, event, world}: castContext) =>
  switch world.actor(event.targetId).id {
  | Some(id) if event.target != "" =>
    let target: recipient = {id, name: event.target}
    let knight = world.actor(event.sourceId)
    if state.swordKnight->Null.mapOr(false, knight.matches) {
      {...state, swordTarget: Null.make(target)}
    } else if state.shieldKnight->Null.mapOr(false, knight.matches) {
      {...state, shieldTarget: Null.make(target)}
    } else {
      state
    }
  | _ => state
  }

let furySpear = ({state, event, world}: markerContext): decision<state> => {
  let tank = state.mainTank->Null.mapOr(false, world.player.matches)
  let severity = tank ? Alarm : Alert
  let alert = if world.player.matches(event.targetId) {
    authoredAlert("spearYou", ~options={severity: severity})
  } else if tank {
    authoredAlert("spearMainTank", ~options={severity: severity})
  } else {
    authoredAlert("spearOther", ~options={severity, values: dict{"target": event.target}})
  }
  {alerts: [alert]}
}

let observeHeading = (snapshot: snapshot) =>
  Compass.measured(snapshot.heading)->Option.map(heading =>
    direction8(Compass.headingBearingRadians(heading))
  )

let awaitingThrust = ({state}: snapshotContext) => state.phase == 2 && !state.thrustResolved

let cue = (id, events, beforeMs, alert, ~condition=?) =>
  bindTimelineCue({
    id,
    on: {kind: TimelineCue, eventId: Many(events), beforeMs, suppressMs: 5000.0},
    ?condition,
    alert,
  })

let encounter = define({
  id: "ew-trial-thordan-un",
  zoneId: Zone("497"),
  initialState: () => {
    phase: 1,
    mainTank: Null.null,
    thrusts: Dict.make(),
    thrustResolved: false,
    swordKnight: Null.null,
    shieldKnight: Null.null,
    swordTarget: Null.null,
    shieldTarget: Null.null,
    defamationCount: 1,
  },
  triggers: [
    cue("ascalons-might", cues.ascalon, 4000.0, tankCleaveCue()),
    cue("heavenly-slash", cues.slash, 4000.0, tankCleaveCue()),
    cue(
      "heavensflame",
      cues.heavensflame,
      10000.0,
      authoredAlert("baitHeavensflame", ~options=info),
    ),
    cue("faith-unmoving", cues.faith, 6000.0, authoredAlert("global.knockback"), ~condition=(
      {state}: timelineContext<state>,
    ) => state->Option.mapOr(false, state => state.phase == 2)),
    cue("dimensional-collapse", cues.collapse, 10000.0, authoredAlert("baitGravity")),
    cue("light-of-ascalon", cues.light, 5000.0, authoredAlert("lightOfAscalon", ~options=info)),
    cue("ultimate-end", cues.ultimateEnd, 6000.0, authoredAlert("global.bigAoe", ~options=info)),
    bindAbility({
      id: "intermission",
      eventKind: ActionEffect,
      match: {abilityId: Many(["89BA", "89BB"]), source: boss},
      condition: ({state}: stateContext) => state.phase < 2,
      updateState: ({state}: stateContext) => {...state, phase: 2},
    }),
    bindExecution({
      id: "knights-of-the-round",
      eventKind: ActionExecution,
      match: {abilityId: One("89CB"), source: boss},
      updateState: ({state}: stateContext) => {...state, phase: max(state.phase, 2) + 1},
    }),
    bindAbility({
      id: "main-tank",
      eventKind: ActionEffect,
      match: {abilityId: One("89BC"), source: boss},
      updateState: ({state, event, world}: castContext) => {
        let mainTank = world.actor(event.targetId).id
        {...state, mainTank: mainTank->Option.mapOr(state.mainTank, Null.make)}
      },
    }),
    bindMarker({
      id: "lightning-storm",
      eventKind: HeadMarker,
      match: {markerId: One("0018")},
      condition: isTarget,
      response: spread(),
    }),
    bindMarker({
      id: "dragons-rage",
      eventKind: HeadMarker,
      match: {markerId: One("003E")},
      response: stack(),
    }),
    cast("ancient-quaga", One("89C4"), aoe()),
    cast("heavenly-heel", One("89C6"), tankBuster({})),
    bindTether({
      id: "holy-chains",
      eventKind: Tether,
      match: {id: One("0009")},
      postRun: ({event, world}: tetherContext) => {
        let partner = if world.player.matches(event.sourceId) {
          Some(event.target)
        } else if world.player.matches(event.targetId) {
          Some(event.source)
        } else {
          None
        }
        switch partner {
        | Some(partner) => {
            alerts: [authoredAlert("breakChains", ~options={values: dict{"partner": partner}})],
          }
        | None => {}
        }
      },
    }),
    bindAbility({
      id: "conviction",
      eventKind: StartsUsing,
      match: {abilityId: One("89DC"), source: "Ser Hermenost"},
      suppressMs: Fixed(5000.0),
      alert: authoredAlert("global.getTowers", ~options=info),
    }),
    bindAbility({
      id: "dragons-gaze",
      eventKind: StartsUsing,
      match: {abilityId: One("89C8"), source: boss},
      postRun: ({state}: stateContext) => {
        alerts: [authoredAlert(state.phase == 1 ? "singleGaze" : "doubleGaze")],
      },
    }),
    bindAbilitySources({
      id: "triple-thrust-collect",
      eventKind: ActionEffect,
      match: tripleThrust,
      condition: awaitingThrust,
      updateState: ({state, event}: snapshotContext) =>
        switch observeHeading(event.sourceSnapshot) {
        | None => state
        | Some(heading) =>
          let thrusts = Dict.copy(state.thrusts)
          thrusts->Dict.set(event.source, heading)
          {...state, thrusts}
        },
    }),
    bindAbilitySources({
      id: "triple-thrust",
      eventKind: ActionEffect,
      match: tripleThrust,
      condition: awaitingThrust,
      delayMs: Fixed(500.0),
      task: {policy: KeepPending},
      postRun: ({state}: snapshotContext) => {
        state: {...state, thrusts: Dict.make(), thrustResolved: true},
        alerts: resolveThrusts(state.thrusts),
      },
    }),
    bindEffect({
      id: "divine-right",
      eventKind: GainsEffect,
      match: {effectId: Many(["3B0", "3B1"])},
      postRun: ({state, event, world}: effectContext) => {
        let knight = world.actor(event.targetId).id->Null.fromOption
        if event.effectId == "3B1" {
          {state: {...state, shieldKnight: knight}}
        } else {
          {
            state: {...state, swordKnight: knight},
            alerts: [
              authoredAlert("attackKnight", ~options={...info, values: dict{"name": event.target}}),
            ],
          }
        }
      },
    }),
    bindAbilitySources({
      id: "holiest-of-holy",
      eventKind: StartsUsing,
      match: {abilityId: One("89D4"), sources: knights},
      suppressMs: Fixed(5000.0),
      response: aoe(),
    }),
    bindAbilitySources({
      id: "bladedance-targets",
      eventKind: StartsUsing,
      match: {abilityId: One("89D5"), sources: knights},
      updateState: selectDanceTarget,
    }),
    bindAbilitySources({
      id: "bladedance-warning",
      eventKind: StartsUsing,
      match: {abilityId: One("89D5"), sources: knights},
      delayMs: Fixed(500.0),
      suppressMs: Fixed(5000.0),
      postRun: ({state}: stateContext) => {
        state: {
          ...state,
          swordKnight: Null.null,
          shieldKnight: Null.null,
          swordTarget: Null.null,
          shieldTarget: Null.null,
        },
        alerts: [bladedanceAlert(state)],
      },
    }),
    bindMarker({
      id: "skyward-leap",
      eventKind: HeadMarker,
      match: {markerId: One("000E")},
      condition: ({event, world}: personalMarker) => isTarget({event, world}),
      postRun: ({state}: personalMarker) => {
        let alert =
          state.phase == 2
            ? withValues(
                authoredAlert("defamationCounted", ~options=alarm),
                dict{"count": Numeric(Int.toFloat(state.defamationCount))},
              )
            : authoredAlert("defamation", ~options=alarm)
        {state: {...state, defamationCount: state.defamationCount + 1}, alerts: [alert]}
      },
    }),
    bindTether({
      id: "spiral-pierce",
      eventKind: Tether,
      match: {id: One("0005")},
      condition: isTarget,
      suppressMs: Fixed(5000.0),
      alert: authoredAlert("pierceYou"),
    }),
    bindMarker({
      id: "hiemal-storm",
      eventKind: HeadMarker,
      match: {markerId: One("001D")},
      condition: isTarget,
      alert: authoredAlert("icePuddleYou"),
    }),
    bindMarker({
      id: "comet-puddles",
      eventKind: HeadMarker,
      match: {markerId: One("000B")},
      condition: isTarget,
      alert: authoredAlert("meteorYou"),
    }),
    bindMarker({
      id: "fury-spear",
      eventKind: HeadMarker,
      match: {markerId: One("0010")},
      postRun: furySpear,
    }),
    onCast("pure-of-soul", {abilityId: One("89F0"), source: "Ser Charibert"}, aoe()),
    bindAbility({
      id: "single-thrust",
      eventKind: ActionEffect,
      match: {abilityId: One("89B7"), source: "Ser Vellguine"},
      condition: ({state}: snapshotContext) => state.phase == 5,
      suppressMs: Fixed(1000.0),
      postRun: ({event}: snapshotContext) =>
        switch observeHeading(event.sourceSnapshot) {
        | None => {}
        | Some(direction) =>
          let other = opposite(direction)
          let (first, second) = direction < other ? (direction, other) : (other, direction)
          {
            alerts: [
              authoredAlert(
                "unsafeThrust",
                ~options={...info, values: dict{"first": first, "second": second}},
              ),
            ],
          }
        },
    }),
    bindAbility({
      id: "faith-unmoving-off-center",
      eventKind: ActionEffect,
      match: {abilityId: One("89B7"), source: "Ser Grinnaux"},
      condition: ({state}: snapshotContext) => state.phase == 4,
      delayMs: Fixed(7000.0),
      task: {policy: KeepPending},
      postRun: ({event}: snapshotContext) => {
        let {x, y} = event.sourceSnapshot
        let bearing = switch (Compass.measured(x), Compass.measured(y)) {
        | (Some(x), Some(y)) => Compass.bearingRadians({x: 0.0, y: 0.0}, {x, y})
        | _ => None
        }
        switch bearing {
        | Some(bearing) => {
            alerts: [
              authoredAlert(
                "knockbackFrom",
                ~options={values: dict{"direction": direction8(bearing)}},
              ),
            ],
          }
        | None => {}
        }
      },
    }),
  ],
})
