module Capture = CaptureDocument
module Zod = ZodSchema

type url
type date
type buffer
type spawnOptions = {cwd: string, encoding: string, input?: string}
type spawnResult = {status: Null.t<int>, error?: {message: string}, stdout: string, stderr: string}
type fixtures = {
  mapEffect: string,
  singleMapEffect: string,
  targetable: string,
  targetSnapshots: array<string>,
  combatState: array<string>,
  combatantPosition: array<string>,
  packetCapture: string,
}
type receive = {world: WorldState.queries, nowMs: float}
type resolution = {atMs: float}
type positionMatch = {id: string, heading: float}
type positionRule = {
  id: string,
  scope: string,
  eventKind: string,
  match: positionMatch,
  alert: EncounterCompiler.alert,
  resolve: receive => resolution,
}
type capture = {
  ...Capture.document,
  @as("format_version") version: int,
  kind: string,
}
type issue = {path: array<unknown>}
type zodError
type positionHex = Header | Prefix

@module("node:assert/strict") external equal: ('a, 'a) => unit = "equal"
@module("node:assert/strict") external equalWith: ('a, 'a, string) => unit = "equal"
@module("node:assert/strict") external deepEqual: ('value, 'expected) => unit = "deepEqual"
@module("node:assert/strict") external matches: (string, RegExp.t) => unit = "match"
@module("node:assert/strict") external throwsMatch: (unit => unit, RegExp.t) => unit = "throws"
@module("node:assert/strict")
external throwsWhen: (unit => unit, unknown => bool) => unit = "throws"
@module("node:child_process")
external spawn: (string, array<string>, spawnOptions) => spawnResult = "spawnSync"
@module("node:url") external filePath: url => string = "fileURLToPath"
@module("node:fs") external read: (url, @as("utf8") _) => string = "readFileSync"
@module("smol-toml") external toml: string => unknown = "parse"
@new external url: (string, string) => url = "URL"
@new external calendarYear: (int, int, int) => date = "Date"
@new external date: float => date = "Date"
@send external epochMs: date => float = "getTime"
@send external timeOfDay: date => string = "toTimeString"
@send external milliseconds: date => int = "getMilliseconds"
@module("node:buffer") @scope("Buffer") external allocate: int => buffer = "alloc"
@send external writeUInt32: (buffer, int, int) => unit = "writeUInt32LE"
@send external writeUInt16: (buffer, int, int) => unit = "writeUInt16LE"
@set_index external writeByte: (buffer, int, int) => unit = ""
@send external hex: (buffer, @as("hex") _) => string = "toString"
@module("zod") external zodError: zodError = "ZodError"
@module("zod") @scope("z") external instanceOf: zodError => Zod.t<unknown> = "instanceof"
@get external combatFlags: WorldState.combat => bool = "inACTCombat"
@get external readIssues: unknown => array<issue> = "issues"
@val @scope("JSON") external parse: string => unknown = "parse"
@val @scope("JSON") external stringify: 'value => string = "stringify"
@val @scope(("process", "stdout")) external stdout: string => unit = "write"
@val @scope("process") external bunPath: string = "execPath"
@val external moduleUrl: string = "import.meta.url"
@val external number: string => float = "Number"
@val external text: unknown => string = "String"
external raw: 'value => unknown = "%identity"
external trigger: positionRule => EncounterCompiler.trigger = "%identity"

let root = filePath(url("../../../", moduleUrl))
let capturePath = url("../../../dotnet/Rangbot.Host/Ffxiv/Packets/ffxiv-opcodes.toml", moduleUrl)
let exec = (command, args, ~input=?, ()) =>
  spawn(command, args, {cwd: root, encoding: "utf8", ?input})
let success = result =>
  equalWith(
    result.status,
    Null.make(0),
    result.error->Option.mapOr(result.stderr, error => error.message),
  )
let lines = text => text->String.trimEnd->String.replaceAll("\r\n", "\n")->String.split("\n")
let at = (entries, index) =>
  entries
  ->Array.get(index)
  ->Option.getOrThrow(~message="Missing replay fixture at " ++ Int.toString(index))
let sessionAt = (frames, index) => at(frames, index).InputAdapter.state.session
let session = (source, inputs) =>
  Replay.runOrdered(raw({"zoneId": "123"}), source, inputs, None).current.session
