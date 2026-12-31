open EncounterTimelineScenario
open R12sMeteor
let registration = registration("dt-raid-r12s")
let boss: Input.actor = {id: "40000001", name: "Lindwurm"}
let player: Input.actor = {id: "10000001", name: "Player"}
let portent = (strategy): option<Driver.context> => Some({
  logLanguage: "unknown",
  options: dict{"dt-raid-r12s.portentStrategy": strategy},
})
let prefix = [
  Driver.wire(Input.zone(1.0, 0.0, "52F")),
  Driver.wire(
    Input.log(
      2.0,
      0.0,
      `ChangePrimaryPlayer 02:${Driver.text(player.id)}:${Driver.text(player.name)}`,
    ),
  ),
]
let pattern = "261 105:Add:40000010:BNpcID:1EBF27:PosX:82"
let playerPosition = sampledAtMs => PositionQuery.Positions({
  positions: [{actorId: player.id, sampledAtMs, x: 110.0, y: 100.0}],
})
[
  ("earth", "EarthFirst", "WindFirst"),
  ("wind", "WindFirst", "EarthFirst"),
  ("dark", "EarthFirst", "WindFirst"),
  ("fire", "WindFirst", "EarthFirst"),
]->Array.forEach(((element, firstPattern, secondPattern)) =>
  check("r12s-meteor", `derives ${element} tower columns and rejects conflicting evidence`, () => {
    let first = observeMeteor(
      initialMeteor(),
      switch element {
      | "earth" => R12sMeteor.Earth
      | "wind" => Wind
      | "dark" => Dark
      | _ => Fire
      },
      82.0,
    )
    equal(first.pattern, firstPattern)
    equal(
      observeMeteor(
        first,
        switch element {
        | "earth" => R12sMeteor.Earth
        | "wind" => Wind
        | "dark" => Dark
        | _ => Fire
        },
        110.0,
      ),
      first,
    )
    equal(
      observeMeteor(
        initialMeteor(),
        switch element {
        | "earth" => R12sMeteor.Earth
        | "wind" => Wind
        | "dark" => Dark
        | _ => Fire
        },
        118.0,
      ).pattern,
      secondPattern,
    )
    let conflict = observeMeteor(
      first,
      switch element {
      | "earth" => R12sMeteor.Earth
      | "wind" => Wind
      | "dark" => Dark
      | _ => Fire
      },
      90.0,
    )
    equal(conflict.pattern, "Conflict")
    equal(
      observeMeteor(
        conflict,
        switch element {
        | "earth" => R12sMeteor.Earth
        | "wind" => Wind
        | "dark" => Dark
        | _ => Fire
        },
        82.0,
      ).pattern,
      "Conflict",
    )
    equal(earthDirection(conflict, Some(90.0)), None)
    [81.0, 83.0, 89.0, 91.0, 100.0, 109.0, 111.0, 117.0, 119.0]->Array.forEach(
      x => {
        equal(
          observeMeteor(
            initialMeteor(),
            switch element {
            | "earth" => R12sMeteor.Earth
            | "wind" => Wind
            | "dark" => Dark
            | _ => Fire
            },
            x,
          ).pattern,
          "Unknown",
        )
      },
    )
  })
)

[
  ("earth", 90.0, "in"),
  ("earth", 110.0, "southIn"),
  ("wind", 90.0, "southIn"),
  ("wind", 110.0, "in"),
]->Array.forEach(((element, x, expected)) =>
  check(
    "r12s-meteor",
    `uses pattern ${element} and platform x=${Driver.text(
        x,
      )} only when both observations are available`,
    () => {
      let state = observeMeteor(
        initialMeteor(),
        switch element {
        | "earth" => R12sMeteor.Earth
        | "wind" => Wind
        | "dark" => Dark
        | _ => Fire
        },
        82.0,
      )
      equal(earthDirection(state, Some(x)), expected)
      equal(earthDirection(state, None), None)
      equal(earthDirection(initialMeteor(), Some(90.0)), None)
    },
  )
)

