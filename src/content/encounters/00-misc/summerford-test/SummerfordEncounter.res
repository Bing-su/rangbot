open EncounterDefinition
module Query = PositionQueryFields

type shared = {pokeCount: int}
type health = {current: float, maximum: float}
type healthSample = {health: option<health>}
type jobDefinition = {combatRole: option<string>}
type jobObservation = {job: option<int>}
type jobEvidence = {
  kind: string,
  definition: option<jobDefinition>,
  observation: option<jobObservation>,
}
type capabilities = {hasCapability: string => bool, job: unit => jobEvidence}
type primary = {id: string}
type world = {primaryPlayer: unit => option<primary>, player: capabilities}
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

@get external distance: Query.outcome => float = "distance"
external healthSample: Query.sample => healthSample = "%identity"
type namedRequest = {targetName: string, maxAgeMs: float, timeoutMs: float}
external byName: namedRequest => Query.request = "%identity"

open Instruction

type message = {messageKey: string}
type spoken = {...message, speechKey: string, durationMs: float}
type styled = {...message, severity: severity}
type icon = {...styled, icon: string, durationMs?: float, speechKey?: string}
type notated = {...styled, instruction: Instruction.scene}
type scene = {...notated, icon: string, durationMs: float}
type hiddenSound = {...message, display: bool, sound: string, speechKey: string}
type sound = {...spoken, severity: severity, sound: string}
type hiddenSpeech = {...styled, display: bool, speechKey: string}
type speech = {...styled, speechKey: string}
type spokenIcon = {...message, speechKey: string, icon: string}
type jobValues = {job: messageValue, role: string}
type jobMessage = {...message, values: jobValues}
type healthMessage = {...message, values: health}
type dynamicRole = {...message, resolve: world => jobMessage}

external message: message => authoredAlert = "%identity"
external spoken: spoken => authoredAlert = "%identity"
external styled: styled => authoredAlert = "%identity"
external icon: icon => authoredAlert = "%identity"
external notated: notated => authoredAlert = "%identity"
external scene: scene => authoredAlert = "%identity"
external hiddenSound: hiddenSound => authoredAlert = "%identity"
external sound: sound => authoredAlert = "%identity"
external hiddenSpeech: hiddenSpeech => authoredAlert = "%identity"
external speech: speech => authoredAlert = "%identity"
external spokenIcon: spokenIcon => authoredAlert = "%identity"
external healthMessage: healthMessage => authoredAlert = "%identity"
external dynamicRole: dynamicRole => authoredAlert = "%identity"
@module("#src/engine/ContentRuntime.res.js") @scope("content")
external hasJobLabel: int => bool = "hasJobLabel"

let command = key => {code: "0038", text: {logText: key}}
let gesture = key => {code: "001D", text: {logText: key, mode: Suffix}}
let cue = (id, eventId, alert) =>
  bindTimelineCue({id, on: {kind: TimelineCue, eventId: One(eventId)}, alert})
let beforeCue = (id, eventId, beforeMs, alert) =>
  bindTimelineCue({id, on: {kind: TimelineCue, eventId: One(eventId), beforeMs}, alert})

