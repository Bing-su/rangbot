module Router = EncounterRouter
let router = Router.router
let equal = LogTest.equal
let partial = EncounterScenario.partial
let at = EncounterScenario.at
let verify = (title, run) => Vitest.verify("encounter routing " ++ title, run)
@send external sameReference: (Vitest.matcher, 'value) => unit = "toBe"
@send external throws: (Vitest.matcher, string) => unit = "toThrow"
@val @scope("Object")
external defineProperty: ('target, string, {"get": unit => string}) => unknown = "defineProperty"
external frame: SessionTimelineCues.frame => TimelineState.frame = "%identity"
@get external requestId: SessionFrame.positionRequest => string = "requestId"
@get external events: TimelinePlan.timeline => array<{"id": string}> = "events"
let same = (actual, expected) => Vitest.expect(actual)->sameReference(expected)
let different = (actual, expected) =>
  Vitest.expect(actual)->LogTest.negated->sameReference(expected)

let sourceId = "host"
let definition = (id, zoneId, messageKey): Router.route => {
  id,
  encounter: Replay.raw({
    "zoneId": zoneId,
    "timeline": "timeline 2 \"Routing probe\" {}",
    "encounterLogRules": [
      {
        "id": "alert",
        "scope": "encounter",
        "on": {"eventKind": "gameLog", "match": {"code": "0038", "text": "test"}},
        "alert": {"messageKey": messageKey},
      },
    ],
  }),
}
let definitions = [definition("a", "86", "alertA"), definition("b", "353", "alertB")]
let make = routes => Router.create(routes, sourceId, None)
let log = (sequence, line) =>
  Replay.raw({
    "elapsedMs": sequence,
    "imported": false,
    "kind": "log",
    "line": "[12:00:00.000] " ++ line,
    "sequence": sequence,
    "sourceId": sourceId,
  })
let territory = (sequence, zone) => log(sequence, "Territory 01:" ++ zone ++ ":Example")
let chat = (sequence, text) => log(sequence, "ChatLog 00:0038::" ++ text)
let snapshot = (sequence, zoneId) =>
  Replay.raw({
    "kind": "zoneSnapshot",
    "sourceId": sourceId,
    "sequence": sequence,
    "elapsedMs": sequence,
    "zoneId": zoneId,
  })
let route = (id, encounter): Router.route => {id, encounter: Replay.raw(encounter)}
let structured = (session: SessionFrame.t) =>
  session.structured->Option.map(state => frame(state.frame))
let active = (state: RoutedSession.state, index) => at(state.sessions, index).session

verify("creates independent sources from one detached preparation with fresh contexts", () => {
  let authored = definition("a", "86", "alertA")
  let prepared = router.prepare([authored])
  equal(LogTest.set(authored, "id", "changed"), true)
  let first = router.createPrepared(prepared, "first", Some({logLanguage: "en"}))
  let second = router.createPrepared(prepared, "second", Some({logLanguage: "ko"}))
  same(first.entries, second.entries)
  equal(at(first.entries, 0).id, "a")
  different(first.sourceSession, second.sourceSession)
  equal(second.sourceSession.context.logLanguage, "ko")
  equal(first.sourceSession.context.logLanguage, "en")
})

verify(
  "reuses the prepared timeline on territory entry without retaining previous combat state",
  () => {
    let initial = make([definition("a", "86", "alertA")])
    let preparedSession = at(initial.entries, 0).initialSession
    let prepared = structured(preparedSession)
    let enter = (state, sequence, zone) => router.step(state, snapshot(sequence, zone)).state
    let entered = enter(initial, 1, "86")
    let alerted = router.step(entered, chat(2, "test")).state
    let left = enter(alerted, 3, "353")
    let returned = enter(left, 4, "86")
    equal(prepared->Option.isSome, true)
    let document = state => structured(active(state, 0))->Option.map(frame => frame.document)
    let preparedDocument = prepared->Option.map(frame => frame.document)
    same(document(entered), preparedDocument)
    equal(alerted.session.alerts->Array.length, 1)
    same(document(returned), preparedDocument)
    equal(returned.session.alerts, [])
    equal(preparedSession.logRuleState->InstanceStore.inspect->Map.size, 0)
  },
)

verify("projects authored timeline names while keeping event IDs and alerts independent", () => {
  let initial = make([
    route(
      "named",
      {
        "zoneId": "86",
        "timeline": "timeline 2 \"Names\" { start \"GameLog\" code=\"0038\" line=\"test\"; event \"event-id\" 2 name=\"English name\";}",
        "timelineTriggers": [{"entryId": "event-id", "beforeMs": 0, "messageKey": "alert-id"}],
      },
    ),
  ])
  let entered = router.step(initial, territory(1, "86"))
  let started = router.step(entered.state, chat(2, "test"))
  partial(
    router.timeline(started.state, None).upcoming,
    [{"id": "event-id", "name": "English name"}],
  )
})

verify(
  "runs two definitions in one region with the same observed world and distinct content attribution",
  () => {
    let initial = make([definition("a", "86", "alertA"), definition("b", "86", "alertB")])
    let entered = router.step(initial, territory(1, "86"))
    let result = router.step(entered.state, chat(2, "test")).state
    equal(result.sessions->Array.map(entry => entry.id), ["a", "b"])
    equal(
      result.session.alerts->Array.map(alert => (alert.contentId, alert.messageKey)),
      [(Some("a"), "alertA"), (Some("b"), "alertB")],
    )
    same(active(result, 0).world, active(result, 1).world)
    same(active(result, 0).world, result.sourceSession.world)
  },
)

verify("binds one definition to the actual selected region from its normalized list", () => {
  let initial = make([{...definition("a", "86", "alertA"), zoneIds: ["86", "353"]}])
  let entered = router.step(initial, territory(1, "353"))
  let result = router.step(entered.state, chat(2, "test")).state
  equal(result.selectedId, Some("a"))
  equal(active(result, 0).encounter.zoneId, "353")
  partial(result.session.alerts, [{"messageKey": "alertA"}])
})

verify(
  "updates resolver context in every active definition and the source without resetting work",
  () => {
    let initial = make([definition("a", "86", "alertA"), definition("b", "86", "alertB")])
    let entered = router.step(initial, territory(1, "86"))
    let context: ReplayRecording.context = {logLanguage: "ko", options: dict{"strategy": "left"}}
    let updated = router.setContext(entered.state, context)
    let result = router.step(updated, chat(2, "test")).state
    equal(result.sourceSession.context.logLanguage, "ko")
    equal(result.sessions->Array.map(entry => entry.session.context), [context, context])
  },
)

verify(
  "keeps host query correlation unique across definitions and settles only the owning request",
  () => {
    let entries = ["a", "b"]->Array.map(id =>
      route(
        id,
        {
          "zoneId": "86",
          "encounterLogRules": [
            {
              "id": "query",
              "scope": "encounter",
              "on": {"eventKind": "gameLog", "match": {"code": "0038", "text": "query"}},
              "request": () => {"actorIds": ["40000001"], "maxAgeMs": 100, "timeoutMs": 1000},
              "alert": {"messageKey": id},
            },
          ],
        },
      )
    )
    let entered = router.step(make(entries), territory(1, "86"))
    let requested = router.step(entered.state, chat(2, "query"))
    let ids = requested.state.session.positionRequests->Array.map(requestId)
    let reply = router.step(
      requested.state,
      Replay.raw({
        "sourceId": sourceId,
        "kind": "positionQueryResult",
        "sequence": 3,
        "elapsedMs": 3,
        "requestId": at(ids, 1),
        "result": {
          "kind": "positions",
          "positions": [{"actorId": "40000001", "sampledAtMs": 2, "x": 1, "y": 2}],
        },
      }),
    ).state
    equal(ids->Set.fromArray->Set.size, 2)
    equal(ids->Array.every(id => /^2:\d+$/->RegExp.test(id)), true)
    partial(reply.session.alerts, [{"contentId": "b", "messageKey": "b"}])
    equal(active(reply, 0).logRuleTasks->Array.length, 1)
    equal(active(reply, 1).logRuleTasks, [])
  },
)

verify("selects content by territory without carrying encounter state across zones", () => {
  let initial = router.create(definitions, sourceId, Some({logLanguage: "ko"}))
  let first = router.step(initial, territory(1, "86")).state
  let alertA = router.step(first, chat(2, "test")).state
  let second = router.step(alertA, territory(3, "353")).state
  let alertB = router.step(second, chat(4, "test")).state
  let unknown = router.step(alertB, territory(5, "123")).state
  let noAlert = router.step(unknown, chat(6, "test")).state
  equal(first.selectedId, Some("a"))
  partial(alertA.session.alerts, [{"messageKey": "alertA"}])
  equal(second.selectedId, Some("b"))
  partial(alertB.session.alerts, [{"messageKey": "alertB"}])
  equal(unknown.selectedId, None)
  equal(noAlert.session.alerts, [])
  equal(noAlert.session.context.logLanguage, "ko")
})

verify("waits for a new territory record after a gap and ignores stale snapshots", () => {
  let first = router.step(make(definitions), snapshot(1, "86")).state
  let gap = router.step(first, territory(3, "353"))
  let stale = router.step(gap.state, snapshot(4, "353")).state
  let recovered = router.step(stale, territory(5, "353")).state
  equal(gap.outcome, InputAdapter.Discontinuity)
  equal(gap.state.session.encounter.zoneId, "0")
  equal(gap.state.session.sequence, Some(3.0))
  equal(stale.selectedId, None)
  equal(stale.session.encounter.zoneId, "0")
  equal(recovered.selectedId, Some("b"))
})

verify("drops the selected encounter on explicit source loss", () => {
  let selected = router.step(make(definitions), territory(1, "86")).state
  let lost = router.step(
    selected,
    Replay.raw({
      "elapsedMs": 2,
      "kind": "sourceLost",
      "sequence": 2,
      "sourceId": sourceId,
    }),
  ).state
  equal(lost.selectedId, None)
  equal(lost.session.encounter.zoneId, "0")
  equal(lost.session.initialZonePending, false)
})

verify("rejects duplicate encounter IDs and zero territory IDs", () => {
  let duplicate = definition("duplicate", "86", "alertA")
  Vitest.expect(() => make([duplicate, duplicate]))->throws(
    "Encounter IDs must be unique and territory IDs nonzero",
  )
  Vitest.expect(() => make([route("a", {"zoneId": "0"})]))->throws(
    "Encounter IDs must be unique and territory IDs nonzero",
  )
})

verify("owns the validated definitions after registration", () => {
  let encounter = {
    "timeline": "timeline 2 \"Ownership\" { event \"one\" 1 name=\"One\";}",
    "zoneId": "86",
  }
  let initial = make([route("a", encounter)])
  equal(LogTest.set(encounter, "zoneId", "353"), true)
  equal(LogTest.set(encounter, "timeline", "timeline 2 \"Changed\" {}"), true)
  // Caller changes must not change an already registered encounter.
  let selected = router.step(initial, territory(1, "86")).state
  equal(selected.selectedId, Some("a"))
  let eventId =
    structured(selected.session)
    ->Option.flatMap(frame => events(frame.document)->Array.get(0))
    ->Option.map(event => event["id"])
  equal(eventId, Some("one"))
})

verify("uses one validated input when selecting and initializing an encounter", () => {
  let reads = ref(0)
  let input = defineProperty(
    {"elapsedMs": 1, "kind": "zoneSnapshot", "sequence": 1, "sourceId": sourceId},
    "zoneId",
    {
      "get": () => {
        reads := reads.contents + 1
        reads.contents == 1 ? "86" : "353"
      },
    },
  )
  let result = router.step(make(definitions), input).state
  equal(result.selectedId, Some("a"))
  equal(result.session.zoneId, Some("86"))
  equal(reads.contents, 1)
})
