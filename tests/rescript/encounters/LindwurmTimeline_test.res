module F = DawntrailTimelineFixture
module Input = CombatInputFixture
module Driver = EncounterDriver
module Record = TimelineRecordingCodec
open F

type observationFixture = {recording: Record.recording}
type variant = {key: string, ability: string, deadlines: array<float>, alternate: float}
type marker = {kind: string, fields: dict<string>}

@module("$project/tests/fixtures/fflogs/r12s-p2-observations.json")
external fixture: observationFixture = "default"
external replayInput: Record.recording => Record.input = "%identity"
@val @scope("Object")
external withPhases: (
  dict<unit>,
  TimelinePlan.timeline,
  {"phases": array<TimelineScopes.phase>},
) => TimelinePlan.timeline = "assign"
external native: SessionTimelineCues.frame => TimelineState.frame = "%identity"

let check = (title, run) => F.check("r12s", title, run)
let registration = registryEntry("r12s")
let plan = sessionDocument("r12s")
let phases = plan->TimelinePlan.scopeDocument->TimelineScopes.phases
let director = dict{"command": "80000027", "data0": "15", "data1": "02", "data2": "330A"}
let idle = () => TimelineRuntime.create(plan, None, None)
let started = () => idle()->combat(0.0)
let signal = (frame, atMs, kind, id) => action(frame, atMs, kind, "Lindwurm", id)
let hit = (frame, atMs, id) => signal(frame, atMs, "Ability", id)
let cast = (frame, atMs, id) => signal(frame, atMs, "StartsUsing", id)
let common = (frame, atMs) => cast(frame, atMs, "B4C3")
let castbar = frame =>
  byName(plan, "Slaughtershed 2 (castbar)", TimelineRuntime.upcoming(frame, 1000.0))

check("recovers from an omitted observed P2 cast start and ignores duplicate entry packets", () => {
  let observations =
    fixture.recording.observations
    ->Array.filter(row =>
      !(row.kind == "StartsUsing" && row.fields->Dict.get("id") == Some("B528"))
    )
    ->Array.flatMap(row => [row, {...row, fields: row.fields}])
  let observed =
    [{Record.atMs: 0.0, kind: "ActorControl", fields: director}]->Array.concat(observations)
  let result = TimelineRecording.replayTimelineRecording(
    plan,
    replayInput({...fixture.recording, observations: observed}),
    None,
  )
  equal(result.frame.phaseId, Some("p2/main"))
  equal(result.phases->Array.map(phase => phase.phaseId), [Some("p2/start"), Some("p2/main")])
  equal(result.events->Array.length > 0, true)
  equal(
    result.events->Array.map(event => event.eventId)->Set.fromArray->Set.size,
    result.events->Array.length,
  )
  equal(result.diagnostics, [])
})

let variants: array<variant> = [
  {
    key: "scourge-left",
    ability: "B4CB",
    deadlines: [21800.0, 21800.0, 47900.0],
    alternate: 27700.0,
  },
  {
    key: "scourge-right",
    ability: "B4CD",
    deadlines: [21800.0, 21800.0, 46300.0],
    alternate: 26100.0,
  },
  {key: "raptor-left", ability: "B4CE", deadlines: [21800.0, 21800.0, 46300.0], alternate: 26100.0},
  {
    key: "raptor-right",
    ability: "B4CC",
    deadlines: [21800.0, 21800.0, 46300.0],
    alternate: 26100.0,
  },
]
let paths =
  variants->Array.flatMap(first =>
    variants->Array.flatMap(second => variants->Array.map(third => (first, second, third)))
  )
check("keeps the reviewed timeline source locations and phases", () => {
  let compiled = registration.encounter.timeline->Option.getOrThrow
  equal(
    TimelineInspection.inspect(Compiled(compiled)).rows->Array.every(row => row.authored.line > 0),
    true,
  )
  equal(phases->Array.length, 22)
})
paths->Array.forEach(((first, second, third)) =>
  check(
    "keeps three independent paths " ++
    first.key ++
    " / " ++
    second.key ++
    " / " ++
    third.key ++ " on logical clocks",
    () => {
      let (frame, _) = [first, second, third]->Array.reduceWithIndex(
        (started(), 342600.0),
        ((frame, selectAt), variant, round) => {
          let selected = hit(frame, selectAt, variant.ability)
          let choice = Int.toString(round + 1)
          let owner = round == 0 ? "opening" : "slaughtershed-" ++ choice
          equal(selected.phaseId, Some("p1/" ++ owner ++ "/dodge-" ++ choice ++ "/" ++ variant.key))
          equal(selected.diagnostics, [])
          let deadline =
            variant.deadlines
            ->Array.get(round)
            ->Option.getOrThrow(~message="Missing pinned deadline fixture")
          let next = advance(selected, selectAt +. deadline)
          let expected =
            round == 2 ? "p1/enrage-cast" : "p1/slaughtershed-" ++ Int.toString(round + 2)
          equal(next.phaseId, Some(expected))
          equal(next.diagnostics, [])
          (next, next.atMs +. 7100.0)
        },
      )
      let impact = advance(frame, frame.atMs +. 9000.0)
      equal(impact.phaseId, Some("p1/enrage-impact"))
      equal(
        impact.cues
        ->Array.filter(cue => cueName(plan, cue) == Some("Refreshing Overkill (Enrage)?"))
        ->Array.length,
        1,
      )
    },
  )
)

