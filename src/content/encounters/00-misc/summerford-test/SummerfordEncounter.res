open EncounterDefinition
module Query = PositionQueryFields

type shared = {pokeCount: int}
type world = WorldState.queries
type event = {text: string}
type context = {state: shared, event: event, world: world, query: option<Query.outcome>}
type count = {count: int}

type logKind = | @as("gameLog") GameLog
type logMode = | @as("suffix") Suffix
type logText = {logText: string, mode?: logMode}
type logMatch = {code: string, text: logText}
type trainingLog = {
  ...positionRule<logKind, logMatch, context, shared, decision<shared>, unit>,
}
external log: trainingLog => trigger = "%identity"

type countedLog = {
  id: string,
  eventKind: logKind,
  match: logMatch,
  resolve: context => count,
  updateState: context => shared,
  alert: authoredAlert,
}
external counter: countedLog => trigger = "%identity"

@module("./en.toml?raw") external english: string = "default"
@module("./ko.toml?raw") external korean: string = "default"

// Distance queries use literal names supplied by the encounter catalog.
let watchNames =
  [english, korean]
  ->Array.flatMap(source => {
    let catalog = ContentCatalog.read(source)
    let targetName = ContentRuntime.term(catalog, "dummyTarget")
    TimelineTranslations.resolveLogText([catalog.logText])("watchDummy")->Array.map(echo => (
      echo,
      targetName,
    ))
  })
  ->Map.fromArray

open Instruction

let command = key => {code: "0038", text: {logText: key}}
let gesture = key => {code: "001D", text: {logText: key, mode: Suffix}}
let cue = (id, eventId, alert) => bindTimelineCue({id, eventId: One(eventId), alert})
let beforeCue = (id, eventId, beforeMs, alert) =>
  bindTimelineCue({id, eventId: One(eventId), beforeMs, alert})

let roleMessage = (world: world): presentation => {
  let (job, role) = switch world.player.job(None) {
  | Available({observation, definition}) =>
    let id = Int.toFloat(observation.job)
    let job = CatalogRules.hasJobLabel(id) ? Numeric(id) : Text("unknown")
    let role = definition->Option.flatMap(ActorView.roleName)->Option.getOr("unknown")
    (job, role)
  | Unobserved(_) | Stale(_) => (Text("unknown"), "unknown")
  }
  {messageKey: "playerRole", values: dict{"job": job, "role": Text(role)}}
}

