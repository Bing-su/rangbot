open EncounterDefinition
module Spheres = TtokrroneSpheres
module Tempest = TtokrroneTempest

type sandspout = {away: string, rotated: bool, blockedMiddle?: Spheres.end}
type actor = {id: option<string>, matches: string => bool}
type world = {actor: string => actor}
type cast = {
  abilityId: string,
  sourceId: string,
  targetId: string,
  time: string,
  x: option<Tempest.coordinate>,
  y: option<Tempest.coordinate>,
  heading: option<Tempest.coordinate>,
}
type castExtra = {sourceId: string, id: string, time: string, x: float, y: float, heading: float}
type context<'event> = {state: Spheres.state, event: 'event, world: world, nowMs: float}

@val @scope("Date") external parseDate: string => float = "parse"
@get_index external fractionDigits: (RegExp.Result.t, @as(1) _) => option<string> = ""

let source = "Ttokrrone"
let cast = castFrom(source)
let sandspouts = matchAbility([
  ("91C1", {away: "front", rotated: false, blockedMiddle: Spheres.Front}),
  ("91C2", {away: "rear", rotated: true, blockedMiddle: Spheres.Back}),
  ("91C3", {away: "rightFlank", rotated: true}),
  ("91C4", {away: "leftFlank", rotated: true}),
])
let dustdevils = matchAbility([
  ("91C9", "rotatingFront"),
  ("91C5", "rotatingFront"),
  ("91CA", "rotatingRear"),
  ("91C6", "rotatingRear"),
])
let sandburstDelay = matchAbility([("994D", 2000.0), ("994E", 0.0)])
let tempest = (range, ~flank=?, ()): Tempest.cast => {range, ?flank}
let tempests = matchAbility([
  ("91D3", tempest(Out, ())),
  ("91D4", tempest(In, ())),
  ("91D5", tempest(In, ~flank=Right, ())),
  ("91D6", tempest(In, ~flank=Left, ())),
])

let logClock = time => {
  if time->String.startsWith("[") {
    time->String.slice(~start=1, ~end=-1)
  } else {
    let fraction = RegExp.exec(/\.(\d+)/, time)->Option.flatMap(fractionDigits)->Option.getOr("")
    time->String.slice(~start=11, ~end=19) ++
    "." ++
    fraction->String.padEnd(3, "0")->String.slice(~start=0, ~end=3)
  }
}

let sameCastTime = (first, second) =>
  if !(first->String.startsWith("[")) && !(second->String.startsWith("[")) {
    parseDate(first) == parseDate(second)
  } else {
    // Native extensions use the same host-local clock as ACT, with millisecond precision.
    logClock(first) == logClock(second)
  }

let identify = (event: rootEvent) =>
  switch (event.kind, event.abilityId) {
  | ("StartsUsing", Some(id)) if sandburstDelay.get(id)->Option.isSome => None
  | ("StartsUsing", _) => event.sourceId
  | _ => None
  }

let sandspoutWarning = ({state, event}: context<cast>): decision<Spheres.state> =>
  switch sandspouts.get(event.abilityId) {
  | None => {}
  | Some(cast) =>
    let fallback = authoredAlert(
      "sandspout",
      ~options={severity: Info, durationMs: 6000.0, values: dict{"away": cast.away}},
    )
    let rotated = cast.rotated
    switch state.patterns->Array.get(state.nextPattern) {
    | None => {state: {...state, rotated}, alerts: [fallback]}
    | Some(pattern) =>
      let next = {...state, nextPattern: state.nextPattern + 1, rotated}
      let spot =
        Spheres.safeSpots(pattern)->Array.find(spot =>
          spot.flank != Spheres.Middle || Some(spot.end) != cast.blockedMiddle
        )
      switch spot {
      | None => {state: next, diagnostic: InsufficientEvidence, alerts: [fallback]}
      | Some(spot) =>
        let key = spot.flank == Spheres.Middle ? "sandspoutEnd" : "sandspoutCorner"
        let values = dict{"end": Spheres.endName(spot.end), "flank": Spheres.flankName(spot.flank)}
        {state: next, alerts: [authoredAlert(key, ~options={durationMs: 6000.0, values})]}
      }
    }
  }

