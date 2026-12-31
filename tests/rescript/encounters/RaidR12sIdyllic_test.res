open EncounterTimelineScenario
open LindwurmIdyllicFixture
module Idyllic = R12sIdyllicModel
module Replication = R12sReplicationModel
@get external observedPlan: unknown => Null.t<array<unknown>> = "plan"
let registration = registration("dt-raid-r12s")
let boss: Input.actor = {id: "40000001", name: "Lindwurm"}
check(
  "r12s-idyllic",
  "does not count unanchored Twisted Vision starts as the beginning of the mechanic",
  () => {
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      [
        Driver.wire(Input.zone(1.0, 0.0, "52F")),
        Driver.wire(Input.log(2.0, 0.0, Input.cast("B509", boss, None, None))),
      ],
      None,
      None,
    )
    for roundIndex in 0 to 8 - 1 {
      let index = Int.toFloat(roundIndex)
      let current = run.log(11000.0 +. index *. 1200.0, Input.cast("BBE2", boss, None, None))
      equal(current.alerts, [])
      partial(current.sharedState->Option.map(item => item.idyllic), {"vision": Null.null})
      contains(current.ruleTrace, someObject({"reason": "insufficientEvidence"}))
    }
  },
)

check(
  "r12s-idyllic",
  "counts normal visions after observed staging and does not reset on a repeated clone tether",
  () => {
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      inputs(),
      None,
      None,
    )
    run.tick(10000.0)->ignore
    [11000.0, 12200.0, 13400.0]->Array.forEach(atMs => {
      run.log(atMs, Input.cast("BBE2", boss, None, None))->ignore
    })
    let current = run.log(
      14000.0,
      "Tether 23:40000010:Understudy:10000001:Player:0000:0000:0175:0000:0000:0000",
    )
    partial(current.sharedState->Option.map(item => item.idyllic), {"vision": 3.0})
  },
)

check(
  "r12s-idyllic",
  "counts a pair once across late targets without suppressing the next pair",
  () => {
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      inputs(),
      None,
      None,
    )
    run.tick(10000.0)->ignore
    run.log(11000.0, Input.action("B4F2", boss, None))->ignore
    run.log(12200.0, Input.cast("BBE2", boss, None, None))->ignore
    let clone: Input.actor = {id: "40000010", name: "Lindschrat"}
    let hit = (sequence, index) =>
      Input.action(
        "B519",
        clone,
        Some({actionSequence: sequence, targetIndex: index, targetCount: 2.0}),
      )
    run.log(13400.0, hit("1001", 1.0))->ignore
    partial(run.session.sharedState, {"idyllic": {"pair": 1.0}})
    equal(run.log(14500.0, hit("1001", 0.0)).alerts, [])
    partial(run.session.sharedState, {"idyllic": {"pair": 1.0}})
    run.log(14600.0, hit("1002", 0.0))->ignore
    partial(run.session.sharedState, {"idyllic": {"pair": 2.0}})
  },
)

check(
  "r12s-idyllic",
  "recovers the sixth vision from Temporal Curtain without replaying earlier warnings",
  () => {
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      inputs(),
      None,
      None,
    )
    run.tick(10000.0)->ignore
    equal(run.log(11000.0, Input.action("B51C", boss, None)).alerts, [])
    run.log(11100.0, Input.action("B4F2", boss, None))->ignore
    partial(
      run.log(12000.0, Input.cast("BBE2", boss, None, None)).sharedState->Option.map(item =>
        item.idyllic
      ),
      {"vision": 6.0},
    )
    run.log(12100.0, Input.action("B51C", boss, None))->ignore
    let hit = index =>
      Input.action(
        "BBE2",
        boss,
        Some({actionSequence: "9001", targetIndex: index, targetCount: 2.0}),
      )
    partial(
      run.log(13000.0, hit(1.0)).alerts,
      [{"messageKey": "idyllicStackCardinals", "dueMs": 13000.0}],
    )
    equal(run.log(14100.0, hit(0.0)).alerts, [])
  },
)

check("r12s-idyllic", "keeps both stack calls after a later tether conflicts with the plan", () => {
  let run = Driver.runEncounter(
    EncounterCompiler.unknown(registration.encounter),
    inputs(~stackSlots=[0, 1, 4, 5], ()),
    None,
    None,
  )
  run.tick(10000.0)->ignore
  run.log(10100.0, tether("0170", 1, "Lindschrat"))->ignore
  partial(run.session.sharedState, {"idyllic": {"collection": {"conflicting": true}}})
  run.log(11000.0, Input.action("B51C", boss, None))->ignore
  run.log(12000.0, Input.cast("BBE2", boss, None, None))->ignore
  partial(
    run.log(13000.0, Input.action("BBE2", boss, None)).alerts,
    [{"messageKey": "idyllicStackDirections", "values": {"first": "N", "second": "S"}}],
  )
  run.log(14000.0, Input.cast("BBE2", boss, None, None))->ignore
  partial(
    run.log(16000.0, Input.cast("BBE2", boss, None, None)).alerts,
    [{"messageKey": "idyllicStackDirections", "values": {"first": "NE", "second": "SW"}}],
  )
})

