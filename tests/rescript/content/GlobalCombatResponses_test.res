module World = WorldState
module Input = CombatInputFixture
let library = Responses.responses
let jobs = JobIds.jobIds
let equal = LogTest.equal
let partial = EncounterScenario.partial
let at = EncounterScenario.at
let test = Vitest.verify
let receipt: WorldLog.receipt = {elapsedMs: 0.0, sequence: 1.0}
let observed = World.observePlayer(
  World.empty,
  Some("10000001"),
  {elapsedMs: 0.0, sequence: Some(1.0)},
)
let initial = World.queries(World.empty, 0.0, None)
let queries = state => World.queries(state, 0.0, None)
let local = job =>
  job
  ->Option.mapOr(observed, job => World.observeLocalJob(observed, job, receipt, PlayerStats))
  ->queries
let context: Responses.context<Responses.target> = {
  event: {sourceId: "40000001", targetId: "10000002", target: "Other Player"},
  world: initial,
}
let source: Responses.source = {source: "Enemy"}
let opposing = (world, targetId, target): Responses.context<Responses.target> => {
  world,
  event: {...context.event, targetId, target},
}
let neutral: Responses.context<unknown> = {world: initial, event: Replay.raw(context.event)}
let single = (result: Responses.output) => at(result.alerts->Option.getOrThrow, 0)
let presentation = (messageKey, severity, durationMs) =>
  {
    "messageKey": messageKey,
    "speechKey": messageKey,
    "severity": severity,
    "durationMs": durationMs,
  }
let reminder = (messageKey, severity, durationMs) =>
  {"alerts": [presentation(messageKey, severity, durationMs)]}
type overridable = {severity: option<string>, durationMs: option<float>, speechKey: option<string>}
external defaults: overridable => Callouts.options = "%identity"

test("classifies actor identity separately from the target's display name", () => {
  let world = queries(observed)
  equal(Responses.classifyTarget(context), {"relation": "unknown", "name": "Other Player"})
  equal(
    Responses.classifyTarget({...context, world}),
    {"relation": "other", "name": "Other Player"},
  )
  equal(
    Responses.classifyTarget(opposing(world, "10000001", "")),
    {"relation": "self", "name": None},
  )
  equal(
    Responses.classifyTarget(opposing(world, "E0000000", "Other Player")),
    {
      "relation": "unknown",
      "name": "Other Player",
    },
  )
})

test("uses the away-from response's explicit fallback for an unverified target", () => {
  let fallback = Callouts.callout("global.spread", Some({severity: Info}))
  let response = library.awayFrom(fallback)
  let world = queries(observed)
  equal(Responses.evaluate(response, context).alerts, Some([fallback]))
  partial(
    Responses.evaluate(response, {...context, world}).alerts,
    [
      {
        "messageKey": "global.awayFromPlayer",
        "values": {"player": "Other Player"},
        "severity": "alert",
      },
    ],
  )
  partial(
    Responses.evaluate(response, opposing(world, "10000001", "")).alerts,
    [{"messageKey": "global.awayFromGroup", "severity": "alert"}],
  )
})

test("keeps the get-out warning when the player's interruption capability is unobserved", () => {
  let response = library.interruptOrOut()
  partial(
    Responses.evaluate(response, {world: initial, event: source}).alerts,
    [{"messageKey": "global.getOut", "severity": "alert"}],
  )
})

[
  ("aoe", library.aoe, "global.aoe", "info"),
  ("bigAoe", library.bigAoe, "global.bigAoe", "info"),
  ("spread", library.spread, "global.spread", "info"),
  ("moveAway", library.moveAway, "global.moveAway", "info"),
  ("goLeft", library.goLeft, "global.goLeft", "alert"),
  ("goRight", library.goRight, "global.goRight", "alert"),
  ("getBehind", library.getBehind, "global.getBehind", "alert"),
  ("stopMoving", library.stopMoving, "global.stopMoving", "alarm"),
  ("stopEverything", library.stopEverything, "global.stopEverything", "alarm"),
  ("knockback", library.knockback, "global.knockback", "alert"),
  ("leftThenRight", library.leftThenRight, "global.leftThenRight", "alert"),
  ("rightThenLeft", library.rightThenLeft, "global.rightThenLeft", "alert"),
]->Array.forEach(((name, factory, messageKey, severity)) =>
  test("defines " ++ name ++ " with source default and explicit presentation", () => {
    equal(Responses.evaluate(factory(None), neutral), reminder(messageKey, severity, 3000.0))
    equal(
      Responses.evaluate(factory(Some({severity: Alarm, durationMs: 9500.0})), neutral),
      reminder(messageKey, "alarm", 9500.0),
    )
  })
)

