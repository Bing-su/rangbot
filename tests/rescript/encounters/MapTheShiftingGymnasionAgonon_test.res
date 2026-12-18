open FieldContentScenario
type cluster = {source: string, first: string, sibling: string, messageKey: string}
let id = "ew-map-the-shifting-gymnasion-agonon"
let zoneId = "463"
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Other"}
let registration = registration(id)
let start = (~language="en", ()) => {
  let run = createDriver(registration, id, Some(language), None)
  run.next(Driver.wire(Input.zone(1.0, 0.0, zoneId)))->ignore
  run
}
let spawn = (actorId, name, npcNameId) => {
  `AddCombatant 03:${actorId}:${name}:00:64:0000:00::${Driver.text(
      npcNameId,
    )}:1:100:100:0:0:0:0:0:0:0:0`
}
check(
  "the-shifting-gymnasion-agonon",
  "coalesces Lampas and Lyssa spawns and announces a separate Mandragorai group",
  () => {
    let run = start()
    let lyssa = run.log(100.0, spawn("40000001", "Gymnasiou Lyssa", 12035.0))
    let alsoLampas = run.log(200.0, spawn("40000002", "Gymnasiou Lampas", 12034.0))
    let mandragora = run.log(300.0, spawn("40000003", "Gymnastic Eggplant", 12037.0))
    let nextMandragora = run.log(400.0, spawn("40000004", "Gymnastic Queen", 12040.0))
    let newLampas = run.log(1100.0, spawn("40000005", "Gymnasiou Lampas", 12034.0))
    partial(
      lyssa.alerts,
      [{"messageKey": "rareSpawn", "severity": "info", "values": {"name": "Gymnasiou Lyssa"}}],
    )
    equal(alsoLampas.alerts, [])
    partial(mandragora.alerts, [{"messageKey": "mandragorasSpawn", "dueMs": 300.0}])
    equal(nextMandragora.alerts, [])
    partial(newLampas.alerts, [{"messageKey": "rareSpawn", "values": {"name": "Gymnasiou Lampas"}}])
  },
)

(
  [
    {source: "Gymnasiou Satyros", first: "7DDB", sibling: "7DDD", messageKey: "avoidGreenNails"},
    {source: "Gymnasiou Satyros", first: "7DE1", sibling: "7DE0", messageKey: "global.getOut"},
    {
      source: "Gymnasiou Meganereis",
      first: "7E02",
      sibling: "7E01",
      messageKey: "global.knockback",
    },
    {source: "Verdant Plume", first: "7E11", sibling: "7E11", messageKey: "getUnderVerdantPlume"},
  ]: array<cluster>
)->Array.forEach(({source, first, sibling, messageKey}) =>
  check(
    "the-shifting-gymnasion-agonon",
    `coalesces clustered ${Driver.text(
        messageKey,
      )} casts and warns when only the later cast survives`,
    () => {
      let run = start()
      let cast = (abilityId, sourceId) =>
        Input.cast(abilityId, {id: sourceId, name: source}, None, None)
      partial(run.log(100.0, cast(first, "40000001")).alerts, [{"messageKey": messageKey}])
      equal(run.log(1099.0, cast(sibling, "40000002")).alerts, [])
      partial(
        run.log(1100.0, cast(sibling, "40000003")).alerts,
        [{"messageKey": messageKey, "dueMs": 1100.0}],
      )
    },
  )
)

check(
  "the-shifting-gymnasion-agonon",
  "uses only the local marker target without knowing the prior summon",
  () => {
    let run = start()
    let marker = (target: Input.actor, ~markerId="006F", ()) =>
      `TargetIcon 1B:${Driver.text(target.id)}:${Driver.text(target.name)}:0000:0000:${Driver.text(
          markerId,
        )}:0000:0000:0000`
    equal(run.log(100.0, marker(player, ())).alerts, [])
    run.next(
      Driver.wire({
        "kind": "playerSnapshot",
        "elapsedMs": 200.0,
        "playerId": player.id,
        "playerName": player.name,
        "job": 19.0,
      }),
    )->ignore
    equal(run.log(300.0, marker(other, ())).alerts, [])
    equal(run.log(400.0, marker(player, ~markerId="0070", ())).alerts, [])
    partial(
      run.log(500.0, marker(player, ())).alerts,
      [{"messageKey": "placeMarkerOnWall", "severity": "alert"}],
    )
  },
)