check("r12s-idyllic", "does not use earlier-phase reenactment as Idyllic progress", () => {
  let run = Driver.runEncounter(
    EncounterCompiler.unknown(registration.encounter),
    [Driver.wire(Input.zone(1.0, 0.0, "52F"))],
    None,
    None,
  )
  run.log(100.0, Input.action("B4EC", boss, None))->ignore
  partial(
    run.log(1200.0, Input.cast("BBE2", boss, None, None)).sharedState->Option.map(item =>
      item.idyllic
    ),
    {"vision": Null.null},
  )
})

check("r12s-idyllic", "recovers the final dodge after missing the eighth vision", () => {
  let clone: Input.actor = {id: "40000011", name: "Lindschrat"}
  let run = Driver.runEncounter(
    EncounterCompiler.unknown(registration.encounter),
    inputs(),
    None,
    None,
  )
  run.tick(10000.0)->ignore
  run.log(11000.0, Input.cast("B50F", clone, None, None))->ignore
  run.log(12000.0, Input.action("B51D", clone, None))->ignore
  equal(run.log(13000.0, Input.action("B51E", clone, None)).alerts, [])
  partial(
    run.log(14000.0, Input.action("BE5D", boss, None)).alerts,
    [{"messageKey": "idyllicDodgefrontBack", "dueMs": 14000.0}],
  )
  equal(run.log(15000.0, Input.action("BE5D", boss, None)).alerts, [])
})

[("Understudy", "Lindschrat"), ("모방세포", "인간형 분열체")]->Array.forEach(((
  cloneName,
  lockName,
)) =>
  check(
    "r12s-idyllic",
    `distinguishes clone and locked tethers from ${cloneName} and ${lockName} without Replication casts`,
    () => {
      let run = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        inputs(~cloneName, ~lockName, ()),
        None,
        None,
      )
      let state = run.tick(10000.0).sharedState
      partial(state->Option.map(item => item.idyllic), {"collection": {"conflicting": false}})
      let plan =
        state
        ->Option.flatMap(state => state->Dict.get("idyllic"))
        ->Option.flatMap(value => observedPlan(value)->Null.toOption)
        ->Option.getOrThrow
      // This fixture spawns north first and assigns stacks to the four cardinals.
      equal(
        plan,
        [
          ("N", "10000001", "stack"),
          ("E", "10000003", "stack"),
          ("S", "10000005", "stack"),
          ("W", "10000007", "stack"),
          ("NE", "10000002", "defamation"),
          ("SE", "10000004", "defamation"),
          ("SW", "10000006", "defamation"),
          ("NW", "10000008", "defamation"),
        ]->Array.map(
          ((direction, playerId, ability)) =>
            {"direction": direction, "playerId": playerId, "ability": ability},
        ),
      )
      contains(
        run.alerts,
        someObject({
          "messageKey": "idyllicCloneTetherDirection",
          "dueMs": 3300.0,
          "severity": "info",
          "values": {"direction": "N"},
        }),
      )
      contains(
        run.alerts,
        someObject({
          "messageKey": "idyllicLockedstack",
          "dueMs": 7900.0,
          "durationMs": 8000.0,
          "severity": "alert",
        }),
      )
      equal(run.session.contentFailures, [])
    },
  )
)

check(
  "r12s-idyllic",
  "does not classify an unknown tether source as a clone or a locked assignment",
  () => {
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      inputs(~cloneName="Other", ~lockName="Other", ()),
      None,
      None,
    )
    run.tick(10000.0)->ignore
    equal(
      run.alerts->Array.some(alert => alert.messageKey->String.startsWith("idyllicCloneTether")),
      false,
    )
    equal(
      run.alerts->Array.some(alert => alert.messageKey->String.startsWith("idyllicLocked")),
      false,
    )
    partial(run.session.sharedState->Option.map(item => item.idyllic), {"plan": Null.null})
  },
)

