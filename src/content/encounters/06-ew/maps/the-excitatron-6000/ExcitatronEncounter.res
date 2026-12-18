open EncounterDefinition

type spawnEvent = {name: string}
type spawnContext = {event: spawnEvent}
type actorEvent = {sourceId: string}
type castEvent = {castTimeMs: float}
type freezeCapture = {freezingUpEndsMs: float}
type castContext = {event: castEvent, nowMs: float, capture: freezeCapture}
type effectEvent = {durationMs: float, targetId: string}
type frostLocal = {warnedUntilMs?: float}
type frozenContext = {event: effectEvent, world: targetWorld, localState: frostLocal, nowMs: float}
type frostResolution = {
  localState: frostLocal,
  alerts?: array<authoredAlert>,
  cancelTasks?: array<string>,
}
type frostCastMatch = {abilityId: abilities}
type frostGainMatch = {effectId: abilities}
type frostTask = {key: unit => string}
type frostCast = {
  match: frostCastMatch,
  instance: actorEvent => string,
  capture: castContext => freezeCapture,
  delayMs: castContext => float,
  task: frostTask,
  alert: authoredAlert,
  postRun: castContext => frostResolution,
}
type frostGain = {
  match: frostGainMatch,
  instance: actorEvent => string,
  condition: frozenContext => bool,
  guard: frozenContext => bool,
  postRun: frozenContext => frostResolution,
}
type frostEvents = {@as("StartsUsing") cast: frostCast, @as("GainsEffect") gain: frostGain}
type frostMatch = {source: string}
type frostGroup = {id: string, eventGroup: string, match: frostMatch, events: frostEvents}
type stringSchema

@module("zod") @scope("z") external stringSchema: unit => stringSchema = "string"
@send external length: (stringSchema, int) => stringSchema = "length"
@send external parse: (stringSchema, string) => string = "parse"
@val external number: float => float = "Number"
external bindFrost: frostGroup => trigger = "%identity"

let face = "Lucky Face"
let faceCast = castFrom(face)
let sphinx = "Lucky Sphinx"
let sphinxCast = castFrom(sphinx)
let frostWarningLeadMs = 2000.0
let freezingUpDurationMs = 3000.0
let frostCastTask = "cast-warning"
let info = {severity: Info}

// Actor IDs supplied to the instance scope are already canonical. Check their 32-bit width.
let frostCasterId = stringSchema()->length(8)
let frostInstance = ({sourceId}: actorEvent) => frostCasterId->parse(sourceId)

let rareSpawn = (id, npcNameId) =>
  bindCombatant({
    id,
    eventKind: AddedCombatant,
    scope: Territory,
    match: {npcNameId: One(npcNameId)},
    suppressMs: Fixed(1000.0),
    alert: authoredAlert("rareSpawn", ~options=info),
    resolve: ({event}: spawnContext) => dict{"name": event.name},
  })

let riddleOfFrost = bindFrost({
  id: "riddle-of-frost",
  eventGroup: "frost",
  match: {source: sphinx},
  events: {
    cast: {
      match: {abilityId: One("6D65")},
      instance: frostInstance,
      // Frost applies Freezing Up for three seconds on completion.
      capture: ({event, nowMs}) => {
        freezingUpEndsMs: nowMs +. event.castTimeMs +. freezingUpDurationMs,
      },
      delayMs: ({event}) => ReactionTiming.remaining(event.castTimeMs, frostWarningLeadMs),
      task: {key: () => frostCastTask},
      alert: authoredAlert(
        "moveAround",
        ~options={durationMs: frostWarningLeadMs +. freezingUpDurationMs},
      ),
      postRun: ({capture}) => {localState: {warnedUntilMs: capture.freezingUpEndsMs}},
    },
    gain: {
      match: {effectId: One("9EC")},
      instance: frostInstance,
      condition: ({event, world}) =>
        event.durationMs > 0.0 && isTarget({event: {targetId: event.targetId}, world}),
      guard: ({localState, nowMs}) => nowMs >= localState.warnedUntilMs->Option.getOr(0.0)->number,
      postRun: ({event, nowMs}) => {
        alerts: [authoredAlert("moveAround", ~options={durationMs: event.durationMs})],
        localState: {warnedUntilMs: nowMs +. event.durationMs},
        cancelTasks: [frostCastTask],
      },
    },
  },
})

let encounter = define({
  id: "ew-map-the-excitatron-6000",
  zoneId: Zone("3E8"),
  resetOn: [combatReset(Changed), actorControlReset(Many(["4000000F", "40000010"]))],
  triggers: [
    rareSpawn("rainbow-golem", "10834"),
    rareSpawn("golden-supporter", "10833"),
    bindCombatant({
      id: "exciting-mandragoras",
      eventKind: AddedCombatant,
      scope: Territory,
      match: {npcNameId: Many(["10835", "10836", "10837", "10838", "10839"])},
      suppressMs: Fixed(1000.0),
      alert: authoredAlert("mandragorasSpawn", ~options=info),
    }),
    // Distinct cast IDs identify the reversal even when the Revolutionary gain is missing.
    faceCast("face-left-safe", Many(["6D57", "6D59"]), goLeft()),
    faceCast("face-right-safe", Many(["6D55", "6D5B"]), goRight()),
    faceCast("face-in", Many(["6D5F", "6DBA"]), callout("global.getIn")),
    faceCast("face-out", Many(["6D5D", "6DBB"]), callout("global.getOut")),
    faceCast("heart-on-fire-iv", One("6D4D"), tankBuster({})),
    onCast(
      "heart-on-fire-iii",
      {abilityId: One("6D62"), source: face},
      spread(),
      ~options={condition: isTarget},
    ),
    faceCast("tempers-flare", One("6D4E"), aoe()),
    sphinxCast("icewind-twister", One("6D69"), callout("global.getIn")),
    riddleOfFrost,
    sphinxCast("icebomb-burst", One("6D67"), callout("global.getOut")),
  ],
})