check(
  "r12s-meteor",
  "keeps Stone III pending after contradictory columns and a repeated first sample",
  () => {
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      prefix->Array.concat([
        Driver.wire(Input.log(3.0, 0.0, pattern)),
        Driver.wire(Input.log(4.0, 10.0, "261 105:Add:40000011:BNpcID:1EBF27:PosX:90")),
        Driver.wire(Input.log(5.0, 20.0, pattern)),
        Driver.wire(Input.log(6.0, 100.0, Input.cast("B4F7", boss, None, None))),
      ]),
      None,
      None,
    )
    equal(run.session.positionRequests, [])
    equal(run.session.alerts, [])
    partial(
      run.session.alertChanges,
      [
        {
          "kind": "upsert",
          "operation": "emitted",
          "alert": {"messageKey": "meteorAvoidEarthPending", "dueMs": 100.0},
        },
      ],
    )
    equal(run.failures, [])
  },
)

["positions", "unavailable", "timeout", "stale"]->Array.forEach(kind =>
  check("r12s-meteor", `resumes Stone III with ${kind} position evidence`, () => {
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      prefix->Array.concat([
        Driver.wire(Input.log(3.0, 0.0, pattern)),
        Driver.wire(Input.log(4.0, 100.0, Input.cast("B4F7", boss, None, None))),
      ]),
      None,
      None,
    )
    let request = run.request(None)
    partial(request, {"maxAgeMs": 100.0, "timeoutMs": 1000.0})
    equal(run.session.alertChanges, [])
    equal(run.session.alerts, [])
    let firstResult =
      kind == "timeout"
        ? run.tick(1100.0)
        : run.reply(
            200.0,
            request,
            kind == "unavailable"
              ? PositionQuery.UnavailableReply({})
              : PositionQuery.Positions({
                  positions: [
                    {
                      actorId: player.id,
                      sampledAtMs: kind == "stale" ? 0.0 : 200.0,
                      x: 110.0,
                      y: 100.0,
                    },
                  ],
                }),
          )
    let messageKey = kind == "positions" ? "meteorAvoidEarth" : "meteorAvoidEarthPending"
    let dueMs = kind == "timeout" ? 1100.0 : 200.0
    let expected = switch kind {
    | "stale" => []
    | "positions" => [
        Replay.raw({
          "messageKey": messageKey,
          "speechKey": messageKey,
          "dueMs": dueMs,
          "durationMs": 1500.0,
          "values": {"direction": "southIn"},
        }),
      ]
    | _ => [
        Replay.raw({
          "messageKey": messageKey,
          "speechKey": messageKey,
          "dueMs": dueMs,
          "durationMs": 1600.0 -. dueMs,
        }),
      ]
    }
    equal(firstResult.alerts, [])
    partial(
      firstResult.alertChanges,
      expected->Array.map(alert => {"kind": "upsert", "operation": "emitted", "alert": alert}),
    )
    equal(run.failures, [])
  })
)

[
  ("en", "South + In (Avoid Earth Tower)"),
  ("ko", "남쪽 + 안쪽 (땅 탑 피하기)"),
]->Array.forEach(((language, text)) =>
  checkAsync(
    "r12s-meteor",
    `displays and speaks one localized Stone III call after a fresh sample in ${Driver.text(
        language,
      )}`,
    async () => {
      let run = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        prefix->Array.concat([
          Driver.wire(Input.log(3.0, 0.0, pattern)),
          Driver.wire(Input.log(4.0, 100.0, Input.cast("B4F7", boss, None, None))),
        ]),
        None,
        None,
      )
      let request = run.request(None)
      equal(run.reply(300.0, request, playerPosition(0.0)).alertChanges, [])
      run.reply(500.0, request, playerPosition(500.0))->ignore
      let expected = {
        "messageKey": "meteorAvoidEarth",
        "speechKey": "meteorAvoidEarth",
        "dueMs": 500.0,
        "durationMs": 1500.0,
        "values": {"direction": "southIn"},
      }
      partial(run.changes, [{"kind": "upsert", "operation": "emitted", "alert": expected}])
      equal(run.alerts, [])
      let change = EncounterScenario.at(run.changes, 0)
      let alert = switch change {
      | SessionFrame.Upsert({alert}) => Some(alert)
      | Retract(_) => None
      }
      equal(alert->Option.isSome, true)
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(
        translatedMessage(
          i18n,
          alert->Option.map(alert => alert.SessionFrame.messageKey)->Option.getOr(""),
          Some({values: ?alertValues(alert)}),
        ),
        Some(text),
      )
      equal(run.reply(600.0, request, playerPosition(600.0)).alertChanges, [])
      equal(run.failures, [])
    },
  )
)