let roleMessage = (world: world): jobMessage => {
  let sample = world.player.job()
  let (job, role) = if sample.kind == "available" {
    let job =
      sample.observation->Option.flatMap(observation => observation.job)->Option.filter(hasJobLabel)
    let role = sample.definition->Option.flatMap(definition => definition.combatRole)
    (
      job->Option.mapOr(Text("unknown"), id => Numeric(Int.toFloat(id))),
      role->Option.getOr("unknown"),
    )
  } else {
    (Text("unknown"), "unknown")
  }
  {messageKey: "playerRole", values: {job, role}}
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
          spoken({messageKey: "stackSpeech", speechKey: "stackSpeech", durationMs: 8000.0}),
          spoken({messageKey: "spreadSpeech", speechKey: "spreadSpeech", durationMs: 8000.0}),
        ],
      },
    }),
    log({
      id: "overlay-showcase",
      eventKind: GameLog,
      match: command("showOverlay"),
      postRun: _ => {
        alerts: [
          icon({
            messageKey: "trainingReady",
            severity: Info,
            icon: "status.info",
            durationMs: 8000.0,
          }),
          icon({
            messageKey: "dangerInstruction",
            severity: Alarm,
            icon: "status.warning",
            durationMs: 6000.0,
          }),
          scene({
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
      alert: notated({
        messageKey: "gridDiagram",
        severity: Alert,
        instruction: Diagrams.grid3x3({column: 2, row: 2, north: Right}),
      }),
    }),
    log({
      id: "sector-diagram",
      eventKind: GameLog,
      match: command("showSectorDiagram"),
      alert: notated({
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
      alert: notated({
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
        let job = world.player.job()
        let key = if job.kind != "available" || Option.isNone(job.definition) {
          "silenceUnknown"
        } else if world.player.hasCapability("silence") {
          "silenceAvailable"
        } else {
          "silenceUnavailable"
        }
        {alerts: [message({messageKey: key})]}
      },
    }),
    counter({
      id: "poke-counter",
      eventKind: GameLog,
      match: gesture("pokeDummy"),
      updateState: ({state}) => {pokeCount: state.pokeCount + 1},
      resolve: ({state}) => {count: state.pokeCount},
      alert: styled({messageKey: "pokeDummy", severity: Info}),
    }),
    log({
      id: "laugh-warning",
      eventKind: GameLog,
      match: gesture("laughDummy"),
      suppressMs: Fixed(5000.0),
      alert: speech({messageKey: "laughDummy", severity: Alarm, speechKey: "laughDummy"}),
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
        ->Option.map(targetName => byName({targetName, maxAgeMs: 1000.0, timeoutMs: 1000.0})),
      watch: {
        intervalMs: 1000.0,
        timeoutMs: 9000.0,
        until: ({query}) =>
          query->Option.mapOr(false, result =>
            Query.kind(result) == "distance" && distance(result) < 5.0
          ),
        onExpire: _ => {alerts: [styled({messageKey: "dummyWatchExpired", severity: Info})]},
      },
      alert: styled({messageKey: "dummyNearby", severity: Info}),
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
          ->Option.flatMap(sample => healthSample(sample).health)
        let alert = switch health {
        | Some(values) => healthMessage({messageKey: "playerHp", values})
        | None => message({messageKey: "playerHpUnavailable"})
        }
        {alerts: [alert]}
      },
    }),
    cue(
      "player-role",
      "opening/main/reaction/roleProbe/playerRole",
      dynamicRole({
        messageKey: "playerRole",
        resolve: roleMessage,
      }),
    ),
    cue(
      "audio-probe",
      "opening/main/reaction/audio/audioReady",
      hiddenSound({
        display: false,
        messageKey: "audioReady",
        sound: "powerUp",
        speechKey: "audioReady",
      }),
    ),
    cue(
      "spread-probe",
      "opening/main/reaction/spread/spreadInstruction",
      speech({
        messageKey: "spreadInstruction",
        speechKey: "spreadSpeech",
        severity: Alert,
      }),
    ),
    beforeCue(
      "stack-warning",
      "centerGather",
      2000.0,
      icon({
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
      hiddenSpeech({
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
      icon({
        messageKey: "raidwideWarning",
        severity: Alert,
        icon: "status.warning",
      }),
    ),
    beforeCue(
      "hidden-alarm",
      "audioCheckpoint",
      3000.0,
      hiddenSpeech({
        display: false,
        messageKey: "audioCheckpoint",
        speechKey: "audioCheckpoint",
        severity: Alarm,
      }),
    ),
    cue(
      "spread-practice",
      "spreadPractice",
      spokenIcon({
        messageKey: "spreadInstruction",
        speechKey: "spreadSpeech",
        icon: "mechanic.spread",
      }),
    ),
    // The 28-second cue expires before playback stops at 30 seconds.
    cue(
      "training-complete",
      "trainingComplete",
      sound({
        messageKey: "trainingComplete",
        speechKey: "trainingComplete",
        sound: "powerUp",
        severity: Info,
        durationMs: 2000.0,
      }),
    ),
  ],
})