variants->Array.forEach(variant =>
  check("lets observed common casts preempt the " ++ variant.key ++ " timed fallback", () => {
    let next = hit(started(), 342600.0, variant.ability)->common(363700.0)
    equal(next.phaseId, Some("p1/slaughtershed-2"))
    equal(castbar(next), Some(3000.0))
    equal(next.diagnostics, [])
  })
)
check(
  "normalizes the second left Scourge fallback to 21.8 seconds while accepting an earlier cast",
  () => {
    let left = started()->advance(364400.0)->hit(371500.0, "B4CB")
    equal(advance(left, 393200.0).phaseId, Some("p1/slaughtershed-2/dodge-2/scourge-left"))
    equal(advance(left, 393300.0).phaseId, Some("p1/slaughtershed-3"))
    equal(common(left, 393250.0).phaseId, Some("p1/slaughtershed-3"))
  },
)
check(
  "previews the common cast before a forcejump and corrects once for its late observation",
  () => {
    let selected = hit(started(), 342600.0, "B4CB")
    equal(castbar(selected), Some(24800.0))
    let late = selected->advance(364400.0)->common(365400.0)
    equal(late.phaseId, Some("p1/slaughtershed-2"))
    equal(castbar(late), Some(3000.0))
    equal(common(late, 365600.0)->castbar, Some(2800.0))
  },
)
check("keeps real alternatives separate from cues when discriminators are absent", () => {
  let second = started()->advance(364400.0)
  let third = advance(second, 393300.0)
  let final = advance(third, 450000.0)
  equal(second.phaseId, Some("p1/slaughtershed-2"))
  equal(third.phaseId, Some("p1/slaughtershed-3"))
  equal(final.phaseId, third.phaseId)
  let alternatives = project(third, 60_000.0, 100).alternatives
  equal(alternatives->Array.length, 4)
  let names = TimelinePlan.byId(plan)
  equal(
    alternatives->Array.every(option =>
      option.rows->Array.some(
        row =>
          names
          ->Map.get(row.eventId)
          ->Option.mapOr(false, event => event.name->String.includes("Enrage")),
      )
    ),
    true,
  )
  equal(
    final.cues->Array.every(cue =>
      !(cue.eventId->String.includes("/preview/")) &&
      !(cue.eventId->String.includes("/dodge-3/scourge-")) &&
      !(cue.eventId->String.includes("/dodge-3/raptor-"))
    ),
    true,
  )
  equal(final.diagnostics, [])
})
[
  (364400.0, "B4D5", 14100.0),
  (364400.0, "B49F", 14500.0),
  (393300.0, "B49F", 14500.0),
]->Array.forEach(((origin, id, offset)) =>
  check("keeps the nominal recovery anchor at " ++ Float.toString(origin) ++ " for " ++ id, () => {
    let parent = started()->advance(origin)
    let corrected = hit(parent, origin +. offset +. 200.0, id)
    equal(corrected.phaseId, parent.phaseId)
    let first = project(corrected, 60_000.0, 100).alternatives->Array.get(0)
    equal(first->Option.map(option => option.atMs), Some(origin +. 7100.0 +. 200.0))
    equal(corrected.diagnostics, [])
  })
)
variants->Array.forEach(variant =>
  check("selects the alternate enrage from the third " ++ variant.key ++ " path", () => {
    let baseline = started()->advance(364400.0)->advance(393300.0)
    let selected = hit(baseline, 400400.0, variant.ability)
    let alternate = cast(selected, 400400.0 +. variant.alternate, "B2C7")
    equal(alternate.phaseId, Some("p1/enrage-alt"))
    let enrage = advance(alternate, alternate.atMs +. 101200.0)
    equal(enrage.phaseId, Some("p1/enrage-cast"))
    equal(enrage.diagnostics, [])
  })
)