check("r12s-meteor", "ignores a Stone III position reply received after the cast expires", () => {
  let run = Driver.runEncounter(
    EncounterCompiler.unknown(registration.encounter),
    prefix->Array.concat([
      Driver.wire(Input.log(3.0, 0.0, pattern)),
      Driver.wire(
        Input.log(
          4.0,
          100.0,
          "StartsCasting 14:40000001:Lindwurm:B4F7:Action:E0000000::0.50:0:0:0:0",
        ),
      ),
    ]),
    None,
    None,
  )
  let request = run.request(None)
  partial(request, {"expiresAtMs": 600.0, "timeoutMs": 500.0})
  let current = run.reply(
    700.0,
    request,
    PositionQuery.Positions({
      positions: [{actorId: player.id, sampledAtMs: 700.0, x: 110.0, y: 100.0}],
    }),
  )
  equal(current.alertChanges, [])
  equal(current.alerts, [])
  equal(current.logRuleTasks, [])
  equal(run.failures, [])
})

check("r12s-meteor", "cancels pending Stone III guidance on wipe", () => {
  let run = Driver.runEncounter(
    EncounterCompiler.unknown(registration.encounter),
    prefix->Array.concat([
      Driver.wire(Input.log(3.0, 0.0, pattern)),
      Driver.wire(Input.log(4.0, 100.0, Input.cast("B4F7", boss, None, None))),
    ]),
    None,
    None,
  )
  let request = run.request(None)
  equal(run.session.alertChanges, [])
  equal(run.log(200.0, "Director 21:80034E6C:4000000F:52F:00:00:00").alertChanges, [])
  equal(run.reply(300.0, request, playerPosition(300.0)).alertChanges, [])
  equal(run.session.alerts, [])
  equal(run.session.logRuleTasks, [])
})

[1.0, 2.0, 3.0]->Array.forEach(count =>
  checkAsync(
    "r12s-meteor",
    `collects ${Driver.text(count)} distinct Doom targets without counting duplicates`,
    async () => {
      let targets = Array.fromInitializer(
        ~length=Int.fromFloat(count),
        ordinal => {
          let index = Int.toFloat(ordinal)

          (
            {
              id: `1000000${Driver.text(index +. 2.0)}`,
              name: `Target${Driver.text(index +. 1.0)}`,
            }: Input.actor
          )
        },
      )
      let doom =
        targets
        ->Array.concat([EncounterScenario.at(targets, 0)])
        ->Array.mapWithIndex(
          (target, ordinal) => {
            let index = Int.toFloat(ordinal)
            Driver.wire(Input.log(index +. 5.0, index, Input.gain("D24", boss, target, None, None)))
          },
        )
      let evidence =
        prefix
        ->Array.concat([
          Driver.wire(
            Input.log(
              3.0,
              0.0,
              "PlayerStats 0C:24:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:4000174AE14AB6",
            ),
          ),
          Driver.wire(Input.log(4.0, 0.0, pattern)),
        ])
        ->Array.concat(doom)
        ->Array.concat([Driver.wire(Input.tick(count +. 6.0, 100.0))])
      let run = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        evidence,
        None,
        None,
      )
      let request = run.request(None)
      let key = `meteorCleanse${Driver.text(
          EncounterScenario.at(["", "One", "Two", "Many"], Int.fromFloat(count)),
        )}AvoidPending`
      equal(run.session.alertChanges, [])
      let current = run.reply(110.0, request, PositionQuery.UnavailableReply({}))
      let speechKey = count == 2.0 ? "meteorCleanseTwoAvoidPendingSpeech" : key
      let alert = {"messageKey": key, "speechKey": speechKey, "dueMs": 110.0, "durationMs": 2990.0}
      partial(current.alertChanges, [{"kind": "upsert", "alert": alert}])
      equal(current.alerts, [])
      equal(current.contentFailures, [])
      let i18n = await ContentRuntime.createI18n("ko", registration.catalogs)
      equal(
        translatedMessage(
          i18n,
          key,
          Some({
            values: dict{"target1": ContentRuntime.Text("Target1"), "target2": Text("Target2")},
          }),
        )->Option.isSome,
        true,
      )
    },
  )
)