let targetFactories = [
  ("tankBuster", library.tankBuster, "global.tankBusterOnPlayer", "info"),
  ("stack", library.stack, "global.stackOnPlayer", "alert"),
]
targetFactories->Array.forEach(((name, factory, messageKey, severity)) =>
  test("keeps the full observed target for " ++ name ++ " when local identity is unknown", () => {
    equal(
      Responses.evaluate(factory(None), context),
      {
        "alerts": [
          {
            "messageKey": messageKey,
            "speechKey": messageKey,
            "severity": severity,
            "durationMs": 3000,
            "values": {"player": "Other Player"},
          },
        ],
      },
    )
  })
)

let staticResponse = factory => options => Responses.evaluate(factory(options), neutral)
let targetedResponse = factory => options => Responses.evaluate(factory(options), context)
[
  ("tankBuster", library.tankBuster),
  ("stack", library.stack),
  ("sharedTankBuster", library.sharedTankBuster),
]->Array.forEach(((name, factory)) =>
  test("uses an absolute deadline without a default duration for " ++ name, () => {
    let response = factory(Some({expiresAtMs: 5000.0}))
    let self = opposing(queries(observed), "10000001", "Local Player")
    let unnamed = opposing(initial, "E0000000", "")
    [context, self, unnamed]->Array.forEach(
      input => {
        let alert = Responses.evaluate(response, input)->single
        equal(alert.expiresAtMs, Some(5000.0))
        equal(alert.durationMs, None)
        ZodSchema.parse(SessionCodecs.decisionAlert, alert)->ignore
      },
    )
  })
)

[
  ("aoe", staticResponse(library.aoe)),
  ("knockback", staticResponse(library.knockback)),
  ("leftThenRight", staticResponse(library.leftThenRight)),
  ("rightThenLeft", staticResponse(library.rightThenLeft)),
  ("tankBuster", targetedResponse(library.tankBuster)),
  ("stack", targetedResponse(library.stack)),
]->Array.forEach(((name, render)) =>
  test("can leave " ++ name ++ " presentation to the host without requesting speech", () => {
    let alert = render(Some(defaults({severity: None, durationMs: None, speechKey: None})))->single
    equal(alert.severity, None)
    equal(alert.durationMs, None)
    equal(alert.speechKey, None)
  })
)

[("aoe", staticResponse(library.aoe)), ("stack", targetedResponse(library.stack))]->Array.forEach(((
  name,
  render,
)) =>
  test("selects distinct speech for " ++ name, () => {
    partial(render(Some({speechKey: "speech"}))->single, {"speechKey": "speech"})
  })
)

[
  ("tankBuster", library.tankBuster, "global.tankBusterOnYou"),
  ("stack", library.stack, "global.stackOnYou"),
]->Array.forEach(((name, factory, messageKey)) =>
  test("uses actor IDs for the " ++ name ++ " self branch and applies overrides afterwards", () => {
    let {current} = Replay.run(
      Replay.raw({"zoneId": "123"}),
      Replay.raw([Input.log(1.0, 0.0, "ChangePrimaryPlayer 02:10ff0001:Local Name")]),
      None,
    )
    let input = opposing(queries(current.world), "10FF0001", "Different Display Name")
    let result = Responses.evaluate(factory(Some({severity: Alarm, durationMs: 4500.0})), input)
    equal(result, reminder(messageKey, "alarm", 4500.0))
  })
)

["AB", "000000ab"]->Array.forEach(targetId =>
  test("recognizes self targeting across ID spelling " ++ targetId, () => {
    let observed = World.observePlayer(
      World.empty,
      Some("ab"),
      {elapsedMs: 0.0, sequence: Some(1.0)},
    )
    let input = opposing(queries(observed), targetId, context.event.target)
    equal(single(Responses.evaluate(library.stack(None), input)).messageKey, "global.stackOnYou")
  })
)

[("10000002", ""), ("40000001", "Boss")]->Array.forEach(((targetId, target)) =>
  test(
    "keeps no-target defaults when role evidence is missing: " ++
    EncounterDriver.json({
      "targetId": targetId,
      "target": target,
    }),
    () => {
      let input = opposing(initial, targetId, target)
      equal(
        Responses.evaluate(library.tankBuster(None), input),
        reminder("global.tankBuster", "info", 3000.0),
      )
      equal(
        Responses.evaluate(library.stack(None), input),
        reminder("global.stackMarker", "alert", 3000.0),
      )
    },
  )
)