let event = line =>
  switch LogInput.read(line).parsed {
  | Event({event}) => event
  | _ => JsError.throwWithMessage("Expected a decoded ACT event")
  }
let timeline = (frame: SessionFrame.t) =>
  (frame.structured->Option.getOrThrow(~message="Missing structured timeline")).frame
let zone = source =>
  raw({
    "elapsedMs": 0.0,
    "kind": "zoneSnapshot",
    "sequence": 1.0,
    "sourceId": source,
    "zoneId": "123",
  })
let log = (source, sequence, elapsedMs, line) =>
  raw({
    "elapsedMs": elapsedMs,
    "imported": false,
    "kind": "log",
    "line": line,
    "sequence": sequence,
    "sourceId": source,
  })
let tick = (source, sequence, elapsedMs) =>
  raw({"elapsedMs": elapsedMs, "kind": "tick", "sequence": sequence, "sourceId": source})
let message = (frame: SessionFrame.t) =>
  frame.messages->Array.get(0)->Option.map(message => message.OverlayInput.event)
let position = (world: WorldState.queries, id) =>
  switch world.actorPosition(id, {maxAgeMs: 0.0}) {
  | Available({observation}) => observation
  | _ => JsError.throwWithMessage("Expected an available actor position for " ++ id)
  }

let checkTriggerReplay = () => {
  let capture = exec(
    bunPath,
    ["run", "captures", "--replay", "tests/fixtures/packet-trigger-replay.json", "ko"],
    (),
  )
  success(capture)
  matches(capture.stderr, /Decoder output: 4 records from 4 packets, 1 emitted none, 1 rejected\./u)
  matches(capture.stderr, /No decoder output: opcode 373, packets 1\./u)
  matches(capture.stderr, /Decoder rejected payload or frame: opcode 187, packets 1\./u)

  let output = lines(capture.stdout)
  let status = OverlayCodecs.parse(raw(at(output, output->Array.length - 1)))
  deepEqual(
    status,
    {
      "event": {
        "rawStatus": 17,
        "status": "AFK",
        "target": 268_435_457,
        "type": "OnlineStatusChanged",
      },
      "kind": "event",
    },
  )
  let records = output->Array.slice(~start=0, ~end=-1)
  equal(records->Array.length, 3)
  let countdown = at(records, 0)
  deepEqual(
    event(countdown),
    {
      "countdownTime": 5,
      "id": "10000001",
      "kind": "Countdown",
      "lineType": "268",
      "messageType": "268",
      "name": "Test: NPC",
      "result": "00",
      "time": "[00:00:00.005]",
      "worldId": "0036",
    },
  )

  // The original countdown starts the schedule. The cancellation must still close it.
  let source = "countdown-fixture"
  let plan = `timeline 2 "Countdown fixture" {
    start "Countdown" countdownTime="5" result="00"
    finish "CountdownCancel" id="10000001"
    event "ready" 5 name="Ready"
}
`
  let replay = Replay.runOrdered(
    raw({"timeline": plan, "zoneId": "123"}),
    source,
    [
      zone(source),
      log(source, 2.0, 5.0, countdown),
      log(source, 3.0, 1000.0, "[00:00:01.000] 269 10D:10000001:0036:Test: NPC"),
      tick(source, 4.0, 5005.0),
    ],
    None,
  )
  equal(sessionAt(replay.frames, 1)->timeline->SessionStructuredTimeline.running, true)
  equal(sessionAt(replay.frames, 2)->timeline->SessionStructuredTimeline.running, false)
  deepEqual(replay.current.session->timeline->SessionTimelineCues.cues, [])

  // Keep the decoder's original lines and timestamps when feeding ordered session ingress.
  let source = "packet-fixture"
  let observations =
    records
    ->Array.slice(~start=1)
    ->Array.mapWithIndex((line, index) => {
      let time = switch event(line) {
      | ActorSetPos({time}) => time
      | _ => JsError.throwWithMessage("Expected ActorSetPos receipt")
      }
      matches(time, /^\[00:00:00\.\d{3}\]$/u)
      log(source, Int.toFloat(index + 2), number(time->String.slice(~start=10, ~end=13)), line)
    })
  let rule = trigger({
    id: "capture-position",
    scope: "encounter",
    eventKind: "ActorSetPos",
    match: {id: "40000001", heading: -3.1416},
    alert: {messageKey: "position-observed"},
    resolve: ({world, nowMs}) => {
      equal(position(world, "40000001").sequence, 3.0)
      {atMs: nowMs}
    },
  })
  let catalog = "[messages]\nposition-observed = \"{{atMs}}\""
  let registration = EncounterCompiler.compileEncounter(
    {id: "capture-position", zoneId: One("123"), triggers: [rule]},
    Some("timeline 2 \"Position fixture\" { start \"Countdown\" result=\"00\";}"),
    {en: catalog, ko: catalog},
  )
  let replay = Replay.runOrdered(
    raw(registration.encounter),
    source,
    [zone(source)]->Array.concat(observations),
    None,
  )
  deepEqual(sessionAt(replay.frames, 1).alerts, [])
  deepEqual(
    sessionAt(replay.frames, 2).alerts->Array.map(alert => {
      {"messageKey": alert.SessionFrame.messageKey, "values": alert.values}
    }),
    [{"messageKey": "position-observed", "values": {"atMs": 42}}],
  )
  stdout("Packet capture replay reached the trigger runtime.\n")
}

