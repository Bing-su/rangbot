open EncounterTimelineScenario
open R12sDoorbossModel
let registration = registration("dt-raid-r12s")
let boss: Input.actor = {id: "40000001", name: "Lindwurm"}
let player: Input.actor = {id: "10000001", name: "Player"}
let blob = (x, y, ~extras="", ()) =>
  `261 105:Add:40000010:BNpcID:1EBF29:PosX:${x}:PosY:${y}${Driver.text(extras)}`
let cast = ability => Input.cast(ability, boss, None, None)
let log = (sequence, elapsedMs, line) => Driver.wire(Input.log(sequence, elapsedMs, line))
check(
  "r12s-doorboss",
  "collects stage-specific blob geometry and refuses missing or duplicate coordinates",
  () => {
    let first = observeBlob(initialDoorboss(), {x: 113.0, y: 88.5})
    let curtainPattern = observeBlob(first, {x: 110.0, y: 87.0})
    let stack = observeBlob(curtainPattern, {x: 111.0, y: 96.5})
    partial(stack, {"act1Corner": "NW", "curtainCorner": "NW", "stackCorner": "NE"})
    equal(observeBlob(initialDoorboss(), {x: 113.0, y: 87.9}).act1Corner, Null.null)
    let {session: current} = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      [
        Driver.wire(Input.zone(1.0, 0.0, "52F")),
        log(2.0, 0.0, blob("", "88.5", ())),
        log(3.0, 1.0, blob("113", "88.5", ~extras=":PosX:88", ())),
      ],
      None,
      None,
    )
    partial(current.sharedState, {"doorboss": {"act1Corner": Null.null}})
    equal(current.alerts, [])
  },
)

check(
  "r12s-doorboss",
  "uses distinct orb actors rather than duplicate lines to infer the purple side",
  () => {
    let state = ref(initialDoorboss())
    ["one", "one", "two", "three"]->Array.forEach(id => {
      state := observeOrb(state.contents, id, R12sDoorbossModel.Green, 90.0)
    })
    equal(state.contents.purpleSide, Null.null)
    state := observeOrb(state.contents, "four", R12sDoorbossModel.Green, 90.0)
    equal(state.contents.purpleSide, "right")
    equal(
      observeOrb(state.contents, "purple", R12sDoorbossModel.Purple, 90.0).conflictingOrbs,
      true,
    )
  },
)

check(
  "r12s-doorboss",
  "assigns opposite Act 1 safe positions to tanks and party without assuming an unobserved side",
  () => {
    let state = {...initialDoorboss(), act1Corner: Null.make(R12sDoorbossModel.NW)}
    equal(actOneSafeSpots(state, true), ["NW", "E"])
    equal(actOneSafeSpots({...state, reach: Null.make("E")}, true), ["NW"])
    equal(actOneSafeSpots({...state, reach: Null.make("E")}, false), ["E"])
    equal(actOneSafeSpots({...state, reach: Null.make("W")}, true), ["E"])
    equal(actOneSafeSpots({...state, reach: Null.make("W")}, false), ["NW"])
  },
)

[R12sDoorbossModel.NE, NW]->Array.forEach(corner =>
  check("r12s-doorboss", `solves every Curtain Call quadrant for ${Driver.text(corner)}`, () => {
    equal(curtainSafeSpot(Null.make(corner), {x: 90.0, y: 100.0}), Some(Driver.text(corner)))
    equal(curtainSafeSpot(Null.make(corner), {x: 110.0, y: 90.0}), Some(Driver.text(corner)))
    equal(
      curtainSafeSpot(Null.make(corner), {x: 90.0, y: 110.0}),
      Some(corner == R12sDoorbossModel.NE ? "SW" : "NW"),
    )
    equal(
      curtainSafeSpot(Null.make(corner), {x: 100.0, y: 110.0}),
      Some(corner == R12sDoorbossModel.NE ? "NE" : "SE"),
    )
    equal(curtainSafeSpot(Null.null, {x: 90.0, y: 110.0}), None)
  })
)

let curtain = strategy => {
  Driver.runEncounter(
    EncounterCompiler.unknown(registration.encounter),
    [
      Driver.wire(Input.zone(1.0, 0.0, "52F")),
      log(2.0, 0.0, `ChangePrimaryPlayer 02:${Driver.text(player.id)}:${Driver.text(player.name)}`),
      log(3.0, 1.0, blob("113", "88.5", ())),
      log(4.0, 2.0, blob("110", "87", ())),
      log(5.0, 100.0, cast("BEC0")),
      log(6.0, 200.0, Input.gain("1291", boss, player, None, None)),
      log(
        7.0,
        300.0,
        `StatusRemove 1E:1291:Chains:0.00:${Driver.text(boss.id)}:${Driver.text(
            boss.name,
          )}:${Driver.text(player.id)}:${Driver.text(player.name)}:00:50000:50000`,
      ),
    ],
    Some("r12s"),
    Some({logLanguage: "unknown", options: dict{"dt-raid-r12s.curtainCallStrat": strategy}}),
  )
}
check(
  "r12s-doorboss",
  "keeps basic Curtain Call guidance independent of host position support",
  () => {
    let {session: current} = curtain("none")
    equal(current.positionRequests, [])
    partial(
      current.alertChanges,
      [
        {
          "kind": "upsert",
          "alert": {
            "messageKey": "curtainSafeTwo",
            "values": {"first": "NW", "second": "SE"},
            "dueMs": 300.0,
            "durationMs": 3000.0,
          },
        },
      ],
    )
    equal(current.contentFailures, [])
  },
)

