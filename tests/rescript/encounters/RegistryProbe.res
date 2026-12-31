module Input = CombatInputFixture
type expected = Messages(array<(string, float)>) | Field(string, string) | Timeline
type t = {id: string, lines: array<(float, string)>, at: float, expected: expected}
let actor = name => {Input.id: "40000001", name}
let custom = (id, lines, at, key) => {id, lines, at, expected: Messages([(key, at)])}
let delayed = (id, source, ability, key, delay) =>
  custom(id, [(100., Input.cast(ability, actor(source), None, None))], 100. +. delay, key)
let cast = (id, source, ability, key) => delayed(id, source, ability, key, 0.)
let hit = (id, source, ability, key) =>
  custom(id, [(100., Input.action(ability, actor(source), None))], 100., key)
let shared = (id, at, line, field, value) => {
  id,
  lines: [(at, line)],
  at,
  expected: Field(field, value),
}
let timeline = id => {id, lines: [], at: 100., expected: Timeline}

let verify = (routes, route: RoutedSession.preparedRoute, probe: t, zoneId) => {
  let equal = LogTest.equal
  let sourceId = "registry"
  let routed = ref(EncounterRouter.createPrepared(routes, sourceId, None))
  let encounter = Replay.raw(EncounterScenario.registration(probe.id).encounter)
  let initial = CombatSession.create(encounter, None)
  let direct = ref({
    ...initial,
    encounter: {...initial.encounter, zoneId},
    invocationOffset: route.invocationOffset,
  })
  let alerts = []
  let step = (raw: OrderedInputCodec.source) => {
    let result = RoutedSession.step(routed.contents, Replay.raw(raw))
    routed := result.state
    let active = result.state.sessions->Array.find(item => item.id == probe.id)->Option.getOrThrow
    let frame = active.session
    direct := CombatSession.stepPrepared(direct.contents, result.input)
    equal(result.state.session.contentFailures, [])
    equal(EncounterScenario.running(frame), EncounterScenario.running(direct.contents))
    let observed = EngineComparison.snapshot(frame)
    let other = EngineComparison.snapshot(direct.contents)
    equal(EngineComparison.firstDifference(probe.id, [other], [observed]), None)
    result.state.session.alerts
    ->Array.filter(alert => alert.contentId == Some(probe.id))
    ->Array.forEach(alert => alerts->Array.push((alert.messageKey, alert.dueMs))->ignore)
  }
  step({sourceId, kind: "zoneSnapshot", sequence: 1., elapsedMs: 0., zoneId})
  step({
    sourceId,
    kind: "playerSnapshot",
    sequence: 2.,
    elapsedMs: 0.,
    playerId: "10000001",
    playerName: "Player",
    job: 24,
  })
  let log = (sequence, elapsedMs, line) =>
    step({
      sourceId,
      kind: "log",
      imported: false,
      sequence,
      elapsedMs,
      line: Input.log(sequence, elapsedMs, line).line,
    })
  log(3., 0., "260 104:0:0:0:0")
  log(4., 0., "260 104:0:1:0:1")
  probe.lines->Array.forEachWithIndex(((ms, line), i) => log(5. +. Int.toFloat(i), ms, line))
  let seq = 5. +. Int.toFloat(probe.lines->Array.length)
  step({sourceId, kind: "tick", sequence: seq, elapsedMs: probe.at})
  let frame = direct.contents
  switch probe.expected {
  | Messages(expected) => equal(alerts, expected)
  | Field(field, value) =>
    equal(
      frame.sharedState->Option.flatMap(state => state->Dict.get(field)),
      Some(Replay.raw(value)),
    )
  | Timeline =>
    equal(EncounterScenario.running(frame), Some(true))
    equal(EncounterScenario.observedPhase(frame), Some("fight/main"))
  }
  log(seq +. 1., probe.at +. 100., "Director 21:80000000:4000000F:00:00:00:00")
  if probe.expected == Timeline {
    equal(EncounterScenario.running(direct.contents), Some(false))
  }
}
