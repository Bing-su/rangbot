open TimelineScenario
module Fixture = StructuredEncounterFixture
module Verify = VerifyContent
module Frame = TimelineFixture

@module("$project/tests/fixtures/ambiguous-timeline.kdl?raw") external ambiguous: string = "default"
@val @scope("Object")
external override: (dict<unit>, Fixture.encounter, 'fields) => unknown = "assign"
@val @scope("Object")
external extendObject: (dict<unit>, 'base, 'fields) => unknown = "assign"

type worldContext = {world: WorldState.queries}
let fixture = Fixture.fixture
let sourceId = "structured-host"
let original = EncounterCompiler.unknown(fixture.encounter)
let withFields = fields => override(Dict.make(), fixture.encounter, fields)
let logRow = (sequence, elapsedMs, line, imported) =>
  {
    "elapsedMs": elapsedMs,
    "imported": imported,
    "kind": "log",
    "line": line,
    "sequence": sequence,
    "sourceId": sourceId,
  }
let log = (sequence, elapsedMs, line) => Replay.raw(logRow(sequence, elapsedMs, line, false))
let echoLine = text => "[12:00:00.000] ChatLog 00:0038::" ++ text
let echo = (sequence, elapsedMs, text) => log(sequence, elapsedMs, echoLine(text))
let tick = (sequence, elapsedMs) =>
  Replay.raw({"elapsedMs": elapsedMs, "kind": "tick", "sequence": sequence, "sourceId": sourceId})
let control = (kind, sequence, elapsedMs) =>
  Replay.raw({"elapsedMs": elapsedMs, "kind": kind, "sequence": sequence, "sourceId": sourceId})
let cast = (sequence, elapsedMs, id) =>
  log(
    sequence,
    elapsedMs,
    "[12:00:00.000] StartsCasting 14:40000001:Boss:" ++ id ++ ":Cast:10000001:Player:1.0:0:0:0:0",
  )
let overlay = (sequence, elapsedMs, event) =>
  Replay.raw({
    "elapsedMs": elapsedMs,
    "imported": false,
    "kind": "overlayEvent",
    "payload": json(event),
    "sequence": sequence,
    "sourceId": sourceId,
  })
let territory = log(1, 0, "[12:00:00.000] Territory 01:123:Fixture")
let beginning = [territory, echo(2, 0, "start-structured")]
let ordered = (encounter, input) => Replay.runOrdered(encounter, sourceId, input, None)
let run = (encounter, steps) => ordered(encounter, beginning->Array.concat(steps))
let start = () => ordered(original, beginning).current
let advance = (state, item) => InputAdapter.step(state, item).state
let fromTick = (state, sequence, elapsedMs) => advance(state, tick(sequence, elapsedMs))
let fromEcho = (state, sequence, elapsedMs, text) => advance(state, echo(sequence, elapsedMs, text))
let running = (session: SessionFrame.t) => Frame.requireSessionFrame(session).running
let listed = (session: SessionFrame.t) => CombatSession.upcoming(session, None)
let rowIds = session => listed(session)->Array.map(row => row.id)
let alerts = (state: InputAdapter.state) => state.session.alerts
let owner = (alert: SessionFrame.alert) =>
  alert.timelineOwner->Option.map(owner => owner.occurrenceId)
let route = (encounter): array<EncounterRouter.route> => [{id: "structured", encounter}]
let rules = encounter => ChatRules.fromEncounters([encounter])->Array.map(rule => rule.text)
let verify = Vitest.verify
let received = (frames: array<InputAdapter.result>, index) =>
  (frames->Array.get(index)->Option.getOrThrow).state.session
let pendingCue = (entryId, messageKey, beforeMs, delayMs) =>
  {
    "beforeMs": beforeMs,
    "delayMs": delayMs,
    "entryId": entryId,
    "messageKey": messageKey,
  }
let leftLead = delayMs =>
  withFields({
    "timelineTriggers": [pendingCue("opening/main/order/left/left", "leftWarning", 0, delayMs)],
  })
let opening = "opening/main/opening"
let winner = (frame: TimelineState.frame) =>
  frame.history->Array.get(0)->Option.flatMap(item => item.optionId)

verify("skips only unresolved cross-clock sync corrections while continuing the session", () => {
  let encounter = Replay.raw({
    "zoneId": "123",
    "timeline": `timeline 2 "Clock conflict" {
    start "StartsUsing" id="A000"
    event "root" 2 name="Root" { sync 2 "StartsUsing" id="A001"; }
    phase fight { step main {
      enter "StartsUsing" id="A000"
      event phase 3 name="Phase" { sync 3 "StartsUsing" id="A001"; }
    }; }
  }`,
  })
  let result = ordered(
    encounter,
    [territory, cast(2, 0, "A000"), cast(3, 1000, "A001"), tick(4, 4000)],
  )
  let frame = received(result.frames, 2)->Frame.requireSessionFrame
  equal(
    frame.diagnostics->Array.some(item =>
      item.id == "sync" && item.kind == TimelineState.Ambiguous
    ),
    true,
  )
  equal(frame.clocks->Array.map(clock => clock.originMs), [0.0, 0.0])
  equal(running(result.current.session), true)
})
Vitest.verifyAsync(
  "registers derived exact subscriptions and reports all inactive-path translations",
  async () => {
    let missing = await Verify.inspect(
      original,
      ContentCatalog.readCatalogs({en: "[messages]", ko: "[messages]"}),
    )
    equal(
      rules(original),
      [
        "start-structured",
        "wipe-structured",
        "left-structured",
        "right-structured",
        "merge-structured",
        "cycle-structured",
        "exit-structured",
      ],
    )
    let coverage = await Verify.inspect(original, ContentCatalog.readCatalogs(fixture.catalogs))
    equal(coverage, {"en": [], "ko": []})
    equal(missing.en->Array.includes("openingWarning"), true)
    let timeline = Verify.inspectTimeline(original, ContentCatalog.readCatalogs({en: "", ko: ""}))
    equal(timeline.en->Array.includes("opening/main/order/right/right"), true)
  },
)
verify("projects structured rows and delivers a delayed lead exactly once", () => {
  let initial = start()
  let lead = fromTick(initial, 3, 1000)
  let alert = fromTick(lead, 4, 1500)
  let active = fromTick(alert, 5, 2500)
  equal(rowIds(initial.session), [opening, "root"])
  equal(alerts(lead), [])
  partial(alerts(alert), [{"dueMs": 1500, "messageKey": "openingWarning", "severity": "alert"}])
  equal(alerts(alert)->Array.get(0)->Option.flatMap(owner)->Option.isSome, true)
  equal(alerts(active), [])
  partial(
    listed(active.session)->Array.get(0),
    {"active": true, "id": opening, "progress": 0.5, "remainingMs": 500},
  )
})
verify(
  "cancels undelivered option alerts on merge while preserving earlier logical deliveries",
  () => {
    let selected = start()->fromEcho(3, 3000, "left-structured")
    let merged = selected->fromEcho(4, 6000, "merge-structured")
    let after = fromTick(merged, 5, 7500)
    let result = run(
      leftLead(1000),
      [echo(3, 3000, "left-structured"), echo(4, 6000, "merge-structured")],
    )
    equal(merged.session.pending, [])
    equal(alerts(after), [])
    equal(merged.session->Frame.requireSessionFrame->winner, Some("left"))
    equal(rowIds(merged.session), ["opening/main/order/merge/merged", "root"])
    partial(alerts(result.current), [{"dueMs": 5000, "messageKey": "leftWarning"}])
  },
)
verify(
  "preserves root ownership across phases and rearms repeated cues with new occurrences",
  () => {
    let first = start()->fromEcho(3, 8000, "cycle-structured")->fromTick(4, 10_000)
    let second = fromTick(first, 5, 13_000)
    equal(
      alerts(first)->Array.map(alert => (alert.messageKey, alert.dueMs)),
      [("rootWarning", 9000.0), ("pulseWarning", 9700.0)],
    )
    partial(alerts(second), [{"dueMs": 12_700, "messageKey": "pulseWarning"}])
    equal(
      alerts(first)->Array.get(1)->Option.flatMap(owner) !=
        alerts(second)->Array.get(0)->Option.flatMap(owner),
      true,
    )
  },
)
["reset", "sourceLost"]->Array.forEach(kind =>
  verify("clears pending structured work on " ++ kind, () => {
    let cleared = start()->fromTick(3, 1000)->advance(control(kind, 4, 1200))
    let later = fromTick(cleared, 5, 3000)
    equal(cleared.session.cleared, true)
    equal(alerts(later), [])
    equal(listed(later.session), [])
  })
)
verify(
  "resets on source gaps, zone exit and player replacement without matching imported logs",
  () => {
    let imported = InputAdapter.step(
      start(),
      Replay.raw(logRow(3, 1000, echoLine("wipe-structured"), true)),
    )
    let lost = InputAdapter.step(imported.state, tick(5, 1200))
    let zone = start()->advance(log(3, 1000, "[12:00:00.000] Territory 01:124:Other"))
    let changed =
      start()
      ->advance(log(3, 500, "[12:00:00.000] ChangePrimaryPlayer 02:10000001:One"))
      ->advance(log(4, 1000, "[12:00:00.000] ChangePrimaryPlayer 02:10000002:Two"))
    equal(imported.outcome, InputAdapter.SkippedImport)
    equal(running(imported.state.session), true)
    equal(lost.outcome, InputAdapter.Discontinuity)
    equal(running(lost.state.session), false)
    equal(running(zone.session), false)
    equal(running(changed.session), false)
  },
)
verify("keeps the timeline running when only the local actor ID spelling changes", () => {
  let same =
    start()
    ->advance(log(3, 500, "[12:00:00.000] ChangePrimaryPlayer 02:100000AB:One"))
    ->advance(log(4, 600, "[12:00:00.000] ChangePrimaryPlayer 02:00100000ab:One"))
  equal(same.session.playerId, Some("100000AB"))
  equal(running(same.session), true)
})
let notice = log(3, 500, "[12:00:00.000] Territory 01:123:Fixture")
verify("keeps duplicate territory behavior and the same-source received order explicit", () => {
  let duplicate = advance(start(), notice)
  let routed = Replay.runRouted(route(original), sourceId, beginning->Array.concat([notice]), None)
  let wiped = duplicate->fromTick(4, 1000)->fromEcho(5, 1500, "wipe-structured")
  [duplicate.session, routed.current.session]->Array.forEach(current => {
    equal(current.cleared, true)
    equal(running(current), true)
  })
  equal(alerts(wiped), [])
  equal(wiped.session.cleared, true)
  let foreign = Replay.raw({
    "elapsedMs": 500,
    "kind": "tick",
    "sequence": 3,
    "sourceId": "different",
  })
  rejects(() => advance(start(), foreign), Message("source"))
})
[
  ("log", notice),
  ("overlayEvent", overlay(3, 500, {"type": "ChangeZone", "zoneID": 291, "zoneName": "Fixture"})),
]->Array.forEach(((kind, notice)) =>
  verify("honors explicit ChangeZone exit on a same-territory " ++ kind ++ " notification", () => {
    let timeline = `timeline 2 "Territory lifecycle fixture" {
      start "GameLog" code="0038" line="start-structured"
      zone-exit "ChangeZone" id="123" name="Fixture"
      event "opening" 2 name="Opening"
    }`
    let encounter = withFields({"timeline": timeline, "timelineTriggers": []})
    let inputs = beginning->Array.concat([notice])
    let ordered = ordered(encounter, inputs)
    let routed = Replay.runRouted(route(encounter), sourceId, inputs, None)
    let beforeRouting = routed.frames->Array.get(1)->Option.getOrThrow
    [
      (received(ordered.frames, 1), ordered.current.session),
      (beforeRouting.state.session, routed.current.session),
    ]->Array.forEach(
      ((first, current)) => {
        equal(running(first), true)
        equal(running(current), false)
        equal(current.zoneId, "123")
        equal(current.cleared, true)
      },
    )
  })
)
verify("uses the same session through routing and repeatable ordered replay", () => {
  let inputs = beginning->Array.concat([tick(3, 1500)])
  let replayed = ordered(original, inputs)
  let repeated = ordered(original, inputs)
  let routed =
    inputs->Array.reduce(EncounterRouter.create(route(original), sourceId, None), (state, input) =>
      RoutedSession.step(state, input).state
    )
  equal(routed.selectedId, Some("structured"))
  let active = routed.sessions->Array.get(0)->Option.getOrThrow
  equal(active.session.alerts, alerts(replayed.current))
  equal(repeated.current, replayed.current)
})
verify("measures a delayed cue from the received start and cancels it on a wipe", () => {
  let first = fixture.encounter.timelineTriggers->Array.get(0)->Option.getOrThrow
  let lead = extendObject(
    Dict.make(),
    first,
    {
      "elapsedValueKey": "elapsed",
      "resolve": () => {"messageKey": "openingWarning", "values": {"player": "Player"}},
      "resolveParameters": ["elapsed", "player"],
      "waitMs": 100,
    },
  )
  let encounter = withFields({"timelineTriggers": [lead]})
  let started = run(encounter, [tick(3, 1600)]).current
  let early = fromTick(started, 4, 1699)
  let delivered = fromTick(early, 5, 1750)
  let wiped = fromEcho(early, 5, 1750, "wipe-structured")
  equal(alerts(started), [])
  equal(alerts(early), [])
  partial(
    alerts(delivered),
    [
      {
        "dueMs": 1750,
        "messageKey": "openingWarning",
        "values": {"elapsed": 150, "player": "Player"},
      },
    ],
  )
  equal(delivered->fromTick(6, 1800)->alerts, [])
  equal(alerts(wiped), [])
  equal(wiped->fromTick(6, 1800)->alerts, [])
})
verify("rejects legacy fields and unsupported bindings before registration", () => {
  let create = input => CombatSession.create(input, None)
  rejects(() => Replay.raw({"entries": [], "zoneId": "123"})->create, Message("Unrecognized key"))
  rejects(() => withFields({"syncAbilityId": "ABCD"})->create, Message("Unrecognized key"))
  rejects(
    () => withFields({"timelineAudience": {"typo": {"requiresPlayer": true}}})->create,
    Message("Unrecognized key"),
  )
  rejects(
    () => withFields({"timeline": `timeline 2 "Unavailable" { start "RSVData";}`})->create,
    Message("RSVData"),
  )
  rejects(() =>
    withFields({
      "timelineTriggers": [{"beforeMs": 0, "entryId": "unknown", "messageKey": "openingWarning"}],
    })->create
  , Message("Unknown"))
})
[(1000, true), (2000, false), (3000, false)]->Array.forEach(((delayMs, delivered)) =>
  verify(
    "applies delay " ++ Int.toString(delayMs) ++ " before the exact scope-closure boundary",
    () => {
      let result = run(
        leftLead(delayMs),
        [echo(3, 3000, "left-structured"), echo(4, 6000, "merge-structured")],
      )
      equal(alerts(result.current)->Array.length > 0, delivered)
      equal(result.current.session.pending, [])
    },
  )
)
verify(
  "preserves received-record order for a tick and a later wipe at the same source time",
  () => {
    let delivered = start()->fromTick(3, 1500)
    let wiped = delivered->fromEcho(4, 1500, "wipe-structured")
    let afterWipe = start()->fromEcho(3, 1500, "wipe-structured")->fromTick(4, 1500)
    equal(alerts(delivered)->Array.map(alert => alert.messageKey), ["openingWarning"])
    equal(alerts(wiped), [])
    equal(alerts(afterWipe), [])
    equal(wiped.session.cleared, true)
    equal(running(delivered.session), true)
  },
)
verify("keeps job receipt evidence until identity or source invalidation", () => {
  let stats = "[12:00:00.000] PlayerStats 0C:21:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:DEADBEEF"
  let encounter = withFields({
    "encounterLogRules": [
      {
        "alert": {"messageKey": "jobObserved"},
        "condition": ({world}: worldContext) =>
          switch world.player.job(Some(0.0)) {
          | ActorView.Available(_) => true
          | _ => false
          },
        "id": "job-observed",
        "on": {"eventKind": "playerStats"},
        "scope": "encounter",
      },
    ],
  })
  let {frames} = run(
    encounter,
    [
      log(3, 100, stats),
      control("reset", 4, 200),
      log(5, 300, "[12:00:00.000] ChangePrimaryPlayer 02:10000001:First Player"),
      log(6, 400, stats),
      control("sourceLost", 7, 500),
    ],
  )
  let observed = [{"messageKey": "jobObserved"}]
  partial(received(frames, 2).alerts, observed)
  partial(received(frames, 5).alerts, observed)
  let samples =
    frames
    ->Array.slice(~start=2)
    ->Array.map(result => {
      let session = result.state.session
      WorldState.queries(session.world, session.elapsedMs, None).player.job(Some(99.0))
    })
  partial(
    samples,
    [
      Replay.raw({
        "ageMs": 0,
        "kind": "available",
        "observation": {"job": 21, "source": "playerStats", "sequence": 3},
        "definition": {"combatRole": "tank"},
      }),
      Replay.raw({"ageMs": 100, "kind": "stale", "observation": {"sequence": 3}}),
      Replay.raw({"kind": "unobserved"}),
      Replay.raw({"ageMs": 0, "kind": "available", "observation": {"sequence": 6}}),
      Replay.raw({"kind": "unobserved"}),
    ],
  )
})
verify("uses numbered game combat flags for lifecycle even when the ACT flags disagree", () => {
  let timeline = `timeline 2 "Combat lifecycle fixture" {
    start "InCombat" inGameCombat="1" isGameChanged="1"
    finish "InCombat" inGameCombat="0" isGameChanged="1"
    event "opening" 2 name="Opening"
  }`
  let encounter = withFields({"timeline": timeline, "timelineTriggers": []})
  let {frames} = ordered(
    encounter,
    [
      territory,
      log(2, 1000, "[12:00:00.000] 260 104:1:0:1:0"),
      log(3, 2000, "[12:00:00.000] 260 104:0:1:0:1"),
      control("combatStateUnavailable", 4, 2200),
      log(5, 2500, "[12:00:00.000] 260 104:1:0:1:1"),
    ],
  )
  equal(
    frames->Array.slice(~start=1)->Array.map(frame => running(frame.state.session)),
    [false, true, true, false],
  )
  let available = received(frames, 2)
  let unavailable = received(frames, 3)
  equal(available.world.combat->Option.map(combat => combat.event.inGameCombat), Some(true))
  equal(unavailable.world.combat, None)
  let query = WorldState.queries(available.world, 2200.0, None)
  partial(
    query.combatState(Some(200.0)),
    {"ageMs": 200, "kind": "available", "observation": {"kind": "log", "sequence": 3}},
  )
  partial(query.combatState(Some(199.0)), {"ageMs": 200, "kind": "stale"})
  equal(
    WorldState.queries(unavailable.world, 2200.0, None).combatState(None),
    ObservationFreshness.Unobserved({}),
  )
})
[
  ("", dict{}, true),
  (` isGameChanged="1"`, dict{}, false),
  (` isGameChanged="1"`, dict{"isGameChanged": true}, false),
  (` isACTChanged="1"`, dict{"isACTChanged": true}, false),
]->Array.forEach(((predicate, extra, expected)) =>
  verify(
    "matches callback combat predicate " ++ predicate ++ " with extra fields " ++ json(extra),
    () => {
      let timeline = `timeline 2 "Combat callback fixture" {
      start "InCombat" inACTCombat="0" inGameCombat="1"${predicate}
    }`
      let encounter = withFields({"timeline": timeline, "timelineTriggers": []})
      let event = extendObject(
        Dict.make(),
        {"inACTCombat": false, "inGameCombat": true, "type": "InCombat"},
        extra,
      )
      let result = ordered(encounter, [territory, overlay(2, 1000, event)])
      equal(running(result.current.session), expected)
    },
  )
)
verify("subscribes to sequence starts and replaces pending alerts at an ordered restart", () => {
  let timeline = `timeline 2 "Sequence host fixture" {
    start "GameLog" code="0038" line="start-structured"
    phase opening { step main {
      enter "GameLog" code="0038" line="start-structured"
      reaction reaction {
        on "GameLog" code="0038" line="react-structured"
        event opening 1 name="Reaction"
      }
    }; }
  }`
  let encounter = withFields({
    "timeline": timeline,
    "timelineTriggers": [
      pendingCue("opening/main/reaction/reaction/opening", "openingWarning", 500, 1000),
    ],
  })
  let first = run(encounter, [echo(3, 1000, "react-structured"), tick(4, 1500)]).current
  // The old warning is due at 2500, when the received restart cancels it.
  let restarted = fromEcho(first, 5, 2500, "react-structured")
  let delivered = fromTick(restarted, 6, 4000)
  equal(rules(encounter)->Array.includes("react-structured"), true)
  equal(first.session.pending->Array.length, 1)
  equal(restarted.session.pending, [])
  equal(alerts(restarted), [])
  partial(alerts(delivered), [{"dueMs": 4000, "messageKey": "openingWarning"}])
})
verify("suspends ambiguous timelines while ordinary triggers process the same input", () => {
  let encounter = withFields({
    "timeline": ambiguous,
    "timelineTriggers": fixture.encounter.timelineTriggers->Array.filter(cue =>
      cue.entryId == opening
    ),
    "encounterLogRules": [
      {
        "id": "ordinary",
        "on": {"eventKind": "StartsUsing", "match": {"abilityId": "AB"}},
        "alert": {"messageKey": "stillRunning"},
      },
    ],
  })
  let pending = run(encounter, [tick(3, 1000)]).current
  let before = json(pending)
  equal(pending.session.pending->Array.length, 1)
  let stopped = advance(pending, cast(4, 1200, "AB"))
  let frame = Frame.requireSessionFrame(stopped.session)
  equal(frame.timelineError->Option.map(error => error.kind), Some(TimelineState.AmbiguousState))
  equal(stopped.session.pending, [])
  equal(alerts(stopped)->Array.map(alert => alert.messageKey), ["stillRunning"])
  equal(json(pending), before)
})