[
  (
    "tank targeted",
    Some(jobs.pld),
    "10000001",
    "Local Player",
    "global.tankBusterOnYou",
    "alert",
    None,
  ),
  ("off tank", Some(jobs.pld), "10000002", "Other Player", "global.tankSwap", "alarm", None),
  (
    "healer with known recipient",
    Some(jobs.whm),
    "10000002",
    "Other Player",
    "global.tankBusterOnPlayer",
    "alert",
    Some({"player": "Other Player"}),
  ),
  (
    "unknown role",
    None,
    "10000002",
    "Other Player",
    "global.tankBusterOnPlayer",
    "alert",
    Some({"player": "Other Player"}),
  ),
  (
    "sentinel with supplied name",
    Some(jobs.pld),
    "E0000000",
    "Unknown Recipient",
    "global.tankBuster",
    "alert",
    None,
  ),
  (
    "caster targeting itself",
    Some(jobs.pld),
    "40000001",
    "Caster under a different name",
    "global.tankBuster",
    "alert",
    None,
  ),
]->Array.forEach(((label, job, targetId, target, messageKey, severity, values)) =>
  test("selects the tank buster swap response for " ++ label, () => {
    let result = Responses.evaluate(
      library.tankBusterSwap(None),
      opposing(local(job), targetId, target),
    )
    partial(result.alerts, [presentation(messageKey, severity, 3000.0)])
    equal(single(result).values, values)
  })
)

test("names a confirmed buster recipient when the local identity is unavailable", () => {
  partial(
    Responses.evaluate(library.tankBusterSwap(None), context)->single,
    {
      "messageKey": "global.tankBusterOnPlayer",
      "severity": "alert",
      "values": {"player": "Other Player"},
    },
  )
})

test("accepts target-bearing event families without coupling responses to StartsUsing", () => {
  let definition: EncounterCompiler.definition = {
    id: "structural-events",
    zoneId: One("123"),
    triggers: [
      {id: "cast", eventKind: "StartsUsing", response: Replay.raw(library.tankBuster(None))},
      {id: "effect", eventKind: "GainsEffect", response: Replay.raw(library.stack(None))},
      {id: "action", eventKind: "Ability", response: Replay.raw(library.stack(None))},
    ],
  }
  let entry = EncounterCompiler.compileEncounter(definition, None, {en: "", ko: ""})
  equal(entry.encounter.encounterLogRules->Array.length, 3)
})

[
  (Some(19), "global.sharedTankBusterOnPlayer", "alert"),
  (Some(24), "global.sharedTankBusterOnPlayer", "alert"),
  (Some(25), "global.avoidTankCleave", "info"),
  (None, "global.sharedTankBusterOnPlayer", "info"),
]->Array.forEach(((job, messageKey, severity)) =>
  test(
    "distinguishes sharing and avoiding a tankbuster with local job " ++ EncounterDriver.text(job),
    () => {
      let world = local(job)
      let input = {...context, world}
      partial(
        Responses.evaluate(library.sharedTankBuster(None), input)->single,
        {"messageKey": messageKey, "severity": severity},
      )
      let options = defaults({severity: Some("alarm"), durationMs: None, speechKey: None})
      partial(
        Responses.evaluate(
          library.sharedTankBuster(Some(options)),
          opposing(world, "10000001", input.event.target),
        )->single,
        {
          "messageKey": "global.sharedTankBusterOnYou",
          "severity": "alarm",
          "speechKey": None,
        },
      )
    },
  )
)

[
  ("E0000000", ""),
  ("E0000000", "Name without an actor ID"),
  ("40000001", "Caster targeting itself"),
]->Array.forEachWithIndex(((targetId, target), index) =>
  test(
    "uses a generic shared buster for an unavailable named target " ++ Int.toString(index),
    () => {
      partial(
        Responses.evaluate(
          library.sharedTankBuster(None),
          opposing(initial, targetId, target),
        )->single,
        {
          "messageKey": "global.sharedTankBuster",
          "severity": "info",
        },
      )
    },
  )
)

test("keeps a confirmed named shared buster target without local identity or role", () => {
  partial(
    Responses.evaluate(library.sharedTankBuster(None), context)->single,
    {
      "messageKey": "global.sharedTankBusterOnPlayer",
      "severity": "info",
      "values": {"player": "Other Player"},
    },
  )
})

let stun = Some("global.stunTarget")
let interrupt = Some("global.interruptTarget")
[
  ("Warrior with both capabilities", Some(jobs.war), stun, interrupt, interrupt),
  ("Monk with only stun", Some(jobs.mnk), stun, None, stun),
  ("Bard with only interrupt", Some(jobs.brd), None, interrupt, interrupt),
  ("White Mage with neither capability", Some(jobs.whm), None, None, None),
  ("unknown job", None, None, None, None),
]->Array.forEach(((name, job, stun, interrupt, either)) =>
  test("chooses applicable cast-control callouts for " ++ name, () => {
    let input: Responses.context<Responses.source> = {world: local(job), event: source}
    [
      (library.stun(), stun),
      (library.interrupt(), interrupt),
      (library.stunOrInterrupt(), either),
    ]->Array.forEach(
      ((response, key)) => {
        let expected = key->Option.mapOr(
          [],
          key => [
            {
              "messageKey": key,
              "speechKey": key,
              "severity": "alert",
              "durationMs": 3000,
              "values": {"target": "Enemy"},
            },
          ],
        )
        equal(Responses.evaluate(response, input).alerts->Option.getOr([]), expected)
      },
    )
  })
)