[
  ("en", "One", "Cleanse Target1 + Avoid Earth Tower"),
  ("en", "Two", "Cleanse Target1/Target2 + Avoid Earth Tower"),
  ("en", "Many", "Cleanse Doom(s) + Avoid Earth Tower"),
  ("ko", "One", "Target1 에스나 + 땅 탑 피하기"),
  ("ko", "Two", "Target1/Target2 에스나 + 땅 탑 피하기"),
  ("ko", "Many", "죽음의 선고 에스나 + 땅 탑 피하기"),
]->Array.forEach(((language, count, text)) =>
  checkAsync(
    "r12s-meteor",
    `translates fallback Doom ${Driver.text(count)} guidance in ${Driver.text(language)}`,
    async () => {
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(
        translatedMessage(
          i18n,
          `meteorCleanse${Driver.text(count)}AvoidPending`,
          Some({
            values: dict{"target1": ContentRuntime.Text("Target1"), "target2": Text("Target2")},
          }),
        ),
        Some(text),
      )
    },
  )
)

[
  ("en", "One", "Cleanse Target1 + South + In"),
  ("en", "Two", "Cleanse Target1/Target2 + South + In"),
  ("en", "Many", "Cleanse Doom(s) + South + In"),
  ("ko", "One", "Target1 에스나 + 남쪽 + 안쪽"),
  ("ko", "Two", "Target1/Target2 에스나 + 남쪽 + 안쪽"),
  ("ko", "Many", "죽음의 선고 에스나 + 남쪽 + 안쪽"),
]->Array.forEach(((language, count, text)) =>
  checkAsync(
    "r12s-meteor",
    `translates directional Doom ${Driver.text(count)} guidance in ${Driver.text(language)}`,
    async () => {
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(
        translatedMessage(
          i18n,
          `meteorCleanse${Driver.text(count)}Avoid`,
          Some({
            values: dict{
              "target1": ContentRuntime.Text("Target1"),
              "target2": Text("Target2"),
              "direction": Text("southIn"),
            },
          }),
        ),
        Some(text),
      )
    },
  )
)

let recordTwoDoomTargets = (run: Driver.driver, pyretic) => {
  run.log(
    0.0,
    "PlayerStats 0C:24:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:4000174AE14AB6",
  )->ignore
  run.log(0.0, pattern)->ignore
  if pyretic {
    run.log(0.0, Input.gain("12A0", boss, player, None, None))->ignore
  }
  run.log(0.0, Input.gain("D24", boss, {id: "10000002", name: "Alpha"}, None, None))->ignore
  run.log(0.0, Input.gain("D24", boss, {id: "10000003", name: "Beta"}, None, None))->ignore
}
[
  (
    "en",
    "positions",
    "Cleanse Alpha/Beta + South + In",
    "Cleanse Alpha Beta + South + In",
    500.0,
    3000.0,
  ),
  (
    "en",
    "unavailable",
    "Cleanse Alpha/Beta + Avoid Earth Tower",
    "Cleanse Alpha Beta + Avoid Earth Tower",
    500.0,
    2600.0,
  ),
  ("en", "pyretic", "Cleanse Alpha/Beta", "Cleanse Alpha Beta", 100.0, 3000.0),
  (
    "ko",
    "positions",
    "Alpha/Beta 에스나 + 남쪽 + 안쪽",
    "Alpha Beta 에스나 + 남쪽 + 안쪽",
    500.0,
    3000.0,
  ),
  (
    "ko",
    "unavailable",
    "Alpha/Beta 에스나 + 땅 탑 피하기",
    "Alpha Beta 에스나 + 땅 탑 피하기",
    500.0,
    2600.0,
  ),
  ("ko", "pyretic", "Alpha/Beta 에스나", "Alpha Beta 에스나", 100.0, 3000.0),
]->Array.forEach(((language, branch, display, speech, dueMs, durationMs)) =>
  checkAsync(
    "r12s-meteor",
    `renders two Doom targets separately for display and speech in ${language} with ${branch}`,
    async () => {
      let run = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        prefix,
        None,
        None,
      )
      recordTwoDoomTargets(run, branch == "pyretic")->ignore
      let pending = run.tick(100.0)
      if branch != "pyretic" {
        let outcome =
          branch == "positions" ? playerPosition(500.0) : PositionQuery.UnavailableReply({})
        run.reply(500.0, run.request(Some(pending)), outcome)->ignore
      }
      let change = EncounterScenario.at(run.changes, 0)
      let reminder = switch change {
      | SessionFrame.Upsert({alert}) => alert
      | Retract(_) =>
        JsError.throwWithMessage("Expected a display and speech callout for the two Doom targets")
      }
      let speechKey = reminder.speechKey->Option.getOrThrow
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(pending.positionRequests->Array.length, branch == "pyretic" ? 0 : 1)
      equal(run.changes->Array.length, 1)
      partial(reminder, {"dueMs": dueMs, "durationMs": durationMs})
      equal(
        translatedMessage(i18n, reminder.messageKey, Some({values: ?renderValues(reminder)})),
        Some(display),
      )
      equal(
        translatedMessage(i18n, speechKey, Some({values: ?renderValues(reminder)})),
        Some(speech),
      )
      equal(
        run.alerts->Array.map(({messageKey}) => messageKey),
        branch == "pyretic" ? ["global.stopMoving"] : [],
      )
      equal(run.failures, [])
    },
  )
)