let readFixtures = () => {
  let result = exec(
    "dotnet",
    ["run", "--no-build", "--project", "tests/host/HostChecks.csproj", "--", "--replay-fixtures"],
    (),
  )
  success(result)
  let schema: Zod.t<fixtures> = Zod.strict({
    "mapEffect": Zod.text(),
    "singleMapEffect": Zod.text(),
    "targetable": Zod.text(),
    "targetSnapshots": Zod.array(Zod.text()),
    "combatState": Zod.array(Zod.text()),
    "combatantPosition": Zod.array(Zod.text()),
    "packetCapture": Zod.text(),
  })
  schema->Zod.parse(parse(result.stdout))
}

let checkHostReceipts = (fixtures: fixtures) => {
  let plan = `timeline 2 "Map effect fixture" {
    start "MapEffect" flags="00030001" location="04"
    event "platform" 0 name="Platform"
}
`
  let source = "map-effect"
  let result = Replay.runOrdered(
    raw({"timeline": plan, "zoneId": "123"}),
    source,
    [zone(source), log(source, 2.0, 1.0, fixtures.mapEffect)],
    None,
  ).current.session
  equal(result.record->Option.map(record => record.kind), Some("MapEffect"))
  deepEqual(result->timeline->SessionTimelineCues.cues->Array.map(cue => cue.eventId), ["platform"])

  let state = InputAdapter.create(raw({"zoneId": "123"}), "memory", None)
  let targetable = InputAdapter.step(state, parse(fixtures.targetable)).state.session
  deepEqual(
    message(targetable),
    {
      "TargetableEnemyList": [
        {
          "CurrentHP": 500,
          "EffectiveDistance": 17,
          "ID": 1_073_741_825,
          "IsEngaged": true,
          "MaxHP": 500,
          "Name": "보스 \"A\"",
        },
        {
          "CurrentHP": 500,
          "EffectiveDistance": 17,
          "ID": 1_073_741_826,
          "IsEngaged": false,
          "MaxHP": 500,
          "Name": "보스 \"A\"",
        },
      ],
      "type": "TargetableEnemies",
    },
  )
  stdout("Targetable enemy memory fixture reached ordered input.\n")

  switch event(fixtures.singleMapEffect) {
  | MapEffect({flags, location, instance}) =>
    equal(flags, "80010020")
    equal(location, "FE")
    equal(instance, "80000001")
  | _ => JsError.throwWithMessage("Expected the Korean single MapEffect")
  }

  // The host's null withdrawals pass through the same ordered input used for live polls.
  let targets = Replay.runOrdered(
    raw({"zoneId": "123"}),
    "targets",
    fixtures.targetSnapshots->Array.map(parse),
    None,
  )
  let messages = targets.frames->Array.map(frame => message(frame.state.session))
  equal(messages->Array.length, 9)
  deepEqual(at(messages, 2), {"type": "TargetableEnemies", "TargetableEnemyList": []})
  deepEqual(
    at(messages, 3),
    {"type": "EnmityAggroList", "AggroList": Null.null, "EnmityHudList": Null.null},
  )
  deepEqual(
    at(messages, 4),
    {
      "type": "EnmityTargetData",
      "Target": Null.null,
      "Focus": Null.null,
      "Hover": Null.null,
      "TargetOfTarget": Null.null,
      "Entries": Null.null,
    },
  )
  deepEqual(at(messages, 5), {"type": "TargetableEnemies", "TargetableEnemyList": Null.null})
  deepEqual(at(messages, 8), at(messages, 2))
  stdout("Target snapshots, withdrawal and recovery reached ordered input.\n")

  let combat = Replay.runOrdered(
    raw({"zoneId": "123"}),
    "combat",
    fixtures.combatState->Array.map(parse),
    None,
  )
  let flags = combat.frames->Array.map(frame => {
    let session = frame.state.session
    switch session.world.combat {
    | None =>
      equal(session.messages->Array.get(0), None)
      Null.null
    | Some({sequence, event}) =>
      let inActCombat = combatFlags(event)
      Null.make((sequence, inActCombat, event.inGameCombat))
    }
  })
  deepEqual(
    flags,
    [
      Null.make((1.0, true, false)),
      Null.make((2.0, true, true)),
      Null.make((3.0, false, true)),
      Null.null,
      Null.make((5.0, false, true)),
    ],
  )
  let withdrawal = at(combat.frames, 3)
  equal(withdrawal.outcome, InputAdapter.Processed)
  equal(withdrawal.state.session.sequence, Some(4.0))
  equal(withdrawal.state.session.cleared, false)
  stdout("Native combat flags and withdrawal reached ordered input.\n")

  let memory = session("combatant-position", fixtures.combatantPosition->Array.map(parse))
  let {event} = position(WorldState.queries(memory.world, memory.elapsedMs, None), "40000001")
  equal(event.kind, "CombatantMemory")
  deepEqual((event.x, event.y, event.z, event.heading), (0.0, -2.0, 3.0, Some(0.0)))
}

