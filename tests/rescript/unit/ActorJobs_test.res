module World = WorldState
let equal = LogTest.equal
let matches = (actual, expected) => actual->Vitest.expect->Vitest.matches(expected)
external raw: 'value => unknown = "%identity"

type action =
  | Log(string)
  | OverlayEvent(string)
  | Tick
  | Reset
  | SourceLost
  | RosterUnavailable

let id = "10000001"
let otherId = "10000002"
let sourceId = "actor-jobs"
let log = line => Log(line)
let stats = job =>
  log(
    "PlayerStats 0C:" ++
    Int.toString(
      job,
    ) ++ ":5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:DEADBEEF",
  )
let memory = (change, ~fields="", ~actorId=id, ()) => log(`261 105:${change}:${actorId}${fields}`)
let add = job => memory("Add", ~fields=":Job:" ++ Int.toString(job), ())
let change = job => memory("Change", ~fields=":Job:" ++ Int.toString(job), ())
let remove = memory("Remove", ())

@val @scope("JSON") external stringify: 'value => string = "stringify"
@val external parseInt: (string, int) => float = "parseInt"
@val external error: unknown = "Error"
@send external throws: (Vitest.matcher, unknown) => unit = "toThrow"

let roster = members => OverlayEvent(
  stringify({
    "type": "PartyChanged",
    "partyInfo": {
      "allianceFlags": 0,
      "currentPartyFlags": 0,
      "memberCount": members->Array.length,
      "partyId": 0,
      "partyId_2": 0,
      "partyLeaderIndex": 0,
    },
    "party": members->Array.map(((id, job)) => {
      {
        "id": id,
        "job": job,
        "objectId": parseInt(id, 16),
        "name": "Player",
        "worldId": 1,
        "level": 100,
        "inParty": false,
        "contentId": 0,
        "flags": 1,
        "territoryType": 134,
        "partyType": "AllianceB",
      }
    }),
  }),
)
let receipt = (at, sequence, kind) =>
  {"sourceId": sourceId, "kind": kind, "elapsedMs": at, "sequence": sequence}
let input = (action, index) => {
  let at = index + 1
  let sequence = index + 2
  switch action {
  | Log(line) =>
    raw({
      "sourceId": sourceId,
      "kind": "log",
      "imported": false,
      "elapsedMs": at,
      "sequence": sequence,
      "line": "[12:00:00.000] " ++ line,
    })
  | OverlayEvent(payload) =>
    raw({
      "sourceId": sourceId,
      "kind": "overlayEvent",
      "imported": false,
      "elapsedMs": at,
      "sequence": sequence,
      "payload": payload,
    })
  | Tick => raw(receipt(at, sequence, "tick"))
  | Reset => raw(receipt(at, sequence, "reset"))
  | SourceLost => raw(receipt(at, sequence, "sourceLost"))
  | RosterUnavailable => raw(receipt(at, sequence, "partyRosterUnavailable"))
  }
}
let run = actions =>
  Replay.runOrdered(
    raw({"zoneId": "86"}),
    sourceId,
    [
      raw({
        "kind": "zoneSnapshot",
        "zoneId": "86",
        "sourceId": sourceId,
        "elapsedMs": 0,
        "sequence": 1,
      }),
    ]->Array.concat(actions->Array.mapWithIndex(input)),
    None,
  )
let viewAt = (run: Replay.orderedRun, index) => {
  let session = (run.frames[index + 1]->Option.getOrThrow).state.session
  World.queries(session.world, session.elapsedMs, None)
}
let views = (run: Replay.orderedRun) =>
  run.frames
  ->Array.slice(~start=1)
  ->Array.map(frame =>
    World.queries(frame.state.session.world, frame.state.session.elapsedMs, None)
  )
let actor = (run, index, id) => viewAt(run, index).actor(Some(id))
let local = (run, index) => viewAt(run, index).player
let other = (run, index) => actor(run, index, otherId)
let primary = (run, index) => actor(run, index, id)
let job = (actor: ActorView.t) => actor.job(None)
let jobAt = (run, index) => job(primary(run, index))
let kind = (value: ActorView.job) =>
  switch value {
  | Unobserved(_) => "unobserved"
  | Available(_) => "available"
  | Stale(_) => "stale"
  }
let jobKinds = (run, age) => views(run)->Array.map(view => kind(view.actor(Some(id)).job(age)))
let generations = run => views(run)->Array.map(view => view.actor(Some(id)).generation)
let records = (run: Replay.orderedRun) =>
  World.jobs(run.current.session.world).records->Dict.keysToArray
let unknownJob = {"kind": "unobserved"}

