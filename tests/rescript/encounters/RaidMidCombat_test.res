open EncounterTimelineScenario

type sample = {id: string, ability: string, sources: array<string>, phase: string, offsetMs: float}
type raid = {...sample, encounter: SessionFrame.encounter, document: TimelinePlan.timeline}
@new external pattern: (string, string) => RegExp.t = "RegExp"

let cases: array<sample> = [
  {
    id: "dt-raid-r11n",
    ability: "B3DA",
    sources: ["The Tyrant"],
    phase: "fight/main",
    offsetMs: 236800.0,
  },
  {
    id: "dt-raid-r10n",
    ability: "B5A1",
    sources: ["Red Hot"],
    phase: "fight/main",
    offsetMs: 156800.0,
  },
  {
    id: "dt-raid-r4n",
    ability: "92AD",
    sources: ["Wicked Thunder"],
    phase: "fight/main",
    offsetMs: 101400.0,
  },
  {
    id: "dt-raid-r3s",
    ability: "9427",
    sources: ["Brute Bomber"],
    phase: "fight/main",
    offsetMs: 370800.0,
  },
  {
    id: "dt-raid-r3n",
    ability: "93BE",
    sources: ["Brute Bomber"],
    phase: "fight/main",
    offsetMs: 165700.0,
  },
  {
    id: "dt-raid-r9s",
    ability: "B3A0",
    sources: ["Vamp Fatale"],
    phase: "fight/ending",
    offsetMs: 9000.0,
  },
  {
    id: "dt-raid-r10s",
    ability: "B381",
    sources: ["Red Hot"],
    phase: "fight/main",
    offsetMs: 244800.0,
  },
  {
    id: "dt-raid-r11s",
    ability: "B434",
    sources: ["The Tyrant"],
    phase: "fight/charybdistopia-onward",
    offsetMs: 118200.0,
  },
  {
    id: "dt-raid-r12s",
    ability: "B505",
    sources: ["Lindwurm", "Lindschrat"],
    phase: "p2/main",
    offsetMs: 168100.0,
  },
  {
    id: "dt-raid-r2n",
    ability: "917A",
    sources: ["Honey B. Lovely"],
    phase: "fight/main",
    offsetMs: 88100.0,
  },
  {
    id: "dt-raid-r2s",
    ability: "9C25",
    sources: ["Honey B. Lovely"],
    phase: "fight/main",
    offsetMs: 247600.0,
  },
]
let raids = cases->Array.map((sample): raid => {
  let encounter = CombatSession.create(registration(sample.id).encounter, None).encounter
  let document =
    encounter.timeline
    ->Option.getOrThrow(~message="Missing timeline " ++ sample.id)
    ->TimelineDocument.sourceValue
    ->TimelineDocument.read
  {
    id: sample.id,
    ability: sample.ability,
    sources: sample.sources,
    phase: sample.phase,
    offsetMs: sample.offsetMs,
    encounter,
    document,
  }
})
let zone = (raid: raid) => Driver.wire(Input.zone(1.0, 0.0, raid.encounter.zoneId))
let run = (raid: raid, inputs, source) =>
  Driver.runEncounter(Replay.raw(raid.encounter), inputs, source, None)
let log = (sequence, elapsedMs, text) => Driver.wire(Input.log(sequence, elapsedMs, text))
let frame = state => timelineFrame(state)->Option.getOrThrow(~message="Missing raid timeline")

raids->Array.forEach(raid => {
  check(
    "mid-combat",
    `waits, recovers and resets through the ordered input adapter for ${raid.id}`,
    () => {
      let fight = run(
        raid,
        [zone(raid), log(2.0, 0.0, "260 104:0:1:1:1"), Driver.wire(Input.tick(3.0, 10000.0))],
        Some("late-connection"),
      )
      equal(
        CombatSession.display(fight.session),
        [TimelineDisplay.WaitingRow({id: "awaiting-sync"})],
      )
      equal(fight.session.alerts, [])
      let hit = Input.action(raid.ability, {id: "40000001", name: at(raid.sources, 0)}, None)
      let recovered = frame(fight.log(11000.0, hit))
      equal(recovered.phaseId, Some(raid.phase))
      equal(recovered.awaitingSync, false)
      equal(
        recovered.clocks->Array.some(
          clock => clock.TimelineState.originMs == 11000.0 -. raid.offsetMs,
        ),
        true,
      )
      partial(
        frame(fight.log(11001.0, hit)),
        {"serial": recovered.serial, "generation": recovered.generation},
      )
      fight.next(Driver.wire({"kind": "sourceLost", "elapsedMs": 12000.0}))->ignore
      equal(CombatSession.display(fight.session), [])
      equal(running(fight.session), Some(false))
    },
  )
  check(
    "mid-combat",
    `starts a known pull and rejects an unavailable-state transition for ${raid.id}`,
    () => {
      let idle = log(2.0, 0.0, "260 104:0:0:1:1")
      let started =
        run(raid, [zone(raid), idle, log(3.0, 100.0, "260 104:0:1:0:1")], None).session->frame
      equal(started.running, true)
      equal(started.awaitingSync, false)
      let unknown =
        run(
          raid,
          [
            zone(raid),
            idle,
            Driver.wire({"kind": "combatStateUnavailable", "sequence": 3.0, "elapsedMs": 50.0}),
            log(4.0, 100.0, "260 104:0:1:0:1"),
          ],
          None,
        ).session->frame
      equal(unknown.running, false)
      equal(unknown.awaitingSync, true)
    },
  )
})