check(
  "r12s-idyllic",
  "keeps immediate clone and delayed locked-tether advice tied to their own observed roles",
  () => {
    let lines = [
      "ChangePrimaryPlayer 02:10000001:Player",
      Input.cast("B509", boss, None, None),
      "271 10F:40000010:0:00:00:100:80:0",
      "271 10F:40000011:0:00:00:100:80:0",
      "Tether 23:40000010:Understudy:10000001:Player:0000:0000:0175:0000:0000:0000",
      "Tether 23:40000011:Lindschrat:10000001:Player:0000:0000:0171:0000:0000:0000",
      "Tether 23:40000011:Lindschrat:10000001:Player:0000:0000:0175:0000:0000:0000",
    ]
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      [Driver.wire(Input.zone(1.0, 0.0, "52F"))]->Array.concat(
        lines->Array.mapWithIndex((line, index) =>
          Driver.wire(Input.log(Int.toFloat(index + 2), Int.toFloat(index) *. 10.0, line))
        ),
      ),
      None,
      None,
    )
    run.tick(200.0)->ignore
    partial(
      run.alerts->Array.filter(alert => alert.messageKey->String.startsWith("idyllic")),
      [
        Replay.raw({"messageKey": "idyllicCloneTetherDirection", "dueMs": 40.0}),
        Replay.raw({"messageKey": "idyllicGetLaterClone", "dueMs": 150.0}),
        Replay.raw({"messageKey": "idyllicLockedstack", "dueMs": 160.0}),
      ],
    )
  },
)

[
  ("moves", "271 10F:40000011:0:00:00:120:80:0"),
  ("disappears", "261 105:Remove:40000011"),
]->Array.forEach(((_label, change)) =>
  check(
    "r12s-idyllic",
    `remembers the locked ability when its actor ${_label} before the warning`,
    () => {
      let lines = [
        "ChangePrimaryPlayer 02:10000001:Player",
        Input.cast("B509", boss, None, None),
        "271 10F:40000011:0:00:00:100:80:0",
        "271 10F:40000012:0:00:00:120:80:0",
        "Tether 23:40000011:Lindschrat:40000001:Lindwurm:0000:0000:0171:0000:0000:0000",
        "Tether 23:40000012:Lindschrat:40000001:Lindwurm:0000:0000:0170:0000:0000:0000",
      ]
      let run = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        [Driver.wire(Input.zone(1.0, 0.0, "52F"))]->Array.concat(
          lines->Array.mapWithIndex(
            (line, index) =>
              Driver.wire(Input.log(Int.toFloat(index + 2), Int.toFloat(index) *. 10.0, line)),
          ),
        ),
        None,
        None,
      )
      run.log(
        200.0,
        "Tether 23:40000011:Lindschrat:10000001:Player:0000:0000:0175:0000:0000:0000",
      )->ignore
      run.log(250.0, change)->ignore
      equal(run.tick(299.0).alerts, [])
      partial(
        run.tick(300.0).alerts,
        [
          {
            "messageKey": "idyllicLockedstack",
            "dueMs": 300.0,
            "durationMs": 8000.0,
            "severity": "alert",
          },
        ],
      )
      equal(run.failures, [])
    },
  )
)

[("en", "Tower Positions"), ("ko", "탑 자리잡기")]->Array.forEach(((language, text)) =>
  checkAsync(
    "r12s-idyllic",
    `keeps the ${language} tower reminder after conflicting clone assignments`,
    async () => {
      let run = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        inputs(),
        None,
        None,
      )
      run.tick(10000.0)->ignore
      run.log(
        10100.0,
        "Tether 23:40000010:Lindschrat:10000002:Other:0000:0000:0175:0000:0000:0000",
      )->ignore
      run.log(11000.0, Input.action("B4F2", boss, None))->ignore
      run.log(12200.0, Input.cast("BBE2", boss, None, None))->ignore
      [13400.0, 14600.0, 15800.0, 17000.0]->Array.forEach(
        atMs => {
          run.log(atMs, Input.action("B519", {id: "40000010", name: "Lindschrat"}, None))->ignore
        },
      )
      partial(
        run.session.sharedState,
        {"idyllic": {"pair": 4.0, "collection": {"conflicting": true}}},
      )
      equal(run.alerts->Array.filter(alert => alert.messageKey == "idyllicPair"), [])
      partial(
        run.session.alerts,
        [
          {
            "messageKey": "idyllicTowers",
            "dueMs": 17000.0,
            "durationMs": 5000.0,
            "severity": "info",
          },
        ],
      )
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(translated(i18n, "idyllicTowers", None), Some(text))
      equal(run.failures, [])
    },
  )
)