Vitest.verify("reads roles without inventing missing, expired or unknown job evidence", () => {
  let result = run([roster([(id, 19)]), Tick, change(255), remove])
  equal(primary(result, 0).role(None), Some("tank"))
  equal(primary(result, 1).role(Some(0.0)), None)
  equal(primary(result, 1).role(None), Some("tank"))
  equal(primary(result, 2).role(None), None)
  equal(primary(result, 3).role(None), None)
  equal(other(result, 0).role(None), None)
  equal(primary(result, 0).role(None), Some("tank"))
})

["0", "E0000000"]->Array.forEach(sentinel => {
  Vitest.verify(`retains known jobs when several roster members share sentinel ${sentinel}`, () => {
    let result = run([roster([(id, 19), (sentinel, 24), (sentinel, 23)])])
    let view = viewAt(result, 0)
    equal(primary(result, 0).isRole("tank", None), true)
    equal(job(actor(result, 0, sentinel)), unknownJob)
    equal((view.partyRoster()->Option.getOrThrow).event.party->Array.length, 3)
    equal(view.jobDiagnostics(), [])
  })
})

Vitest.verify(
  "updates a roster batch without mutating older views or independent observations",
  () => {
    let result = run([
      roster([(id, 19), (otherId, 24)]),
      memory("Change", ~fields=":Job:23", ~actorId=otherId, ()),
      roster([(id, 40), ("10000003", 43)]),
    ])
    equal(primary(result, 0).isRole("tank", None), true)
    equal(primary(result, 2).isRole("healer", None), true)
    equal(primary(result, 2).generation, primary(result, 0).generation)
    equal(other(result, 2).hasCapability("cleanse", None), true)
    equal(actor(result, 2, "10000003").isCategory("melee", None), true)
  },
)

Vitest.verify("decodes 03 hex and 261 decimal without changing raw observations", () => {
  let result = run([log(`AddCombatant 03:${id}:Actor:24::::::::::0::::::0`), change(24)])
  matches(
    [jobAt(result, 0), jobAt(result, 1)],
    [
      {
        "kind": "available",
        "observation": {"job": 36, "source": "addedCombatant"},
        "definition": {"abbreviation": "BLU"},
      },
      {
        "kind": "available",
        "observation": {"job": 24, "source": "combatantMemory"},
        "definition": {"abbreviation": "WHM"},
      },
    ],
  )
  matches((result.frames[1]->Option.getOrThrow).state.session.logEvent, {"job": "24"})
})

Vitest.verify("does not refresh job evidence for an unrelated delta or tick", () => {
  let result = run([add(23), memory("Change", ~fields=":PosX:5", ()), Tick])
  equal(jobKinds(result, Some(0.0)), ["available", "stale", "stale"])
  matches(jobAt(result, 2), {"ageMs": 2, "observation": {"sequence": 2}})
  equal(primary(result, 2).hasCapability("cleanse", Some(0.0)), false)
  equal(primary(result, 2).hasCapability("cleanse", None), true)
})

Vitest.verify("keeps generation through a job change, but replaces it on every Add", () => {
  let result = run([add(19), change(24), memory("Add", ()), change(23), add(23)])
  equal(generations(result), [Some(2.0), Some(2.0), Some(4.0), Some(4.0), Some(6.0)])
  equal(jobAt(result, 2), unknownJob)
  equal(primary(result, 0).isRole("tank", None), true)
})

Vitest.verify("ignores Job on Remove and starts a new generation on reobservation", () => {
  let result = run([add(19), memory("Remove", ~fields=":Job:24", ()), change(23)])
  equal(generations(result), [Some(2.0), None, Some(4.0)])
  equal(jobAt(result, 1), unknownJob)
  equal(records(result), [id])
})

[("empty roster", roster([])), ("unavailable roster", RosterUnavailable)]->Array.forEach(((
  label,
  withdrawal,
)) => {
  Vitest.verify(`retains lifecycle identity after roster job withdrawal (${label})`, () => {
    let result = run([remove, roster([(id, 19)]), withdrawal])
    equal(generations(result), [None, Some(3.0), Some(3.0)])
    equal(jobAt(result, 2), unknownJob)
    equal(
      primary(result, 2).matchesReference(Null.make({ActorView.id, generation: Null.null})),
      false,
    )
  })
})

[":Job:", ":Job:256", ":Job:-1", ":Job:1A", ":Job:19:Job:24"]->Array.forEach(fields => {
  Vitest.verify(`withdraws ambiguous Job fields ${fields} and reports the receipt`, () => {
    let result = run([add(19), memory("Change", ~fields, ())])
    equal(jobAt(result, 1), unknownJob)
    matches(
      viewAt(result, 1).jobDiagnostics(),
      [
        {
          "actorId": id,
          "sequence": 3,
          "reason": "Invalid or duplicate actor Job field",
        },
      ],
    )
  })
})

Vitest.verify("does not resurrect an older job after the latest roster source disappears", () => {
  let result = run([add(19), roster([(id, 24)]), RosterUnavailable])
  equal(
    views(result)->Array.map(view => view.actor(Some(id)).isRole("tank", None)),
    [true, false, false],
  )
  equal(jobAt(result, 2), unknownJob)
})