let verifiedInput = (line, elapsedMs, extra, phaseId) => {
  let input =
    [
      Driver.wire(Input.zone(1.0, 0.0, "52F")),
      Driver.wire(Input.log(2.0, 0.0, "260 104:0:0:1:1")),
      Driver.wire(Input.log(3.0, 0.0, "260 104:0:1:0:1")),
      Driver.wire(Input.log(4.0, elapsedMs, line)),
    ]->Array.concat(extra)
  let current = Driver.runEncounter(
    EncounterCompiler.unknown(registration.encounter),
    input,
    None,
    None,
  ).session
  let frame = TimelineFixture.requireSessionFrame(current)
  equal(frame.phaseId, Some(phaseId))
  equal(frame.diagnostics, [])
  equal(current.contentFailures, [])
  frame
}
[
  "Director 21:80034E6C:80000027:15:02:330A:00",
  "AddCombatant 03:400000AB:Lindschrat:00:64:0000:00::14380:19200:1:1:0:0:0:0:100:100:0:0",
  "03|2026-11-09T00:00:00.000Z|400000AB|Lindschrat|00|64|00000000|00||14380|19200|1|1|0|0|0|0|100|100|0|0|0123456789ABCDEF",
]->Array.forEach(line =>
  check("enters P2 from an observed P1 pull through production input " ++ line, () => {
    let frame = verifiedInput(line, 0.0, [Driver.wire(Input.tick(5.0, 15200.0))], "p2/main")
    equal(frame.atMs, 15200.0)
  })
)
[
  "Director 21:80034E6C:80000027:10:02:330A:00",
  "Director 21:80034E6C:80000027:15:03:330A:00",
  "Director 21:80034E6C:80000027:15:02:FFFF:00",
  "AddCombatant 03:400000AB:Lindschrat:00:64:0000:00::123:19200:1:1:0:0:0:0:100:100:0:0",
  "AddCombatant 03:400000AB:Lindschrat:00:64:000000CD:00::14380:19200:1:1:0:0:0:0:100:100:0:0",
]->Array.forEach(line =>
  check("ignores a non-transition packet during P1: " ++ line, () =>
    verifiedInput(line, 100.0, [], "p1/opening")->ignore
  )
)

let markers: array<marker> = [
  {kind: "ActorControl", fields: director},
  {
    kind: "AddedCombatant",
    fields: dict{
      "name": "Lindschrat",
      "npcNameId": "14380",
      "job": "00",
      "level": "64",
      "ownerId": "0000",
      "worldId": "00",
    },
  },
]
markers->Array.forEach(marker =>
  check(
    "accepts the source P2 markers from every P1 phase without restarting P2: " ++ marker.kind,
    () => {
      let sources = phases->Array.filter(phase => phase.id->String.startsWith("p1/"))
      equal(sources->Array.length > 0, true)
      sources->Array.forEach(
        phase => {
          // Use a test entry to give each real P1 phase its own active clock.
          let entry: TimelineScopes.signal = {
            beforeMs: 2500.0,
            kind: "Ability",
            atMs: None,
            from: Some("p1/opening"),
            resumeAtMs: None,
            fields: dict{"id": TimelineScopes.Literal({values: ["TEST_ENTRY"]})},
          }
          let withEntry =
            phases->Array.map(
              candidate =>
                candidate.id == phase.id
                  ? {...candidate, enter: candidate.enter->Array.concat([entry])}
                  : candidate,
            )
          let fixture = withPhases(Dict.make(), plan, {"phases": withEntry})
          let baseline = TimelineRuntime.create(fixture, None, None)->combat(0.0)
          let active = TimelineFixture.observe(baseline, 100.0, "Ability", dict{"id": "TEST_ENTRY"})
          equal(active.phaseId, Some(phase.id))
          let entered = TimelineFixture.observe(active, 1000.0, marker.kind, marker.fields)
          equal(entered.phaseId, Some("p2/start"))
          let running = advance(entered, 20000.0)
          let repeated = TimelineFixture.observe(running, 21000.0, marker.kind, marker.fields)
          equal(repeated.phaseId, Some("p2/main"))
          equal(repeated.clocks, running.clocks)
          equal(repeated.diagnostics, [])
        },
      )
    },
  )
)
[("StartsUsing", "p2/opening-cast"), ("Ability", "p2/main")]->Array.forEach(((kind, phase)) =>
  check(
    "recovers a missing P2 transition at " ++ kind ++ " and ignores later repeated anchors",
    () => {
      let recovered = signal(started(), 1000.0, kind, "B528")
      equal(recovered.phaseId, Some(phase))
      let repeated = recovered->advance(20000.0)->combat(21000.0)
      let late = signal(repeated, 22000.0, kind, "B528")
      equal(late.phaseId, Some("p2/main"))
      equal(late.diagnostics->Array.filter(entry => entry.kind == TimelineState.Ambiguous), [])
    },
  )
)
check("finishes P2 predictions without a virtual fifty-minute wait and clears them on wipe", () => {
  let transition = TimelineFixture.observe(idle(), 0.0, "ActorControl", director)
  let final = transition->hit(15200.0, "B528")->advance(551800.0)
  equal(
    final.cues->Array.some(cue => cueName(plan, cue) == Some("Arcadian Hell (Boss Enrage)")),
    true,
  )
  equal(final.diagnostics, [])
  let wiped = wipe(final, 552200.0)
  equal(TimelineRuntime.upcoming(wiped, 1000.0), [])
  equal(wiped.phaseId, None)
})