["positions", "unavailable", "timeout", "stale"]->Array.forEach(kind =>
  check(
    "r12s-doorboss",
    `handles a self-position query outcome ${kind} without guessing a location`,
    () => {
      let run = curtain("ns")
      let early = EncounterScenario.at(run.session.alertChanges, 0)
      partial(
        early,
        {
          "kind": "upsert",
          "alert": {
            "messageKey": "avoidBlobs",
            "speechKey": "avoidBlobs",
            "dueMs": 300.0,
            "durationMs": 3000.0,
          },
        },
      )
      if kind == "timeout" {
        run.tick(1300.0)->ignore
      } else {
        run.reply(
          400.0,
          run.request(None),
          kind == "unavailable"
            ? PositionQuery.UnavailableReply({})
            : PositionQuery.Positions({
                positions: [
                  {
                    actorId: player.id,
                    sampledAtMs: kind == "stale" ? 0.0 : 400.0,
                    x: 110.0,
                    y: 110.0,
                  },
                ],
              }),
        )->ignore
      }
      partial(
        run.session.alerts,
        kind == "positions"
          ? [
              {
                "messageKey": "global.dirSE",
                "speechKey": "global.dirSE",
                "display": false,
                "dueMs": 400.0,
                "durationMs": 2900.0,
              },
            ]
          : [],
      )
      partial(
        run.session.alertChanges,
        kind == "positions"
          ? [
              {
                "id": switch early {
                | SessionFrame.Upsert({id}) | Retract({id}) => id
                },
                "kind": "upsert",
                "alert": {
                  "messageKey": "global.dirSE",
                  "speechKey": None,
                  "dueMs": 400.0,
                  "durationMs": 2900.0,
                },
              },
            ]
          : [],
      )
      equal(run.failures, [])
    },
  )
)

check("r12s-doorboss", "recovers Curtain Call direction once and retracts it on wipe", () => {
  let run = curtain("ns")
  let request = run.request(None)
  partial(request, {"maxAgeMs": 100.0, "timeoutMs": 1000.0})
  let id =
    run.session.alertChanges
    ->Array.get(0)
    ->Option.map(change =>
      switch change {
      | SessionFrame.Upsert({id}) | Retract({id}) => id
      }
    )
  equal(
    run.reply(
      400.0,
      request,
      PositionQuery.Positions({
        positions: [{actorId: player.id, sampledAtMs: 0.0, x: 110.0, y: 110.0}],
      }),
    ).alertChanges,
    [],
  )
  let fresh = PositionQuery.Positions({
    positions: [{actorId: player.id, sampledAtMs: 600.0, x: 110.0, y: 110.0}],
  })
  partial(
    run.reply(600.0, request, fresh).alertChanges,
    [
      {
        "id": id,
        "kind": "upsert",
        "alert": {
          "messageKey": "global.dirSE",
          "speechKey": None,
          "dueMs": 600.0,
          "durationMs": 2700.0,
        },
      },
    ],
  )
  run.reply(700.0, request, fresh)->ignore
  partial(
    run.alerts->Array.filter(({messageKey}) => messageKey == "global.dirSE"),
    [{"speechKey": "global.dirSE", "display": false, "dueMs": 600.0}],
  )
  equal(
    run.log(800.0, "Director 21:80034E6C:4000000F:52F:00:00:00").alertChanges,
    [{"id": id, "kind": "retract"}],
  )
  equal(run.failures, [])
})

["40C", "40D", "40E", "40F"]->Array.forEach(count =>
  checkAsync(
    "r12s-doorboss",
    `combines personal ${count} cleave evidence with the delayed spread call`,
    async () => {
      let {session: current} = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        [
          Driver.wire(Input.zone(1.0, 0.0, "52F")),
          log(
            2.0,
            0.0,
            `ChangePrimaryPlayer 02:${Driver.text(player.id)}:${Driver.text(player.name)}`,
          ),
          log(3.0, 1.0, Input.gain("1299", boss, player, None, None)),
          log(4.0, 100.0, Input.gain("DE6", boss, player, Some(count), None)),
          Driver.wire(Input.tick(5.0, 201.0)),
        ],
        None,
        None,
      )
      partial(current.alerts, [{"messageKey": "grotesquerieSpreadCleave", "durationMs": 17000.0}])
      let i18n = await ContentRuntime.createI18n("ko", registration.catalogs)
      equal(
        translatedMessage(
          i18n,
          "grotesquerieSpreadCleave",
          Some({values: ?alertValues(current.alerts->Array.get(0))}),
        )->Option.isSome,
        true,
      )
      equal(current.contentFailures, [])
    },
  )
)