let values = (selector: TimelineScopes.condition) =>
  switch selector {
  | Literal({values}) | Regex({values}) => values
  }
let chooseSource = (raid: raid, selector) =>
  raid.sources->Array.find(name =>
    switch selector {
    | TimelineScopes.Literal({values}) => values->Array.includes(name)
    | TimelineScopes.Regex({values, ?ignoreCase}) =>
      values->Array.some(text =>
        pattern(text, ignoreCase == Some(true) ? "i" : "")->RegExp.test(name)
      )
    }
  )
let fieldsFor = (raid, id, fields) =>
  fields
  ->Dict.toArray
  ->Array.map(((key, selector)) => {
    let value = if key == "source" {
      let found = chooseSource(raid, selector)
      equal(found->Option.isSome, true)
      found->Option.getOrThrow(~message=`Missing source fixture for ${raid.id} ${id}`)
    } else {
      at(values(selector), 0)
    }
    (key, value)
  })
  ->Dict.fromArray

raids->Array.forEach(raid =>
  check(
    "mid-combat",
    `recovers every authored ability anchor without replaying past cues for ${raid.id}`,
    () => {
      let checked = ref(0)
      let bindings =
        TimelinePlan.definitions(raid.document)
        ->Array.filter(
          event => !event.TimelineScopes.shared && !event.selected && event.atMs >= 1000.0,
        )
        ->Array.map(
          event =>
            Replay.raw({
              "id": event.id,
              "beforeMs": 1000.0,
              "on": {"kind": "timelineCue", "eventId": event.id},
            }),
        )
      let phases = raid.document->TimelinePlan.scopeDocument->TimelineScopes.phases
      phases->Array.forEach(
        phase =>
          phase.TimelineScopes.enter->Array.forEach(
            entry =>
              switch (entry.TimelineScopes.resumeAtMs, entry.fields->Dict.get("id")) {
              | (Some(resume), Some(TimelineScopes.Literal({values: ids}))) =>
                let id = at(ids, 0)
                let fields = fieldsFor(raid, id, entry.fields)
                let syncs =
                  phase.syncs
                  ->Array.map(sync => sync.TimelineScopes.signal)
                  ->Array.concat(phase.events->Array.flatMap(event => event.TimelineScopes.syncs))
                equal(
                  resume == 0.0 ||
                    syncs->Array.some(
                      sync =>
                        sync.TimelineScopes.kind == entry.kind &&
                        sync.atMs == Some(resume) &&
                        sync.fields
                        ->Dict.get("id")
                        ->Option.mapOr(false, condition => values(condition)->Array.includes(id)),
                    ),
                  true,
                )
                let initial = TimelineRuntime.create(raid.document, Some(bindings), None)
                let frame = TimelineReplay.advance(initial, 10000.0, Some(entry.kind), Some(fields))
                equal(frame.phaseId, Some(phase.id))
                equal(frame.timelineError, None)
                equal(frame.cues->Array.every(cue => cue.TimelineState.atMs >= 10000.0), true)
                let repeated = TimelineReplay.advance(
                  frame,
                  10001.0,
                  Some(entry.kind),
                  Some(fields),
                )
                equal(repeated.serial, frame.serial)
                equal(repeated.generation, frame.generation)
                equal(repeated.cues, [])
                let rows = TimelineDisplay.display(frame, None)
                equal(rows->Array.some(row => TimelineDisplay.kind(row) == "event"), true)
                checked := checked.contents + 1
              | _ => ()
              },
          ),
      )
      equal(checked.contents > 0, true)
    },
  )
)

["B528", "B4D7", "B4D8", "B509", "BBE2"]->Array.forEach(id =>
  check("mid-combat", `does not use repeated R12S ability ${id} to start a timeline`, () => {
    let raid = raids->Array.find(sample => sample.id == "dt-raid-r12s")->Option.getOrThrow
    let boss: Input.actor = {id: "40000001", name: "Lindwurm"}
    let result = run(
      raid,
      [
        zone(raid),
        log(2.0, 0.0, "260 104:0:1:1:1"),
        log(3.0, 1000.0, Input.cast(id, boss, None, None)),
        log(4.0, 5000.0, Input.action(id, boss, None)),
      ],
      None,
    )
    equal(frame(result.session).awaitingSync, true)
    equal(frame(result.session).phaseId, None)
  })
)