let completeModel = (~first=0.0, ()) => {
  let collection = ref(Idyllic.initialIdyllic().collection)
  for roundIndex in 0 to 8 - 1 {
    let index = Int.toFloat(roundIndex)
    let actor = slot(index)
    collection := Replication.collectClone(collection.contents, actor)
    collection :=
      Replication.collectAbility(
        collection.contents,
        {
          sourceId: actor.cloneId,
          direction: Null.make(actor.direction),
          ability: mod(roundIndex, 2) == 0 ? Stack : Defamation,
        },
      )
    collection :=
      Replication.collectLock(
        collection.contents,
        {sourceId: actor.cloneId, direction: Null.make(actor.direction), playerId: actor.playerId},
      )
  }
  {
    ...Idyllic.initialIdyllic(),
    collection: collection.contents,
    spawned: [{id: slot(first).cloneId, direction: slot(first).direction}],
  }
}
[0.0, 1.0]->Array.forEach(first =>
  check(
    "r12s-idyllic",
    `keeps a complete immutable clockwise plan for first-spawn parity ${Driver.text(first)}`,
    () => {
      let state = completeModel(~first, ())
      let plan = Idyllic.solveIdyllic(state)
      let order = first == 0.0 ? [0, 2, 4, 6, 1, 3, 5, 7] : [1, 3, 5, 7, 0, 2, 4, 6]
      let expected = order->Array.map(
        index => {
          let {direction, playerId} = slot(Int.toFloat(index))
          {Idyllic.direction, playerId, ability: mod(index, 2) == 0 ? Stack : Defamation}
        },
      )
      equal(plan, Some(expected))
      equal(
        Idyllic.solveIdyllic({
          ...state,
          collection: {
            ...state.collection,
            locks: state.collection.locks->Array.slice(~start=0, ~end=7),
          },
        }),
        None,
      )
      equal(
        Idyllic.solveIdyllic({...state, collection: {...state.collection, conflicting: true}}),
        None,
      )
      equal(
        Idyllic.visionStacks({...state, plan: Null.fromOption(plan)}, first == 1.0),
        ["N", "E", "S", "W"],
      )
    },
  )
)

check(
  "r12s-idyllic",
  "announces current and next personal assignments for all eight players and four pairs",
  () => {
    let state = completeModel()
    for roundIndex in 0 to 4 - 1 {
      let pair = roundIndex
      for roundIndex in 0 to 8 - 1 {
        let player = Int.toFloat(roundIndex)
        let current = Idyllic.visionFour({...state, pair}, Some(slot(player).playerId))
        let personal = mod(Int.fromFloat(player), 4) == pair
        equal(current->Option.map(item => item.personal), Some(personal))
        equal(
          current->Option.map(item => item.first),
          Some(
            `${Driver.text(mod(pair, 2) == 0 ? "stack" : "defamation")}${Driver.text(
                personal ? "Self" : "",
              )}`,
          ),
        )
        let expectedNext = `${Driver.text(mod(pair, 2) == 0 ? "defamation" : "stack")}${Driver.text(
            mod(Int.fromFloat(player), 4) == pair + 1 ? "Self" : "",
          )}`
        equal(current->Option.map(item => item.second), Some(pair == 3 ? "towers" : expectedNext))
      }
    }
    equal(
      Idyllic.visionFour({...state, pair: 4}, Some(slot(0.0).playerId))->Option.map(item =>
        item.first
      ),
      Some("towers"),
    )
  },
)

checkAsync(
  "r12s-idyllic",
  "replays stored staging and locked assignments through all four pairs and clone removal",
  async () => {
    let scripted = [
      Input.action("B4F2", boss, None),
      Input.cast("BBE2", boss, None, None),
      Input.action("B519", {id: "40000010", name: "Lindschrat"}, None),
      Input.action("B517", {id: "40000011", name: "Lindschrat"}, None),
      Input.action("B519", {id: "40000012", name: "Lindschrat"}, None),
      Input.action("B517", {id: "40000013", name: "Lindschrat"}, None),
    ]
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      inputs(),
      None,
      None,
    )
    run.tick(10000.0)->ignore
    CompassGeometry.directions8->Array.forEachWithIndex((_, ordinal) => {
      let index = Int.toFloat(ordinal)
      run.log(10100.0 +. index, `261 105:Remove:${Driver.text(slot(index).cloneId)}`)->ignore
    })
    scripted->Array.forEachWithIndex((line, ordinal) => {
      let index = Int.toFloat(ordinal)
      run.log(11000.0 +. index *. 1200.0, line)->ignore
      if index == 2.0 {
        run.log(
          11001.0 +. index *. 1200.0,
          Input.action("B519", {id: "40000014", name: "Lindschrat"}, None),
        )->ignore
      }
    })
    let {session: current, alerts} = run
    partial(current.sharedState, {"idyllic": {"vision": 4.0, "pair": 4.0}})
    equal(current.contentFailures, [])
    let pairs = alerts->Array.filter(alert => alert.messageKey == "idyllicPair")
    equal(
      pairs->Array.map(alert =>
        renderValues(alert)->Option.flatMap(values => values->Dict.get("first"))
      ),
      ["stackSelf", "defamation", "stack", "defamation"]->Array.map(value => Some(
        ContentRuntime.Text(value),
      )),
    )
    partial(current.alerts, [{"messageKey": "idyllicTowers"}])
    let i18n = await ContentRuntime.createI18n("ko", registration.catalogs)
    pairs->Array.forEach(alert => {
      equal(
        translatedMessage(
          i18n,
          alert.messageKey,
          Some({values: ?renderValues(alert)}),
        )->Option.isSome,
        true,
      )
    })
  },
)

