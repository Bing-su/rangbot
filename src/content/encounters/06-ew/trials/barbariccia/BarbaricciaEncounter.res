open EncounterDefinition

type state = {flareOnPlayerUntilMs: float}
type flareEvent = {targetId: string, castTimeMs: float}
type flareContext = {event: flareEvent, nowMs: float, world: targetWorld}
type trampleContext = {nowMs: float, state: state}

let source = "Barbariccia"
let cast = castFrom(source)
let trampleDelayMs = 500.0

let cue = (id, events, message) =>
  bindTimelineCue({
    id,
    beforeMs: 5000.0,
    eventId: Many(events),
    alert: authoredAlert(message, ~options={severity: Info}),
  })

let encounter = define({
  id: "ew-trial-barbariccia",
  zoneId: Zone("42F"),
  initialState: () => {flareOnPlayerUntilMs: 0.0},
  triggers: [
    cue(
      "knuckle-drum",
      [
        "fight/curling-iron/knuckle-drum-before-trample",
        "fight/rotation/knuckle-drum-opening",
        "fight/rotation/knuckle-drum-after-touchdown",
        "fight/rotation/knuckle-drum-after-fetters",
        "fight/rotation/knuckle-drum-after-tornado-chain",
        "fight/rotation/knuckle-drum-before-second-trample",
        "fight/rotation/knuckle-drum-second",
        "fight/rotation/knuckle-drum-second-touchdown",
        "fight/rotation/knuckle-drum-second-fetters",
        "fight/rotation/knuckle-drum-second-tornado-chain",
        "fight/rotation/knuckle-drum-before-repeat",
      ],
      "global.bigAoe",
    ),
    cue(
      "blow-away",
      ["fight/rotation/blow-away-first", "fight/rotation/blow-away-second"],
      "getTogether",
    ),
    cast("void-aero-iv", One("75B6"), aoe()),
    cast("savage-barbery-donut", One("75BA"), callout("global.getIn")),
    cast("savage-barbery-line", One("75C0"), callout("outAndAway")),
    cast("hair-raid-wall", One("75C2"), callout("wall")),
    cast("void-aero-iii", One("75B7"), sharedTankBuster()),
    onHeadMarker("deadly-twist", One("003E"), stack()),
    onHeadMarker("hair-spray", One("0175"), spread(), ~condition=isTarget),
    onActionEffect(
      "brutal-rush",
      {abilityId: One("75C6"), source},
      moveAway(),
      ~condition=isTarget,
    ),
    onHeadMarker("boulder", One("0160"), callout("away"), ~condition=isTarget),
    onCast(
      "boulder-break",
      {abilityId: One("73CF"), source},
      callout("tankbusters", ~options={severity: Info}),
      ~suppressMs=1000.0,
    ),
    bindAbility({
      id: "bold-boulder",
      eventKind: StartsUsing,
      match: {abilityId: One("75D6"), source},
      postRun: ({event, nowMs, world}: flareContext) => {
        let flareOnPlayer = isTarget({event: {targetId: event.targetId}, world})
        let flareOnPlayerUntilMs = flareOnPlayer ? nowMs +. event.castTimeMs : 0.0
        {
          state: {flareOnPlayerUntilMs: flareOnPlayerUntilMs},
          alerts: flareOnPlayer ? [authoredAlert("flareOnYou", ~options={severity: Info})] : [],
        }
      },
    }),
    bindMarker({
      id: "trample",
      eventKind: HeadMarker,
      match: {markerId: One("0064")},
      delayMs: Fixed(trampleDelayMs),
      // Judge pairing at receipt even if Flare ends before the warning runs.
      guard: ({nowMs, state}: trampleContext) =>
        nowMs -. trampleDelayMs >= state.flareOnPlayerUntilMs,
      response: stack(),
    }),
    onCast(
      "touchdown",
      {abilityId: One("746D"), source},
      knockback(),
      ~delayMs=beforeCastEnds(5000.0),
    ),
    onCast(
      "impact",
      {abilityId: One("75D8"), source},
      knockback(~options={severity: Info}, ()),
      ~delayMs=beforeCastEnds(5000.0),
    ),
  ],
})
