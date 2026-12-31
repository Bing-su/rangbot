open EngineReference
let equal = LogTest.equal
let test = Vitest.verify

let byakko = "dt-trial-byakko-un"
let wipe = "Director 21:80000000:4000000F:00:00:00:00"
let stake = (index, time) =>
  Input.log(index, time, Input.cast("9C03", {id: "40000001", name: "Byakko"}, None, None))
let count = (frame: SessionFrame.t, expected) =>
  EncounterScenario.partial(
    frame.alerts,
    [{"messageKey": "stackNumber", "values": {"num": expected}}],
  )

test("a retained pull branches at the same deadline into admission, expiry or wipe", () => {
  let start = CombatSession.create(
    Replay.raw(EncounterScenario.registration(byakko).encounter),
    None,
  )
  let step = (before, event) => CombatSession.step(before, Replay.raw(event))
  let first = step(step(start, Input.zone(1., 0., "4D7")), stake(2., 1000.))
  count(first, 1.)
  let before = snapshot(first)
  let second = step(first, stake(3., 21000.))
  count(second, 2.)
  let expired = step(second, Input.tick(4., 21000.))
  count(step(expired, stake(5., 22000.)), 1.)
  let reset = step(first, Input.log(3., 21000., wipe))
  equal(reset.logRuleTasks, [])
  equal(InstanceStore.size(reset.logRuleState), 0)
  count(step(reset, stake(4., 22000.)), 1.)
  count(step(first, stake(3., 21001.)), 1.)
  equal(EngineComparison.firstDifference(byakko, [before], [snapshot(first)]), None)
})
let pull = () => {
  let boss: Input.actor = {id: "40000001", name: "Byakko"}
  let start = "260|2026-11-03T12:00:00+09:00|0|1|0|1|0123456789abcdef"
  let hit = (i, ms, id) => Driver.wire(Input.log(i, ms, Input.action(id, boss, None)))
  let log = (i, ms, line) => Driver.wire(Input.log(i, ms, line))
  let tick = (i, ms) => Driver.wire(Input.tick(i, ms))
  [
    zone("4D7"),
    log(2., 10., "260|2026-11-03T12:00:00+09:00|0|0|0|0|0123456789abcdef"),
    log(3., 100., start),
    hit(4., 11000., "9BFD"),
    Driver.wire(stake(5., 32000.)),
    Driver.wire(stake(6., 42000.)),
    tick(7., 52000.),
    hit(8., 250200., "9C22"),
    tick(9., 260200.),
    hit(10., 451600., "9C1F"),
    hit(11., 680300., "9BFD"),
    hit(12., 696400., "9C21"),
    log(13., 697000., wipe),
    log(14., 698000., "260|2026-11-03T12:00:00+09:00|0|0|0|1|0123456789abcdef"),
    log(15., 700000., start),
    Driver.wire(stake(16., 732000.)),
  ]
}

test("Byakko through enrage, wipe and second pull across live input, replay and seek", () => {
  let inputs = pull()
  let scenario = {id: byakko, name: "enrage", inputs}
  let encounter = Replay.raw(EncounterScenario.registration(byakko).encounter)
  let sourceId = "pulls"
  let live = ref(InputAdapter.create(encounter, sourceId, None))
  let direct = replay(scenario)
  let ordered = inputs->Array.mapWithIndex((input, index) => {
    let raw = Driver.send(live.contents, sourceId, input)
    let result = InputAdapter.step(live.contents, raw)
    live := result.state
    equal(result.outcome, InputAdapter.Processed)
    equal(
      EngineComparison.firstDifference(
        byakko,
        [snapshot(direct[index]->Option.getOrThrow)],
        [snapshot(result.state.session)],
      ),
      None,
    )
    ZodSchema.parse(OrderedInputCodec.inputProtocol, raw)
  })
  let route: EncounterRouter.route = {id: byakko, encounter}
  let routed = Replay.runRouted([route], sourceId, ordered, None)
  let collector = ReplayTimeline.collectReplayTimeline(Replay.recordedInputs({inputs: ordered}))
  routed.frames->Array.forEach(frame => collector.append(frame.state, frame.input.elapsedMs))
  let cursor = (collector.finish()->Option.getOrThrow).createCursor()
  let at = time => cursor.seek(time)
  count(at(732000.).session, 1.)
  count(at(42000.).session, 2.)
  let early = at(100.)
  let preview = EncounterRouter.router.timeline(early, Some({atMs: 5000.}))
  equal(preview.upcoming->Array.length > 0, true)
  equal(early.session.elapsedMs, 100.)
  EncounterScenario.partial(at(260200.).session.alerts, [{"messageKey": "global.bigAoe"}])
  equal(at(697000.).session.logRuleTasks, [])
  count(at(732000.).session, 1.)
})

test("one blast occurrence retains its prefix across two different final charges", () => {
  let id = "dt-raid-r4n"
  let start = CombatSession.create(Replay.raw(EncounterScenario.registration(id).encounter), None)
  let step = (before, event) => CombatSession.step(before, Replay.raw(event))
  let prefix =
    [
      zone("4CF"),
      cast(2., 1000., "92AD", "Wicked Thunder"),
      blast(3., "2D3"),
      blast(4., "2D4"),
    ]->Array.reduce(start, step)
  let memory = (frame: SessionFrame.t) => {
    let key = RuleTask.stateKey("blast-sequence", frame.mechanicOwner->Option.getOrThrow, None)
    (InstanceStore.get(frame.logRuleState, key)->Option.getOrThrow).localState
  }
  let hit = (frame, i) =>
    step(frame, Driver.wire(Input.log(i, i *. 1200., Input.action("92AF", thunder, None))))
  [("2D3", "S", "alert"), ("2D4", "N", "info")]->Array.forEach(((last, dir, severity)) => {
    let fired = step(prefix, blast(5., last))
    EncounterScenario.partial(
      fired.alerts,
      [{"messageKey": "sequence3", "values": {"dir1": "S", "dir2": "N", "dir3": dir}}],
    )
    let first = hit(fired, 6.)
    EncounterScenario.partial(first.alerts, [{"messageKey": "global.dirN", "severity": "alert"}])
    equal(memory(first), Replay.raw(R4nBlasts.Firing(["N", dir])))
    let second = hit(first, 7.)
    EncounterScenario.partial(
      second.alerts,
      [{"messageKey": "global.dir" ++ dir, "severity": severity}],
    )
    equal(memory(hit(second, 8.)), Replay.raw(R4nBlasts.Idle))
    equal(memory(prefix), Replay.raw(R4nBlasts.Collecting(R4nBlasts.triple, ["S", "N"])))
    equal(prefix.alerts, [])
  })
})