["doom", "missing"]->Array.forEach(mechanic =>
  check("r12s-meteor", `uses the shared query contract for ${mechanic} Doom handling`, () => {
    ["positions", "unavailable", "timeout", "stale"]->Array.forEach(
      kind => {
        let due = mechanic == "doom" ? 100.0 : 500.0
        let trigger =
          mechanic == "doom"
            ? Input.gain("D24", boss, {id: "10000002", name: "Other"}, None, None)
            : Input.action("B4F6", boss, None)
        let run = Driver.runEncounter(
          EncounterCompiler.unknown(registration.encounter),
          prefix->Array.concat([
            Driver.wire(
              Input.log(
                3.0,
                0.0,
                "PlayerStats 0C:24:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:4000174AE14AB6",
              ),
            ),
            Driver.wire(Input.log(4.0, 0.0, pattern)),
            Driver.wire(Input.log(5.0, 0.0, trigger)),
            Driver.wire(Input.tick(6.0, due)),
          ]),
          None,
          None,
        )
        let request = run.request(None)
        equal(run.session.alertChanges, [])
        equal(run.session.alerts, [])
        let firstResult =
          kind == "timeout"
            ? run.tick(due +. 1000.0)
            : run.reply(
                due +. 100.0,
                request,
                kind == "unavailable"
                  ? PositionQuery.UnavailableReply({})
                  : PositionQuery.Positions({
                      positions: [
                        {
                          actorId: player.id,
                          sampledAtMs: kind == "stale" ? 0.0 : due +. 100.0,
                          x: 110.0,
                          y: 100.0,
                        },
                      ],
                    }),
              )
        let result =
          kind == "stale"
            ? run.reply(due +. 200.0, request, playerPosition(due +. 200.0))
            : firstResult
        let directional = kind == "positions" || kind == "stale"
        let guidance = mechanic == "doom" ? "meteorCleanseOneAvoid" : "meteorAvoidEarth"
        let messageKey = directional ? guidance : `${Driver.text(guidance)}Pending`
        let wait = kind == "timeout" ? 1000.0 : kind == "stale" ? 200.0 : 100.0
        let alert = directional
          ? Replay.raw({
              "messageKey": messageKey,
              "speechKey": messageKey,
              "dueMs": due +. wait,
              "durationMs": 3000.0,
              "values": {"direction": "southIn"},
            })
          : Replay.raw({
              "messageKey": messageKey,
              "speechKey": messageKey,
              "dueMs": due +. wait,
              "durationMs": 3000.0 -. wait,
            })
        let expectedChange = {"kind": "upsert", "operation": "emitted", "alert": alert}
        equal(firstResult.alerts, [])
        partial(firstResult.alertChanges, kind == "stale" ? [] : [expectedChange])
        partial(result.alertChanges, [{"kind": "upsert", "operation": "emitted", "alert": alert}])
        equal(run.failures, [])
      },
    )
  })
)