let recordTempestExtra = ({state, event, nowMs}: context<castExtra>) => {
  let {sourceId, id, time, x, y, heading} = event
  let extra: Spheres.tempestExtra = {sourceId, id, time, x, y, heading, receivedAtMs: nowMs}
  {...state, tempestExtra: Null.make(extra)}
}

let recoverPose = (state: Spheres.state, event: cast, world, nowMs) =>
  switch state.tempestExtra->Null.toOption {
  | Some(extra)
    if extra.id == event.abilityId &&
    nowMs -. extra.receivedAtMs <= 1000.0 &&
    sameCastTime(extra.time, event.time) =>
    let caster = world.actor(event.sourceId)
    let selfCast = caster.matches(event.targetId) || Option.isNone(world.actor(event.targetId).id)
    selfCast && caster.matches(extra.sourceId) ? Tempest.extraPose(extra) : None
  | _ => None
  }

let tempestWarning = ({state, event, world, nowMs}: context<cast>): decision<Spheres.state> =>
  switch tempests.get(event.abilityId) {
  | None => {}
  | Some(cast) =>
    let pattern = state.patterns->Array.get(state.nextPattern)->Option.getOr(Spheres.Unknown)
    let pose = switch Tempest.castPose({x: event.x, y: event.y, heading: event.heading}) {
    | Some(_) as pose => pose
    | None => recoverPose(state, event, world, nowMs)
    }
    {
      state: {...state, nextPattern: state.nextPattern + 1, tempestExtra: Null.null},
      alerts: [Tempest.tempestWarning(cast, Spheres.safeSpots(pattern), pose, state.rotated)],
    }
  }

let encounter = HuntCasts.encounter(
  ~id="dt-hunt-ttokrrone",
  ~zones=Zone("4A6"),
  ~rootActor=identify,
  ~initialState=Spheres.initialState,
  [
    bindAbility({
      id: "sandspout",
      eventKind: StartsUsing,
      match: {abilityId: Many(sandspouts.keys), source},
      postRun: sandspoutWarning,
    }),
    bindCastExtra({
      id: "desert-tempest-extra",
      eventKind: StartsUsingExtra,
      match: {id: Many(tempests.keys)},
      updateState: recordTempestExtra,
    }),
    bindAbility({
      id: "desert-tempest",
      eventKind: StartsUsing,
      match: {abilityId: Many(tempests.keys), source},
      postRun: tempestWarning,
    }),
    bindAbility({
      id: "touchdown",
      eventKind: StartsUsing,
      match: {abilityId: One("91DB"), source},
      response: aoe(),
      updateState: _ => Spheres.initialState(),
    }),
    bindAbility({
      id: "dustdevil",
      eventKind: StartsUsing,
      match: {abilityId: Many(dustdevils.keys), source},
      suppressMs: Fixed(1000.0),
      postRun: ({event}: context<cast>) => {
        let key = dustdevils.require(event.abilityId)
        {
          alerts: [
            authoredAlert("stayOutsideHitbox", ~options={durationMs: 16000.0}),
            silentAlert(key, {severity: Info, durationMs: 16000.0}),
          ],
        }
      },
    }),
    cast(
      "landswallow",
      One("96F2"),
      callout("dash", ~options={severity: Info, durationMs: 15000.0}),
    ),
    onCast(
      "sandburst",
      {abilityId: Many(sandburstDelay.keys), source: "Sand Sphere"},
      callout("avoidSpheres", ~options={severity: Info, durationMs: 5000.0}),
      ~delayMs=Computed(({event}: context<cast>) => sandburstDelay.require(event.abilityId)),
      ~suppressMs=1000.0,
    ),
    bindCastExtra({
      id: "summoning-sands",
      eventKind: StartsUsingExtra,
      match: {id: One("96F7")},
      updateState: ({state, event, nowMs}: context<castExtra>) =>
        Spheres.observeSphere(state, event.x, event.y, nowMs),
    }),
  ],
)