let replayCapture = source =>
  exec(
    "dotnet",
    ["run", "--no-build", "--project", "scripts/packet-replay/PacketReplay.csproj", "--", "ko"],
    ~input=source,
    (),
  )
let bytePairs = bytes => {
  let compact = hex(bytes)
  Array.fromInitializer(~length=compact->String.length / 2, index =>
    compact->String.slice(~start=index * 2, ~end=index * 2 + 2)
  )->Array.join("-")
}
let capturedPacket = (opcode, size, payload): Capture.wirePacket => {
  let header = allocate(32)
  header->writeUInt32(32 + size, 0)
  header->writeUInt16(opcode, 18)
  {time: 0.0, opcode, size, header: bytePairs(header), prefix: bytePairs(payload)}
}
let issueAt = (cause, path) =>
  readIssues(cause)->Array.some(issue => issue.path->Array.map(text)->Array.join(".") == path)

let checkCaptureFormats = (fixtures: fixtures) => {
  let profiles = toml(read(capturePath))
  let coverage = sources => PacketEvidence.coverage(profiles, sources)
  let reviewed = coverage([fixtures.packetCapture])
  let group = at(reviewed.groups, 0)
  deepEqual(group.regionSources, {"packet": 0, "operator": 1, "profile": 0})
  let rsv = group.packets->Array.find(packet => packet.name == "RSVData")->Option.getOrThrow
  equal(rsv.coverage.status, PacketEvidence.Complete)
  let hostReplay = replayCapture(fixtures.packetCapture)
  success(hostReplay)
  matches(
    hostReplay.stderr,
    /Read 3 packets; skipped 1 unknown opcode, 1 length mismatch, 0 truncated. Region source: operator\./u,
  )

  // Distinguish a readable batch prefix, an unknown opcode and a truncated payload.
  let batch = allocate(128)
  batch->writeUInt16(2, 0)
  batch->writeUInt16(1, 2)
  batch->writeUInt16(2, 4)
  batch->writeByte(18, 4)
  batch->writeByte(19, 5)
  let hostCapture = Capture.inspect(fixtures.packetCapture)
  let batchPacket = capturedPacket(187, 256, batch)
  let batchCapture: capture = {
    version: 1,
    kind: "packet_capture",
    source: hostCapture.source,
    prefixSize: 128,
    packets: [
      batchPacket,
      capturedPacket(65_535, 256, allocate(128)),
      capturedPacket(300, 256, allocate(128)),
    ],
  }
  let original = stringify(batchCapture)
  let batchReplay = replayCapture(original)
  success(batchReplay)
  matches(batchReplay.stderr, /2 records from 1 packets/u)
  matches(batchReplay.stderr, /skipped 1 unknown opcode, 0 length mismatch, 1 truncated/u)
  deepEqual(
    batchReplay.stdout->lines->Array.map(line => line->String.split(":")->Array.at(-3)),
    ["04", "05"],
  )

  let alternate =
    "\uFEFF" ++
    original
    ->String.replace("\"format_version\":1", "\"format_version\":1.0")
    ->String.replace("\"payload_prefix_bytes\":128", "\"payload_prefix_bytes\":128.0")
    ->String.replaceAll("\"elapsed_ms\":0", "\"elapsed_ms\":0e0")
    ->String.replace("\"opcode\":187", "\"opcode\":1.87e2")
    ->String.replace("\"payload_bytes\":256", "\"payload_bytes\":256.0")
  deepEqual(coverage([alternate]), coverage([original]))
  let alternateReplay = replayCapture(alternate)
  success(alternateReplay)
  equal(alternateReplay.stdout, batchReplay.stdout)
  equal(alternateReplay.stderr, batchReplay.stderr)

  let overflow = stringify({
    ...batchCapture,
    source: {...batchCapture.source, pluginVersion: "2147483648.0"},
  })
  throwsMatch(() => coverage([overflow])->ignore, /plugin_version/u)
  let overflowReplay = replayCapture(overflow)
  equal(overflowReplay.status, Null.make(1))
  matches(overflowReplay.stderr, /Invalid capture metadata/u)

  [("header_hex", Header), ("payload_prefix_hex", Prefix)]->Array.forEach(((name, field)) => {
    // A NUL must invalidate the whole capture, including the valid packet preceding it.
    let nul = value => value->String.slice(~start=0, ~end=-1) ++ "\u0000"
    let invalid = switch field {
    | Header => {...batchPacket, header: nul(batchPacket.header)}
    | Prefix => {...batchPacket, prefix: nul(batchPacket.prefix)}
    }
    let input = stringify({...batchCapture, packets: [batchPacket, invalid]})
    throwsWhen(
      () => coverage([input])->ignore,
      cause =>
        (zodError->instanceOf->Zod.safeParse(cause)).data->Option.isSome &&
          issueAt(cause, "packets.1." ++ name),
    )
    let rejected = replayCapture(input)
    equalWith(rejected.status, Null.make(1), rejected.stderr)
    equal(rejected.stdout, "")
    matches(rejected.stderr, /Invalid capture hex\./u)
  })

  // Verify elapsed time past signed int32 and reject overflow in a later packet atomically.
  let longElapsed = 2_147_483_648.0
  let longCapture: capture = {
    version: 1,
    kind: "packet_capture",
    source: hostCapture.source,
    prefixSize: hostCapture.prefixSize,
    packets: hostCapture.packets->Array.map(packet => {
      ...packet,
      time: packet.time +. longElapsed,
    }),
  }
  let longResult = replayCapture(stringify(longCapture))
  success(longResult)
  let clock = date(epochMs(calendarYear(2000, 0, 1)) +. longElapsed +. 4.0)
  let time = timeOfDay(clock)->String.slice(~start=0, ~end=8)
  let milliseconds = milliseconds(clock)->Int.toString->String.padStart(3, "0")
  switch event(longResult.stdout->String.trimEnd) {
  | RSVData({time: observed}) => equal(observed, `[${time}.${milliseconds}]`)
  | _ => JsError.throwWithMessage("Expected the elapsed RSVData receipt")
  }
  let lastIndex = longCapture.packets->Array.length - 1
  let last = at(longCapture.packets, lastIndex)
  longCapture.packets->Array.setUnsafe(lastIndex, {...last, time: 253_402_300_799_999.0})
  let outOfRange = replayCapture(stringify(longCapture))
  equal(outOfRange.status, Null.make(1))
  equal(outOfRange.stdout, "")
  matches(outOfRange.stderr, /outside the replay clock range/u)
  stdout("Native packet capture reached coverage and replay.\n")
}

checkTriggerReplay()
let fixtures = readFixtures()
checkHostReceipts(fixtures)
checkCaptureFormats(fixtures)