check(
  "r12s-meteor",
  "announces Doom cleansing without requesting movement evidence during Pyretic",
  () => {
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      prefix,
      None,
      None,
    )
    run.log(
      0.0,
      "PlayerStats 0C:24:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:4000174AE14AB6",
    )->ignore
    run.log(0.0, Input.gain("12A0", boss, player, None, None))->ignore
    run.log(0.0, Input.gain("D24", boss, {id: "10000002", name: "Other"}, None, None))->ignore
    let current = run.tick(100.0)
    equal(current.positionRequests, [])
    partial(
      current.alertChanges,
      [
        {
          "kind": "upsert",
          "alert": {
            "messageKey": "meteorCleanseOne",
            "speechKey": "meteorCleanseOne",
            "values": {"target1": "Other"},
            "dueMs": 100.0,
            "durationMs": 3000.0,
          },
        },
      ],
    )
    equal(run.failures, [])
  },
)

[
  (true, false, true, Some("idyllicFireEarthTowerLater")),
  (false, true, true, Some("idyllicHolyTowerLater")),
  (false, false, true, None),
  (false, true, false, None),
]->Array.forEach(((self, roster, distinct, expected)) =>
  check(
    "r12s-meteor",
    `derives tower eligibility from closed evidence (self ${Driver.text(
        self,
      )}, roster ${Driver.text(roster)}, distinct ${Driver.text(distinct)})`,
    () => {
      let party = Array.fromInitializer(
        ~length=8,
        ordinal => {
          let index = Int.toFloat(ordinal)
          hex(268435457.0 +. index)->String.toUpperCase
        },
      )
      let hits = self ? [player.id] : party->Array.slice(~start=1, ~end=5)
      let run = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        prefix,
        None,
        None,
      )
      if roster {
        run.log(0.0, `PartyList 0B:8:${Driver.text(party->Array.join(":"))}`)->ignore
      }
      run.log(0.0, Input.cast("B509", boss, None, None))->ignore
      run.log(2400.0, Input.action("BE95", boss, None))->ignore
      hits->Array.forEachWithIndex(
        (id, ordinal) => {
          let index = Int.toFloat(ordinal)
          run.log(
            3000.0 +. index,
            Input.gain("1044", boss, {id: distinct ? id : "10000002", name: "Other"}, None, None),
          )->ignore
        },
      )
      let current = run.tick(3100.0)
      partial(
        run.alerts->Array.filter(alert => alert.messageKey->String.endsWith("TowerLater")),
        expected == None
          ? []
          : [
              {
                "messageKey": expected->Option.getOrThrow,
                "dueMs": self ? 3000.0 : 3100.0,
                "durationMs": 3000.0,
                "severity": "info",
              },
            ],
      )
      equal(current.contentFailures, [])
    },
  )
)

check(
  "r12s-meteor",
  "announces a personal light hit immediately during another player's collection window",
  () => {
    let run = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      prefix,
      None,
      None,
    )
    run.log(0.0, Input.action("B4F2", boss, None))->ignore
    run.log(3000.0, Input.gain("1044", boss, {id: "10000002", name: "Other"}, None, None))->ignore
    partial(
      run.log(3050.0, Input.gain("1044", boss, player, None, None)).alerts,
      [
        {
          "messageKey": "idyllicFireEarthTowerLater",
          "dueMs": 3050.0,
          "durationMs": 3000.0,
          "severity": "info",
        },
      ],
    )
    equal(run.tick(3200.0).alerts, [])
    equal(run.failures, [])
  },
)

["none", "dn", "zenith", "nukemaru"]->Array.forEach(strategy =>
  checkAsync(
    "r12s-meteor",
    `uses ${strategy} Portent guidance only at the configured deadline`,
    async () => {
      let {frames, session: current} = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        prefix->Array.concat([
          Driver.wire(
            Input.log(3.0, 0.0, Input.gain("129E", boss, player, Some("00"), Some(10.0))),
          ),
          Driver.wire(Input.tick(4.0, 4699.0)),
          Driver.wire(Input.tick(5.0, 4700.0)),
        ]),
        Some("r12s"),
        portent(strategy),
      )
      equal(frames->Array.slice(~start=0, ~end=-1)->Array.flatMap(frame => frame.alerts), [])
      partial(current.alerts, [{"messageKey": `portentWind${strategy}`, "dueMs": 4700.0}])
      let i18n = await ContentRuntime.createI18n("ko", registration.catalogs)
      equal(translated(i18n, `portentWind${strategy}`, None)->Option.isSome, true)
      equal(current.contentFailures, [])
    },
  )
)