let encounter = define({
  id: "summerford",
  zoneId: Zone("86"),
  initialState: () => {pokeCount: 0},
  triggers: [
    log({
      id: "speech-showcase",
      eventKind: GameLog,
      match: command("showSpeech"),
      // Two independent announcements exercise cancellation through the shared session.
      postRun: _ => {
        alerts: [
          explicitAlert({messageKey: "stackSpeech", speechKey: "stackSpeech", durationMs: 8000.0}),
          explicitAlert({
            messageKey: "spreadSpeech",
            speechKey: "spreadSpeech",
            durationMs: 8000.0,
          }),
        ],
      },
    }),
    log({
      id: "overlay-showcase",
      eventKind: GameLog,
      match: command("showOverlay"),
      postRun: _ => {
        alerts: [
          explicitAlert({
            messageKey: "trainingReady",
            severity: Info,
            icon: "status.info",
            durationMs: 8000.0,
          }),
          explicitAlert({
            messageKey: "dangerInstruction",
            severity: Alarm,
            icon: "status.warning",
            durationMs: 6000.0,
          }),
          explicitAlert({
            messageKey: "gatherAtCenter",
            severity: Alert,
            icon: "mechanic.stack",
            durationMs: 10000.0,
            instruction: Diagrams.grid3x3({column: 1, row: 1, north: Top}),
          }),
        ],
      },
    }),
    log({
      id: "grid-diagram",
      eventKind: GameLog,
      match: command("showGridDiagram"),
      alert: explicitAlert({
        messageKey: "gridDiagram",
        severity: Alert,
        instruction: Diagrams.grid3x3({column: 2, row: 2, north: Right}),
      }),
    }),
    log({
      id: "sector-diagram",
      eventKind: GameLog,
      match: command("showSectorDiagram"),
      alert: explicitAlert({
        messageKey: "sectorDiagram",
        severity: Alert,
        instruction: Diagrams.arena(
          Top,
          [
            Sector({
              center: {x: 0.5, y: 0.55},
              startDegrees: 315.0,
              endDegrees: 45.0,
              radius: 0.4,
              role: Danger,
            }),
            Marker({position: {x: 0.5, y: 0.8}, radius: 0.1, role: Safe}),
          ],
        ),
      }),
    }),
    log({
      id: "path-diagram",
      eventKind: GameLog,
      match: command("showPathDiagram"),
      alert: explicitAlert({
        messageKey: "pathDiagram",
        severity: Alert,
        instruction: Diagrams.screen([
          Marker({position: {x: 0.5, y: 0.5}, radius: 0.17, role: Danger}),
          Path({
            points: [{x: 0.24, y: 0.78}, {x: 0.76, y: 0.78}, {x: 0.76, y: 0.36}],
            role: Safe,
            width: 0.035,
          }),
          Marker({position: {x: 0.76, y: 0.24}, radius: 0.1, label: "A", role: Safe}),
        ]),
      }),
    }),
    log({
      id: "silence-probe",
      eventKind: GameLog,
      match: command("showSilence"),
      postRun: ({world}) => {
        let key = switch world.player.job(None) {
        | Available({definition: Some(_)}) =>
          world.player.hasCapability("silence", None) ? "silenceAvailable" : "silenceUnavailable"
        | _ => "silenceUnknown"
        }
        {alerts: [explicitAlert({messageKey: key})]}
      },
    }),
    counter({
      id: "poke-counter",
      eventKind: GameLog,
      match: gesture("pokeDummy"),
      updateState: ({state}) => {pokeCount: state.pokeCount + 1},
      resolve: ({state}) => {count: state.pokeCount},
      alert: explicitAlert({messageKey: "pokeDummy", severity: Info}),
    }),
    log({
      id: "laugh-warning",
      eventKind: GameLog,
      match: gesture("laughDummy"),
      suppressMs: Fixed(5000.0),
      alert: explicitAlert({messageKey: "laughDummy", severity: Alarm, speechKey: "laughDummy"}),
    }),
    log({
      id: "watch-dummy",
      eventKind: GameLog,
      match: command("watchDummy"),
      delayMs: Fixed(1000.0),
      task: {key: _ => "dummy-distance"},
      request: ({event}) =>
        watchNames
        ->Map.get(event.text)
        ->Option.map(targetName => Query.named({targetName, maxAgeMs: 1000.0, timeoutMs: 1000.0})),
      watch: {
        intervalMs: 1000.0,
        timeoutMs: 9000.0,
        until: ({query}) =>
          query->Option.mapOr(false, result =>
            switch result {
            | Query.Distance({distance}) => distance < 5.0
            | _ => false
            }
          ),
        onExpire: _ => {alerts: [explicitAlert({messageKey: "dummyWatchExpired", severity: Info})]},
      },
      alert: explicitAlert({messageKey: "dummyNearby", severity: Info}),
    }),
    log({
      id: "sample-player-hp",
      eventKind: GameLog,
      match: command("samplePlayerHp"),
      request: ({world}) =>
        world.primaryPlayer()->Option.map(player =>
          Query.actors({
            actorIds: [player.id],
            maxAgeMs: 1000.0,
            timeoutMs: 1000.0,
            required: [Health],
          })
        ),
      // Unsupported profiles expire without inventing HP.
      postRun: ({query}) => {
        let health =
          query
          ->Query.positions
          ->Option.flatMap(positions => positions->Array.get(0))
          ->Option.flatMap(sample => sample.health)
        let alert = switch health {
        | Some(values) =>
          explicitAlert({
            messageKey: "playerHp",
            values: dict{"current": Numeric(values.current), "maximum": Numeric(values.maximum)},
          })
        | None => explicitAlert({messageKey: "playerHpUnavailable"})
        }
        {alerts: [alert]}
      },
    }),
    cue(
      "player-role",
      "opening/main/reaction/roleProbe/playerRole",
      dynamicAlert({
        messageKey: "playerRole",
        resolve: roleMessage,
      }),
    ),
    cue(
      "audio-probe",
      "opening/main/reaction/audio/audioReady",
      explicitAlert({
        display: false,
        messageKey: "audioReady",
        sound: "powerUp",
        speechKey: "audioReady",
      }),
    ),
    cue(
      "spread-probe",
      "opening/main/reaction/spread/spreadInstruction",
      explicitAlert({
        messageKey: "spreadInstruction",
        speechKey: "spreadSpeech",
        severity: Alert,
      }),
    ),
    beforeCue(
      "stack-warning",
      "centerGather",
      2000.0,
      explicitAlert({
        messageKey: "gatherAtCenter",
        speechKey: "stackSpeech",
        severity: Info,
        icon: "mechanic.stack",
      }),
    ),
    beforeCue(
      "castbar-speech",
      "trainingCast",
      1000.0,
      explicitAlert({
        display: false,
        messageKey: "castWarning",
        speechKey: "castWarning",
        severity: Alert,
      }),
    ),
    beforeCue(
      "raidwide-warning",
      "trainingRaidwide",
      4000.0,
      explicitAlert({
        messageKey: "raidwideWarning",
        severity: Alert,
        icon: "status.warning",
      }),
    ),
    beforeCue(
      "hidden-alarm",
      "audioCheckpoint",
      3000.0,
      explicitAlert({
        display: false,
        messageKey: "audioCheckpoint",
        speechKey: "audioCheckpoint",
        severity: Alarm,
      }),
    ),
    cue(
      "spread-practice",
      "spreadPractice",
      explicitAlert({
        messageKey: "spreadInstruction",
        speechKey: "spreadSpeech",
        icon: "mechanic.spread",
      }),
    ),
    // The 28-second cue expires before playback stops at 30 seconds.
    cue(
      "training-complete",
      "trainingComplete",
      explicitAlert({
        messageKey: "trainingComplete",
        speechKey: "trainingComplete",
        sound: "powerUp",
        severity: Info,
        durationMs: 2000.0,
      }),
    ),
  ],
})