[
  ("7A6", "marchForward"),
  ("7A7", "marchBackward"),
  ("7A8", "marchLeft"),
  ("7A9", "marchRight"),
]->Array.forEach(((effectId, messageKey)) =>
  check(
    "the-shifting-gymnasion-agonon",
    `maps local Brainstorm effect ${effectId} even if its cast is missing`,
    () => {
      let run = start(~language="ko", ())
      run.next(
        Driver.wire({
          "kind": "playerSnapshot",
          "elapsedMs": 0.0,
          "playerId": player.id,
          "playerName": player.name,
          "job": 19.0,
        }),
      )->ignore
      let narkissos: Input.actor = {id: "40000001", name: "나르키소스"}
      let wrongSource: Input.actor = {id: "40000002", name: "김나시온 사자"}
      equal(run.log(100.0, Input.gain(effectId, wrongSource, player, None, None)).alerts, [])
      equal(run.log(200.0, Input.gain(effectId, narkissos, other, None, None)).alerts, [])
      partial(
        run.log(
          300.0,
          Input.gain(effectId->String.toLowerCase, narkissos, player, None, None),
        ).alerts,
        [{"messageKey": messageKey, "severity": "info", "dueMs": 300.0}],
      )
    },
  )
)

[
  ("en", "Gymnasiou Acheloios", "Dodge Rotating Cleaves"),
  ("ko", "김나시온 아켈로오스", "회전하는 부채꼴 공격 피하기"),
]->Array.forEach(((language, source, text)) =>
  checkAsync(
    "the-shifting-gymnasion-agonon",
    `renders a rotation warning without asserting a fixed quadruple pattern in ${language}`,
    async () => {
      let run = start(~language, ())
      let actor: Input.actor = {id: "40000001", name: source}
      let double = run.log(100.0, Input.cast("7E19", actor, None, None))
      let quadruple = run.log(200.0, Input.cast("7E18", actor, None, None))
      partial(double.alerts, [{"messageKey": "global.leftThenRight"}])
      partial(
        quadruple.alerts,
        [
          {
            "messageKey": "dodgeRotatingCleaves",
            "speechKey": "dodgeRotatingCleaves",
            "severity": "alert",
          },
        ],
      )
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      equal(translated(i18n, "dodgeRotatingCleaves", None), Some(text))
    },
  )
)

check(
  "the-shifting-gymnasion-agonon",
  "gives a generic, named or personal stack according to the observed target",
  () => {
    let run = start()
    run.next(
      Driver.wire({
        "kind": "playerSnapshot",
        "elapsedMs": 0.0,
        "playerId": player.id,
        "playerName": player.name,
        "job": 19.0,
      }),
    )->ignore
    let lyssa: Input.actor = {id: "40000001", name: "Lyssa Chrysine"}
    partial(
      run.log(100.0, Input.cast("7E3A", lyssa, None, None)).alerts,
      [{"messageKey": "global.stackMarker"}],
    )
    partial(
      run.log(200.0, Input.cast("7E3A", lyssa, Some(other), None)).alerts,
      [{"messageKey": "global.stackOnPlayer", "values": {"player": "Other"}}],
    )
    partial(
      run.log(300.0, Input.cast("7E3A", lyssa, Some(player), None)).alerts,
      [{"messageKey": "global.stackOnYou"}],
    )
  },
)

[
  ("7E19", "Gymnasiou Acheloios", "global.leftThenRight", "Left", "Right", "왼쪽", "오른쪽"),
  ("7DF9", "Gymnasiou Styphnolobion", "outThenIn", "Out", "In", "밖으로", "안으로"),
  ("7E36", "Lyssa Chrysine", "outThenIn", "Out", "In", "밖으로", "안으로"),
  ("7E38", "Lyssa Chrysine", "inThenOut", "In", "Out", "안으로", "밖으로"),
]->Array.forEach(((abilityId, name, key, enFirst, enSecond, koFirst, koSecond)) =>
  checkAsync(
    "the-shifting-gymnasion-agonon",
    `displays and speaks the ordered movements for ${abilityId}`,
    async () => {
      let run = start()
      let alert = at(
        run.log(100.0, Input.cast(abilityId, {id: "40000001", name}, None, None)).alerts,
        0,
      )
      equal(alert.messageKey, key)
      let speechKey =
        alert.speechKey->Option.getOrThrow(~message="Expected audible movement guidance")
      let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
      equal(translatedMessage(i18n, key, Some({language: "en"})), Some(`${enFirst} => ${enSecond}`))
      equal(translatedMessage(i18n, key, Some({language: "ko"})), Some(`${koFirst} => ${koSecond}`))
      equal(
        translatedMessage(i18n, speechKey, Some({language: "en"})),
        Some(`${enFirst} then ${enSecond}`),
      )
      equal(
        translatedMessage(i18n, speechKey, Some({language: "ko"})),
        Some(`${koFirst} 그리고 ${koSecond}`),
      )
    },
  )
)