Vitest.verify(
  "withdraws omitted roster members while retaining a newer independent observation",
  () => {
    let result = run([
      roster([(id, 24), (otherId, 19)]),
      memory("Change", ~fields=":Job:23", ~actorId=otherId, ()),
      roster([]),
      RosterUnavailable,
    ])
    equal(jobAt(result, 2), unknownJob)
    matches(job(other(result, 3)), {"observation": {"job": 23, "source": "combatantMemory"}})
  },
)

[
  ("duplicate actor", [(id, 19), (id, 24)]),
  ("oversized ID", [("100000001", 19)]),
  ("invalid job", [(id, 256)]),
]->Array.forEach(((label, members)) => {
  Vitest.verify(
    `withdraws invalid rosters without erasing independent actor jobs (${label})`,
    () => {
      let result = run([
        roster([(id, 19)]),
        memory("Add", ~fields=":Job:23", ~actorId=otherId, ()),
        roster(members),
      ])
      equal(jobAt(result, 2), unknownJob)
      equal(other(result, 2).hasCapability("cleanse", None), true)
      equal(viewAt(result, 2).jobDiagnostics()->Array.length, 1)
      equal(viewAt(result, 2).partyRoster(), None)
    },
  )
})

Vitest.verify("retains observed zero and unknown IDs without inventing known definitions", () => {
  let result = run([add(0), change(255)])
  matches(
    [jobAt(result, 0), jobAt(result, 1)],
    [
      {"kind": "available", "observation": {"job": 0}, "definition": None},
      {"kind": "available", "observation": {"job": 255}, "definition": None},
    ],
  )
  equal(
    views(result)->Array.map(view => view.actor(Some(id)).hasCapability("stun", None)),
    [false, false],
  )
})

Vitest.verify("normalizes actor identity, keeps queries pure, and rejects authored names", () => {
  let result = run([memory("Add", ~fields=":Job:43", ~actorId="000000AB", ())])
  equal(actor(result, 0, "ab").isCategory("melee", None), true)
  equal(actor(result, 0, "000000ab").hasCapability("feint", None), false)
  equal(job(actor(result, 0, "10000099")), unknownJob)
  equal(actor(result, 0, "E0000000").id, None)
  (() => actor(result, 0, "Player Name"))->Vitest.expect->throws(error)
  equal(records(result), ["000000AB"])
})

Vitest.verify("keeps unbound PlayerStats local and clears them on identity establishment", () => {
  let result = run([stats(23), log(`ChangePrimaryPlayer 02:${id}:Player`), stats(24)])
  equal(local(result, 0).hasCapability("cleanse", None), true)
  equal(local(result, 0).id, None)
  equal(jobAt(result, 0), unknownJob)
  equal(job(local(result, 1)), unknownJob)
  equal(job(local(result, 2)), jobAt(result, 2))
})

Vitest.verify(
  "retains scene observations on first identity but clears jobs on replacement or loss",
  () => {
    let result = run([
      add(19),
      log(`ChangePrimaryPlayer 02:${id}:Player`),
      log(`ChangePrimaryPlayer 02:${id}:Renamed`),
      log(`ChangePrimaryPlayer 02:${otherId}:Other`),
      add(23),
      log("ChangePrimaryPlayer 02:E0000000:"),
    ])
    equal(local(result, 1).isRole("tank", None), true)
    equal(local(result, 2).isRole("tank", None), true)
    equal(jobAt(result, 3), unknownJob)
    equal(jobAt(result, 5), unknownJob)
  },
)

Vitest.verify(
  "projects roster and memory job changes into the same session role used by responses",
  () => {
    let result = run([
      log(`ChangePrimaryPlayer 02:${id}:Player`),
      stats(19),
      roster([(id, 24)]),
      change(8),
      remove,
    ])
    let roles =
      result.frames
      ->Array.slice(~start=2)
      ->Array.map(frame => (frame.state.session.job, frame.state.session.role))
    equal(
      roles,
      [(Some(19), Some("tank")), (Some(24), Some("healer")), (Some(8), None), (None, None)],
    )
  },
)

Vitest.verify(
  "preserves fight-reset evidence but clears it on explicit reentry and source loss",
  () => {
    let result = run([add(23), Reset, log("Territory 01:86:Summerford"), add(24), SourceLost])
    equal(
      jobKinds(result, None),
      ["available", "available", "unobserved", "available", "unobserved"],
    )
  },
)

Vitest.verify("clears actor evidence on a live input sequence gap", () => {
  let result = run([add(23)])
  let lost = InputAdapter.step(result.current, raw(receipt(10, 4, "tick")))
  equal(lost.outcome, InputAdapter.Discontinuity)
  equal(job(World.queries(lost.state.session.world, 10.0, None).actor(Some(id))), unknownJob)
})
