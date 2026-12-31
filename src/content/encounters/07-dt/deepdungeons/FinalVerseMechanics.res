open EncounterDefinition

let grief = "Eminent Grief"
let eater = "Devoured Eater"
let bosses = Many([grief, eater])

type effect = {effect: string, target: string}
type effectContext = {event: effect}
let vengeanceTriggers = [
  bindEffectTargets({
    id: "boss-hp-difference",
    eventKind: GainsEffect,
    match: {effectId: Many(["9F6", "105F"]), targets: bosses},
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("bossHpDifference", ~options=alarm),
  }),
  bindEffect({
    id: "petrification-hysteria",
    eventKind: GainsEffect,
    match: {effectId: Many(["01", "128"])},
    postRun: ({event}: effectContext) => {
      let values = dict{"effect": event.effect, "target": event.target}
      {alerts: [authoredAlert("failedVengeance", ~options={severity: Info, values})]}
    },
  }),
  bindEffect({
    id: "refresh-vengeance",
    eventKind: GainsEffect,
    match: {effectId: Many(["11CF", "11D0"])},
    condition: isEffectTarget,
    task: {key: _ => "vengeance", policy: ReplacePending},
    delayMs: beforeExpiry(10000.0),
    alert: authoredAlert("refreshVengeance", ~options=info),
  }),
]

type combo = {blade: Null.t<string>, followup: Null.t<string>}
let emptyCombo = {blade: Null.null, followup: Null.null}

type comboCasts = {sides: string, middle: string}
type followupCasts = {ball: string, chains: string}
type comboOpening = {blade: comboCasts, followup: followupCasts}
type comboIds = {blade: string, followup: string, move: string}
type comboDefinition = {
  durationMs: float,
  triggerIds: comboIds,
  bladeFirst: comboOpening,
  followupFirst: comboOpening,
  bladeFinisher: string,
}
type comboState<'state> = {read: 'state => combo, update: ('state, combo) => 'state}
type action = {abilityId: string}
type actionContext<'state> = {event: action, state: 'state}

let comboAlerts = (combo: combo, bladeLeads, durationMs) =>
  switch (combo.blade->Null.toOption, combo.followup->Null.toOption) {
  | (Some(blade), Some(followup)) =>
    let (first, second) = bladeLeads ? (blade, followup) : (followup, blade)
    [authoredAlert("combo", ~options={durationMs, values: dict{"first": first, "second": second}})]
  | _ => []
  }

let comboTriggers = (definition, stateAccess: comboState<'state>) => {
  let {bladeFirst, followupFirst, bladeFinisher, triggerIds, durationMs} = definition
  let bladeCasts = [
    bladeFirst.blade.sides,
    bladeFirst.blade.middle,
    followupFirst.blade.sides,
    followupFirst.blade.middle,
  ]
  let ballCasts = [followupFirst.followup.ball, bladeFirst.followup.ball]

  [
    bindAbility({
      id: triggerIds.blade,
      eventKind: StartsUsing,
      match: {abilityId: Many(bladeCasts), source: eater},
      postRun: ({event, state}: actionContext<'state>) => {
        let id = event.abilityId
        let sides = id == bladeFirst.blade.sides || id == followupFirst.blade.sides
        let bladeLeads = id == bladeFirst.blade.sides || id == bladeFirst.blade.middle
        let current = stateAccess.read(state)
        let combo = {...current, blade: Null.make(sides ? "sides" : "middle")}
        {
          state: stateAccess.update(state, combo),
          alerts: comboAlerts(combo, bladeLeads, durationMs),
        }
      },
    }),
    bindAbility({
      id: triggerIds.followup,
      eventKind: StartsUsing,
      match: {
        abilityId: Many(
          ballCasts->Array.concat([followupFirst.followup.chains, bladeFirst.followup.chains]),
        ),
        source: grief,
      },
      postRun: ({event, state}: actionContext<'state>) => {
        let id = event.abilityId
        let followup = ballCasts->Array.includes(id) ? "ball" : "chains"
        let bladeLeads = id == bladeFirst.followup.ball || id == bladeFirst.followup.chains
        let current = stateAccess.read(state)
        let combo = {...current, followup: Null.make(followup)}
        {
          state: stateAccess.update(state, combo),
          alerts: comboAlerts(combo, bladeLeads, durationMs),
        }
      },
    }),
    onActionExecution(
      triggerIds.move,
      {abilityId: Many(ballCasts), source: grief},
      callout("global.move"),
    ),
    bindExecutionSources({
      id: "combo-cleanup",
      eventKind: ActionExecution,
      match: {
        abilityId: Many([bladeFinisher, bladeFirst.followup.ball, bladeFirst.followup.chains]),
        sources: bosses,
      },
      suppressMs: Fixed(1000.0),
      updateState: ({state}: actionContext<'state>) => stateAccess.update(state, emptyCombo),
    }),
  ]
}

type mode = | @as("abyssal") Abyssal | @as("scourging") Scourging
type side = West | East
type coordinate = CompassGeometry.logCoordinate
type exaflare = {x: coordinate, y: coordinate}
type wallDodge = {clockwise: bool, safe: int}
let center: CompassGeometry.point = {x: -600.0, y: -300.0}
let wallDirections = ["N", "NNE", "ENE", "E", "ESE", "SSE", "S", "SSW", "WSW", "W", "WNW", "NNW"]

let wrapWallSector = index => mod(index + 12, 12)
let wallSector = bearing => mod(Float.toInt(Math.round(bearing *. 6.0 /. Math.Constants.pi)), 12)
let direction = index => wallDirections->Array.get(index)->Option.getOr("Unknown")

let wallDodge = (first, next) =>
  switch wrapWallSector(next - first) {
  | 1 => Some({clockwise: true, safe: wrapWallSector(first - 1)})
  | 11 => Some({clockwise: false, safe: wrapWallSector(first + 1)})
  | _ => None
  }

let newExaflarePoint = (positions: array<CompassGeometry.point>, event: exaflare): option<
  CompassGeometry.point,
> =>
  switch (event.x, event.y) {
  | (CompassGeometry.Measured(x), CompassGeometry.Measured(y)) if x != 0.0 && y != 0.0 =>
    positions->Array.some(point => point.x == x && point.y == y) ? None : Some({x, y})
  | _ => None
  }

let exaflareSide = (positions: array<CompassGeometry.point>, mode) => {
  let (westEdge, eastEdge, needed) = switch mode {
  | Abyssal => (-615.0, -585.0, 1)
  | Scourging => (-603.0, -597.0, 3)
  }
  let reachesWest = positions->Array.filter(point => point.x < westEdge)->Array.length >= needed
  let reachesEast = positions->Array.filter(point => point.x > eastEdge)->Array.length >= needed
  reachesWest == reachesEast ? None : Some(reachesWest ? West : East)
}

// Only a completed side survives the collection window. A contradictory set closes it too.
type origins = Unavailable | Collecting(array<CompassGeometry.point>) | Resolved(side)
let observeOrigin = (origins, mode, event) =>
  switch origins {
  | Unavailable | Resolved(_) => None
  | Collecting(points) =>
    newExaflarePoint(points, event)->Option.map(point => {
      let points = points->Array.concat([point])
      let needed = mode == Abyssal ? 4 : 6
      if points->Array.length < needed {
        Collecting(points)
      } else {
        exaflareSide(points, mode)->Option.mapOr(Unavailable, side => Resolved(side))
      }
    })
  }