["none", "dn", "zenith", "nukemaru"]->Array.forEach(strategy =>
  checkAsync(
    "r12s-meteor",
    `localizes every ${strategy} Portent assignment without mixing self and bait instructions`,
    async () => {
      let i18n = await ContentRuntime.createI18n("ko", registration.catalogs)
      ["Dark", "Fire", "Earth"]->Array.forEach(
        element => {
          let self = element == "Dark"
          let inputs = prefix->Array.copy
          if !self {
            inputs
            ->Array.push(
              Driver.wire(Input.log(3.0, 0.0, Input.gain("1044", boss, player, None, None))),
            )
            ->ignore
          }
          if element == "Fire" {
            inputs
            ->Array.push(
              Driver.wire(Input.log(4.0, 1.0, Input.gain("12A0", boss, player, None, None))),
            )
            ->ignore
          }
          let {session: current} = Driver.runEncounter(
            EncounterCompiler.unknown(registration.encounter),
            inputs->Array.concat([
              Driver.wire(
                Input.log(
                  Int.toFloat(inputs->Array.length + 1),
                  2.0,
                  Input.gain(
                    "129F",
                    boss,
                    self ? player : {id: "10000002", name: "Other"},
                    Some("00"),
                    Some(10.0),
                  ),
                ),
              ),
              Driver.wire(Input.tick(Int.toFloat(inputs->Array.length + 2), 4702.0)),
            ]),
            Some("r12s"),
            portent(strategy),
          )
          partial(current.alerts, [{"messageKey": `portent${Driver.text(element)}${strategy}`}])
          equal(
            translated(i18n, `portent${Driver.text(element)}${strategy}`, None)->Option.isSome,
            true,
          )
          equal(current.contentFailures, [])
        },
      )
    },
  )
)

check(
  "r12s-meteor",
  "collects each meteor target once per pull in live input and routed replay",
  () => {
    let other: Input.actor = {id: "10000002", name: "Other"}
    let inputs =
      prefix
      ->Array.copy
      ->Array.concat([
        Driver.wire(Input.log(3.0, 0.0, Input.gain("12A1", boss, player, None, None))),
        Driver.wire(Input.log(4.0, 1.0, pattern)),
        Driver.wire(Input.log(5.0, 2.0, Input.gain("12A0", boss, other, None, None))),
        Driver.wire(Input.log(6.0, 3.0, Input.gain("1044", boss, other, None, None))),
        Driver.wire(Input.log(7.0, 4.0, Input.gain("1044", boss, other, None, None))),
        Driver.wire(Input.log(8.0, 5.0, Input.gain("1044", boss, player, None, None))),
        Driver.wire(Input.log(9.0, 6.0, Input.gain("D24", boss, other, None, None))),
        Driver.wire(
          Input.log(10.0, 7.0, Input.gain("00d24", boss, {...other, name: "Updated"}, None, None)),
        ),
        Driver.wire(Input.log(11.0, 8.0, Input.gain("12A0", boss, player, None, None))),
        Driver.wire(Input.log(12.0, 9.0, "Director 21:80034E6C:4000000F:52F:00:00:00")),
        Driver.wire(Input.log(13.0, 10.0, pattern)),
        Driver.wire(Input.log(14.0, 100.0, Input.cast("B4F7", boss, None, None))),
        Driver.wire(Input.tick(15.0, 1100.0)),
      ])
    let sourceId = "meteor"
    let {id, zoneIds, encounter} = registration
    let live = Driver.runEncounter(
      EncounterCompiler.unknown(encounter),
      inputs,
      Some(sourceId),
      None,
    )
    let route: EncounterRouter.route = {
      id,
      zoneIds,
      encounter: EncounterCompiler.unknown(encounter),
    }
    let routed = Replay.runRouted(
      [route],
      sourceId,
      inputs->Array.map(routedInput(sourceId, _)),
      Some({logLanguage: "en"}),
    )
    let empty = {
      "pattern": "EarthFirst",
      "pyretic": false,
      "lightResistanceDown": false,
      "lightPlayers": dict{},
      "dooms": dict{},
    }
    let routedFrames =
      routed.frames->Array.map((frame: RoutedSession.stepResult) => frame.state.session)
    [live.frames, routedFrames]->Array.forEach(frames => {
      let meteorAt = index =>
        EncounterScenario.at(frames, index).SessionFrame.sharedState->Option.flatMap(
          state => state->Dict.get("meteor"),
        )
      equal(meteorAt(4), Some(empty))
      equal(
        meteorAt(5),
        Some({
          "pattern": "EarthFirst",
          "pyretic": false,
          "lightResistanceDown": false,
          "lightPlayers": dict{"10000002": true},
          "dooms": dict{},
        }),
      )
      equal(
        EncounterScenario.at(frames, 10).sharedState->Option.flatMap(
          state => state->Dict.get("mutation"),
        ),
        Some("alpha"),
      )
      equal(
        meteorAt(10),
        Some({
          "pattern": "EarthFirst",
          "pyretic": true,
          "lightResistanceDown": true,
          "lightPlayers": dict{"10000001": true, "10000002": true},
          "dooms": dict{"10000002": "Updated"},
        }),
      )
      equal(meteorAt(12), Some(empty))
      partial(EncounterScenario.at(frames, 13).positionRequests, [{"timeoutMs": 1000.0}])
      partial(
        EncounterScenario.at(frames, 14).alertChanges,
        [
          {
            "kind": "upsert",
            "operation": "emitted",
            "alert": {
              "messageKey": "meteorAvoidEarthPending",
              "dueMs": 1100.0,
              "durationMs": 500.0,
            },
          },
        ],
      )
      equal(frames->Array.flatMap(frame => frame.SessionFrame.contentFailures), [])
    })
  },
)