["none", "dn", "em", "caro", "nukemaru"]->Array.forEach(strategy =>
  checkAsync(
    "r12s-idyllic",
    `renders the selected ${strategy} Replication 4 tether plan from protocol observations`,
    async () => {
      let run = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        inputs(),
        Some("r12s"),
        Some({
          logLanguage: "unknown",
          options: dict{"dt-raid-r12s.replication4Strategy": strategy},
        }),
      )
      let current = run.tick(10000.0)
      let messageKey = switch strategy {
      | "none" => "idyllicGetLaterClone"
      | "em" => "idyllicGetOrder"
      | _ => "idyllicGetQuadrant"
      }
      let alert = run.alerts->Array.find(value => value.messageKey == messageKey)
      partial(alert, {"values": {"clone": "N", "later": "stack"}})
      equal(
        alert->Option.flatMap(alert => alert.SessionFrame.speechKey),
        Some(strategy == "none" ? messageKey : "idyllicGetTetherSpeech"),
      )
      let i18n = await ContentRuntime.createI18n("ko", registration.catalogs)
      equal(
        translatedMessage(i18n, messageKey, Some({values: ?alertValues(alert)}))->Option.isSome,
        true,
      )
      ["en", "ko"]->Array.forEach(
        language => {
          let speech = translatedMessage(
            i18n,
            alert->Option.flatMap(alert => alert.SessionFrame.speechKey)->Option.getOr(""),
            Some({language, values: ?alertValues(alert)}),
          )
          equal(speech->Option.isSome, true)
          let display = translatedMessage(
            i18n,
            messageKey,
            Some({language, values: ?alertValues(alert)}),
          )
          equal(speech == display, strategy == "none")
          equal(
            speech->Option.mapOr(0, String.length) <= display->Option.mapOr(0, String.length),
            true,
          )
        },
      )
      equal(current.contentFailures, [])
    },
  )
)

["frontBack", "sides"]->Array.forEach(sides =>
  checkAsync(
    "r12s-idyllic",
    `remembers ${sides} Temporal Curtain across independent observations`,
    async () => {
      let ew: Input.actor = {id: "40000100", name: "Lindschrat"}
      let ns: Input.actor = {id: "40000101", name: "Lindschrat"}
      let snake: Input.actor = {id: "40000102", name: "Lindschrat"}
      let actor = sides == "frontBack" ? ew : ns
      let lines = [
        Input.cast("B50F", ew, None, None),
        Input.cast("B510", ns, None, None),
        Input.cast("B511", snake, None, None),
        `264 108:${Driver.text(actor.id)}:B4D9:00000001:1:90:100:0:0:E0000000`,
        `264 108:${Driver.text(snake.id)}:B4D9:00000002:1:90:100:0:0:E0000000`,
        Input.action("B51D", actor, None),
        Input.action("B4EC", boss, None),
        Input.cast("BBE2", boss, None, None),
      ]
      let run = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        inputs(),
        None,
        None,
      )
      run.tick(10000.0)->ignore
      lines->Array.forEachWithIndex(
        (line, ordinal) => {
          let index = Int.toFloat(ordinal)
          run.log(11000.0 +. index *. 1200.0, line)->ignore
        },
      )
      let {session: current} = run
      partial(current.alerts, [{"messageKey": `idyllicPlatform${sides}E`, "durationMs": 6000.0}])
      equal(run.alerts->Array.some(alert => alert.messageKey == `idyllicLater${sides}E`), true)
      partial(current.sharedState, {"idyllic": {"visionEight": sides}})
      equal(current.contentFailures, [])
      let i18n = await ContentRuntime.createI18n("ko", registration.catalogs)
      equal(translated(i18n, `idyllicPlatform${sides}E`, None)->Option.isSome, true)
    },
  )
)
