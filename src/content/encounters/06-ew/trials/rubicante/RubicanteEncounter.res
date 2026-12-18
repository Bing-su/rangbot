open EncounterDefinition

type line = {direction: string, offset: float}
type purgationCast = {abilityId: string, impactDeadlineMs: float}
type state = {
  line: Null.t<line>,
  ringOffset: Null.t<float>,
  purgationCast: Null.t<purgationCast>,
  dualfireOnPlayer: bool,
}
type mapEvent = {location: string, flags: string}
type mapContext = {event: mapEvent, state: state}
type castEvent = {abilityId: string, castTimeMs: float}
type castContext = {event: castEvent, state: state, nowMs: float}
type impactEvent = {abilityId: string}
type impactContext = {event: impactEvent, state: state, nowMs: float}
type player = {isRole: string => bool}
type world = {player: player}
type dualfireContext = {world: world, state: state}
type markerContext = {event: targetEvent, world: targetWorld, state: state}

let source = "Rubicante"
let cast = castFrom(source)
let purgation: castMatch = {abilityId: Many(["7CC4", "80E8"]), source}
let impactAllowanceMs = 2500.0
let lineDirection = matchLocations([
  ("05", "N"),
  ("06", "NE"),
  ("07", "E"),
  ("08", "SE"),
  ("09", "S"),
  ("0A", "SW"),
  ("0B", "W"),
  ("0C", "NW"),
])
let lineOffsets = matchFlags([("00010004", 0.0), ("00020004", 1.0), ("00080004", -1.0)])
let ringOffsets = matchFlags([("00020001", -1.0), ("00200010", 1.0)])

let encounter = define({
  id: "ew-trial-rubicante",
  zoneId: Zone("447"),
  initialState: () => {
    line: Null.null,
    ringOffset: Null.null,
    purgationCast: Null.null,
    dualfireOnPlayer: false,
  },
  triggers: [
    cast("inferno-raidwide", One("7CEA"), aoe()),
    bindMapEffect({
      id: "purgation-line",
      eventKind: MapEffect,
      match: {flags: Many(lineOffsets.keys), location: Many(lineDirection.keys)},
      updateState: ({event, state}: mapContext) =>
        switch (lineDirection.get(event.location), lineOffsets.get(event.flags)) {
        | (Some(direction), Some(offset)) => {...state, line: Null.make({direction, offset})}
        | _ => state
        },
    }),
    bindMapEffect({
      id: "purgation-rotation",
      eventKind: MapEffect,
      match: {flags: Many(ringOffsets.keys), location: One("02")},
      updateState: ({event, state}: mapContext) => {
        ...state,
        ringOffset: ringOffsets.get(event.flags)->Null.fromOption,
      },
    }),
    bindAbility({
      id: "ordeal-of-purgation",
      eventKind: StartsUsing,
      match: purgation,
      updateState: ({event, state, nowMs}: castContext) => {
        let impactDeadlineMs = nowMs +. event.castTimeMs +. impactAllowanceMs
        {...state, purgationCast: Null.make({abilityId: event.abilityId, impactDeadlineMs})}
      },
      delayMs: Fixed(200.0),
      postRun: ({event, state}: castContext) => {
        let direction = switch state.line->Null.toOption {
        | None => "unknown"
        | Some(line) =>
          // The later cast rotates against the middle ring arrows instead of using the line flag.
          let offset =
            event.abilityId == "80E8" ? state.ringOffset->Null.toOption : Some(line.offset)
          offset->Option.mapOr("unknown", offset => CompassGeometry.rotate8(line.direction, offset))
        }
        {
          state: {...state, line: Null.null, ringOffset: Null.null},
          alerts: [
            authoredAlert(
              "avoidCone",
              ~options={durationMs: 8000.0, values: dict{"direction": direction}},
            ),
          ],
        }
      },
    }),
    bindExecution({
      id: "ordeal-impact",
      eventKind: ActionExecution,
      match: purgation,
      updateState: ({event, state, nowMs}: impactContext) => {
        let observedCast =
          state.purgationCast
          ->Null.toOption
          ->Option.mapOr(false, cast =>
            cast.abilityId == event.abilityId && nowMs < cast.impactDeadlineMs
          )
        // The scheduled warning consumes evidence for a paired cast.
        {
          ...state,
          line: observedCast ? state.line : Null.null,
          ringOffset: observedCast ? state.ringOffset : Null.null,
          purgationCast: Null.null,
        }
      },
    }),
    cast("shattering-heat", One("7CEB"), tankBuster({})),
    bindAbility({
      id: "blazing-rapture",
      eventKind: StartsUsing,
      match: {abilityId: One("7CD2"), source},
      delayMs: Fixed(5000.0),
      response: bigAoe(),
    }),
    onCast(
      "inferno-spread",
      {abilityId: One("7CDA"), source},
      spread(),
      ~options={condition: isTarget},
    ),
    bindAbility({
      id: "flamerake",
      eventKind: StartsUsing,
      match: {abilityId: One("7CDD"), source},
      delayMs: Fixed(3000.0),
      alert: authoredAlert("flamerake"),
    }),
    onActionEffect(
      "soulscald",
      {abilityId: One("7CE8"), source: "Rubicante Mirage"},
      moveAway(~options={severity: Alert}, ()),
      ~suppressMs=500.0,
    ),
    bindMarker({
      id: "dualfire-marker",
      eventKind: HeadMarker,
      match: {markerId: One("00E6")},
      condition: ({event, world}: markerContext) => isTarget({event, world}),
      updateState: ({state}: markerContext) => {...state, dualfireOnPlayer: true},
      alert: authoredAlert("global.tankCleaveOnYou"),
    }),
    bindAbility({
      id: "dualfire",
      eventKind: StartsUsing,
      match: {abilityId: One("7D95"), source},
      delayMs: Fixed(500.0),
      postRun: ({world, state}: dualfireContext) => {
        let alerts = if state.dualfireOnPlayer {
          []
        } else {
          let message = world.player.isRole("healer")
            ? "global.tankCleave"
            : "global.avoidTankCleave"
          [authoredAlert(message, ~options={severity: Info})]
        }
        {state: {...state, dualfireOnPlayer: false}, alerts}
      },
    }),
    cast("sweeping-immolation", One("7CE3"), callout("stackBehind", ~options={severity: Info})),
  ],
})