check("r12s-meteor", "requires a single NPC and coordinate from the same memory addition", () => {
  let run = Driver.runEncounter(
    EncounterCompiler.unknown(registration.encounter),
    prefix,
    None,
    None,
  )
  run.log(1.0, pattern ++ ":PosX:90")->ignore
  run.log(2.0, pattern ++ ":BNpcID:1EBF25")->ignore
  run.log(3.0, "261 105:Add:40000010:BNpcID:1EBF27")->ignore
  run.log(4.0, "261 105:Add:40000010:PosX:82")->ignore
  run.log(5.0, "261 105:Change:40000010:BNpcID:1EBF27:PosX:82")->ignore
  partial(
    run.session.sharedState->Option.flatMap(state => state->Dict.get("meteor")),
    {"pattern": "Unknown"},
  )
  run.log(6.0, "261 105:Add:40000010:BNpcID:001ebf25:PosX:82")->ignore
  partial(
    run.session.sharedState->Option.flatMap(state => state->Dict.get("meteor")),
    {"pattern": "WindFirst"},
  )
  equal(run.failures, [])
})

check(
  "r12s-meteor",
  "replaces corrected personal Portent advice and skips a removed assignment",
  () => {
    let run = createDriver(
      registration,
      "r12s",
      None,
      Some(dict{"dt-raid-r12s.portentStrategy": "dn"}),
    )
    run.next(Driver.wire(Input.zone(1.0, 0.0, "52F")))->ignore
    run.log(1.0, "ChangePrimaryPlayer 02:10000001:Player")->ignore
    run.log(100.0, Input.gain("129E", boss, player, Some("00"), Some(10.0)))->ignore
    run.log(200.0, Input.gain("129F", boss, player, Some("00"), Some(10.0)))->ignore
    equal(run.tick(4800.0).alerts, [])
    partial(run.tick(4900.0).alerts, [{"messageKey": "portentDarkdn"}])
    run.log(12000.0, Input.gain("129E", boss, player, Some("00"), Some(10.0)))->ignore
    run.log(
      13000.0,
      "StatusRemove 1E:129E:Effect:0.00:40000001:Lindwurm:10000001:Player:00:50000:50000",
    )->ignore
    equal(run.tick(16700.0).alerts, [])
  },
)
