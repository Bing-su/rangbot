open FieldContentScenario
let player: Input.actor = {id: "10000001", name: "Player"}
let mate: Input.actor = {id: "10000002", name: "Party Member"}
let outsider: Input.actor = {id: "10000003", name: "Other Player"}
let yilan: Input.actor = {id: "40000001", name: "윌란"}
let daivadipa: Input.actor = {id: "40000002", name: "다이바디파"}
let sphatika: Input.actor = {id: "40000003", name: "스파티카"}
let narrowRift: Input.actor = {id: "40000004", name: "내로 리프트"}
let chi: Input.actor = {id: "40000005", name: "키"}
let ker: Input.actor = {id: "40000006", name: "케르"}
let findRegistration = id => {
  let registration = registration(`ew-hunt-${id}`)

  registration
}
type encounterRun = {driver: Driver.driver, registration: EncounterRegistry.registration}
type speech = {en: string, ko: string}
let start = id => {
  let registration = findRegistration(id)
  let driver = createDriver(registration, "endwalker-hunt", Some("ko"), None)
  driver.next(
    Driver.wire(Input.zone(1.0, 0.0, registration.zoneIds->Array.get(0)->Option.getOr(""))),
  )->ignore
  ({driver, registration}: encounterRun)
}
[
  ("sugriva", "수그리바", "6A55", "global.getIn", "alert", "In", "안으로", None),
  (
    "sugriva",
    "수그리바",
    "6A53",
    "knockbackStack",
    "info",
    "Knockback Stack",
    "넉백 + 쉐어",
    None,
  ),
  ("arch-eta", "아치 에타", "6A86", "getFront", "alert", "Get Front", "앞으로", None),
  (
    "fan-ail",
    "판 아일",
    "6AED",
    "global.awayFromFront",
    "alert",
    "Away From Front",
    "대상 전방 피하기",
    None,
  ),
  (
    "chi",
    "키",
    "6565",
    "sidesBack",
    "info",
    "Sides => Back",
    "옆으로 => 뒤로",
    Some({en: "Sides then Back", ko: "옆으로 그리고 뒤로"}),
  ),
  (
    "narrow-rift",
    "내로 리프트",
    "6AC3",
    "outThenIn",
    "info",
    "Out => In",
    "밖으로 => 안으로",
    Some({en: "Out then In", ko: "밖으로 그리고 안으로"}),
  ),
  (
    "daivadipa",
    "다이바디파",
    "6782",
    "blueThenRed",
    "alert",
    "Blue => Red",
    "파랑 => 빨강",
    Some({en: "Blue then Red", ko: "파랑 그리고 빨강"}),
  ),
  (
    "ophioneus",
    "오피오네우스",
    "6ACD",
    "followJump",
    "alert",
    "Follow Jump => Under",
    "점프 따라가기 => 보스 아래로",
    Some({en: "Follow Jump then Under", ko: "점프 따라가기 그리고 보스 아래로"}),
  ),
  (
    "gurangatch",
    "구랑가치",
    "6B65",
    "global.rightThenLeft",
    "alarm",
    "Right => Left",
    "오른쪽 => 왼쪽",
    Some({en: "Right then Left", ko: "오른쪽 그리고 왼쪽"}),
  ),
]->Array.forEach(((id, source, ability, key, severity, en, ko, speech)) =>
  checkAsync(
    "thavnair-ultima-hunts",
    `warns for ${id} cast ${ability} in combat and renders both languages`,
    async () => {
      let {driver, registration} = start(id)
      let cast = Input.cast(ability, {id: "40000001", name: source}, None, None)
      equal(driver.log(100.0, cast).alerts, [])
      driver.log(200.0, "260 104:1:0:1:0")->ignore
      equal(driver.log(300.0, cast).alerts, [])
      driver.log(400.0, "260 104:1:1:0:1")->ignore
      let frame = driver.log(500.0, cast)
      partial(frame.alerts, [{"messageKey": key, "severity": severity, "dueMs": 500.0}])
      let speechKey =
        frame.alerts
        ->Array.get(0)
        ->Option.flatMap(alert => alert.SessionFrame.speechKey)
        ->Option.getOrThrow(~message="Expected audible hunt guidance")
      let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
      equal(translatedMessage(i18n, key, Some({language: "en"})), Some(en))
      equal(translatedMessage(i18n, key, Some({language: "ko"})), Some(ko))
      equal(
        translatedMessage(i18n, speechKey, Some({language: "en"})),
        Some(speech->Option.map(text => text.en)->Option.getOr(en)),
      )
      equal(
        translatedMessage(i18n, speechKey, Some({language: "ko"})),
        Some(speech->Option.map(text => text.ko)->Option.getOr(ko)),
      )
    },
  )
)

["3BC", "3BD", "3BE", "3BF", "3C0", "3C1"]->Array.forEach(zone =>
  check(
    "thavnair-ultima-hunts",
    `routes Ker's shared SS rules in ${zone} and requires the source actor`,
    () => {
      let {id, encounter, zoneIds} = findRegistration("ker")
      let sourceId = "endwalker-hunt"
      let log = (sequence, atMs, line) =>
        Replay.raw({
          "kind": "log",
          "elapsedMs": atMs,
          "sequence": sequence,
          "sourceId": sourceId,
          "line": Input.log(sequence, atMs, line).line,
          "imported": false,
        })
      let route: EncounterRouter.route = {id, encounter: Replay.raw(encounter), zoneIds}
      let {current, frames} = Replay.runRouted(
        [route],
        sourceId,
        [
          Replay.raw({
            "kind": "zoneSnapshot",
            "elapsedMs": 0.0,
            "sequence": 1.0,
            "sourceId": sourceId,
            "zoneId": zone,
          }),
          log(2.0, 100.0, "260 104:0:1:0:1"),
          log(3.0, 200.0, Input.cast("6BFB", {...ker, name: "키"}, None, None)),
          log(4.0, 300.0, Input.cast("6BFB", ker, None, None)),
        ],
        Some({logLanguage: "ko", options: Dict.make()}),
      )
      equal(zoneIds->Array.includes(zone), true)
      equal(at(frames, 2).RoutedSession.state.session.alerts, [])
      partial(current.session.alerts, [{"messageKey": "global.goLeft", "severity": "alert"}])
    },
  )
)

check(
  "thavnair-ultima-hunts",
  "keeps Yilan's personal delayed march at four seconds before expiry across combat exit",
  () => {
    let {driver} = start("yilan")
    driver.next(
      Driver.wire({
        "kind": "playerSnapshot",
        "elapsedMs": 0.0,
        "playerId": player.id,
        "job": JobIds.jobIds.drg->Int.toFloat,
      }),
    )->ignore
    driver.log(50.0, "260 104:0:1:0:1")->ignore
    driver.log(100.0, Input.gain("7A6", yilan, mate, Some("00"), Some(7.0)))->ignore
    driver.log(200.0, Input.gain("7A7", yilan, player, Some("00"), Some(7.25)))->ignore
    driver.log(300.0, "260 104:0:0:0:1")->ignore
    equal(driver.tick(3449.0).alerts, [])
    partial(
      driver.tick(3450.0).alerts,
      [{"messageKey": "backwardMarch", "severity": "alert", "dueMs": 3450.0}],
    )
    partial(
      driver.log(3500.0, Input.gain("7A8", yilan, player, None, None)).alerts,
      [{"messageKey": "leftMarch", "severity": "alert", "dueMs": 3500.0}],
    )
    equal(driver.alerts->Array.length, 2)
  },
)

check(
  "thavnair-ultima-hunts",
  "routes Divine Call by the applying actor and keeps the observed duration",
  () => {
    let {driver} = start("daivadipa")
    driver.next(
      Driver.wire({
        "kind": "playerSnapshot",
        "elapsedMs": 0.0,
        "playerId": player.id,
        "job": JobIds.jobIds.drg->Int.toFloat,
      }),
    )->ignore
    equal(driver.log(100.0, Input.gain("7A6", yilan, player, Some("00"), Some(7.0))).alerts, [])
    equal(driver.log(200.0, Input.gain("7A6", daivadipa, mate, Some("00"), Some(7.0))).alerts, [])
    partial(
      driver.log(300.0, Input.gain("7A6", daivadipa, player, Some("00"), Some(7.25))).alerts,
      [{"messageKey": "forwardMarch", "severity": "info", "durationMs": 7250.0, "dueMs": 300.0}],
    )
  },
)

[
  (JobIds.jobIds.whm->Int.toFloat, mate, Some("global.tankBusterOnPlayer")),
  (JobIds.jobIds.whm->Int.toFloat, outsider, None),
  (JobIds.jobIds.drg->Int.toFloat, mate, None),
  (JobIds.jobIds.drg->Int.toFloat, player, Some("global.tankBusterOnYou")),
]->Array.forEach(((job, target, key)) =>
  check(
    "thavnair-ultima-hunts",
    `restricts Drumbeat on ${target.name} for job ${Float.toString(job)}`,
    () => {
      let {driver} = start("daivadipa")
      driver.next(
        Driver.wire({
          "kind": "playerSnapshot",
          "elapsedMs": 0.0,
          "playerId": player.id,
          "job": job,
        }),
      )->ignore
      driver.log(100.0, "PartyList 0B:2:10000001:10000002")->ignore
      let {alerts} = driver.log(200.0, Input.cast("678E", daivadipa, Some(target), None))
      equal(alerts->Array.map(({messageKey}) => messageKey), key == None ? [] : [key])
    },
  )
)

check(
  "thavnair-ultima-hunts",
  "does not count a larger alliance list as local party evidence for Drumbeat",
  () => {
    let {driver} = start("daivadipa")
    driver.next(
      Driver.wire({
        "kind": "playerSnapshot",
        "elapsedMs": 0.0,
        "playerId": player.id,
        "job": JobIds.jobIds.whm->Int.toFloat,
      }),
    )->ignore
    driver.log(100.0, "PartyList 0B:2:10000001:10000002:10000003")->ignore
    equal(driver.log(200.0, Input.cast("678E", daivadipa, Some(outsider), None)).alerts, [])
  },
)

check(
  "thavnair-ultima-hunts",
  "uses Sphatika's fresh bearing for Whiplick, steps, and the next use",
  () => {
    let {driver} = start("sphatika")
    driver.log(100.0, "260 104:0:1:0:1")->ignore
    driver.log(1000.0, Input.cast("6BE5", sphatika, None, None))->ignore
    let opening = driver.log(5000.0, Input.cast("6BE9", sphatika, None, None))
    partial(
      opening.alerts,
      [
        someObject({
          "messageKey": "stanceSequence",
          "durationMs": 10000.0,
          "severity": "info",
          "values": {"first": "front", "second": "back", "third": "left", "fourth": "right"},
        }),
        someObject({"messageKey": "direction.front", "severity": "alert"}),
      ],
    )
    equal(opening.alerts->Array.get(0)->Option.flatMap(alert => alert.SessionFrame.speechKey), None)
    let step = (atMs, id) => {
      let {alerts} = driver.log(atMs, Input.cast(id, sphatika, None, None))
      equal(driver.log(atMs +. 1500.0, Input.action(id, sphatika, None)).alerts, [])
      alerts->Array.map(({messageKey}) => messageKey)
    }
    equal(step(9000.0, "6BEA"), ["direction.back"])
    equal(step(12000.0, "6BEE"), ["direction.left"])
    equal(step(15000.0, "6BEA"), ["direction.right"])
    equal(step(18000.0, "6BEA"), [])
    equal(step(25000.0, "6BE8"), [])
    driver.log(27000.0, Input.cast("6BE4", sphatika, None, None))->ignore
    equal(step(30000.0, "6BE8"), ["stanceSequence", "direction.back"])
  },
)

check(
  "thavnair-ultima-hunts",
  "does not advance a Sphatika script when the stance is missing or evidence came from a different actor",
  () => {
    let {driver} = start("sphatika")
    let otherSpawn = {...sphatika, id: "40000007"}
    driver.log(100.0, "260 104:0:1:0:1")->ignore
    driver.log(1000.0, Input.cast("6BE5", sphatika, None, None))->ignore
    equal(driver.log(5000.0, Input.cast("6BEA", sphatika, None, None)).alerts, [])
    equal(driver.log(9000.0, Input.cast("6BE8", otherSpawn, None, None)).alerts, [])
    driver.log(11000.0, Input.cast("6BE5", sphatika, None, None))->ignore
    equal(driver.log(15000.0, Input.cast("6BE8", sphatika, None, None)).alerts->Array.length, 2)
    equal(driver.log(30000.0, Input.cast("6BE8", sphatika, None, None)).alerts, [])
    equal(driver.log(35000.0, Input.cast("6BEA", sphatika, None, None)).alerts, [])
  },
)

check(
  "thavnair-ultima-hunts",
  "discards Sphatika's old Brace after a follow-up if the first Stance and the next Brace are missing",
  () => {
    let {driver} = start("sphatika")
    driver.log(100.0, "260 104:0:1:0:1")->ignore
    driver.log(1000.0, Input.cast("6BE4", sphatika, None, None))->ignore
    equal(driver.log(9000.0, Input.cast("6BEA", sphatika, None, None)).alerts, [])
    equal(driver.log(35500.0, Input.cast("6BE8", sphatika, None, None)).alerts, [])
    driver.log(40000.0, Input.cast("6BE6", sphatika, None, None))->ignore
    partial(
      driver.log(45000.0, Input.cast("6BE8", sphatika, None, None)).alerts,
      [{"messageKey": "stanceSequence"}, {"messageKey": "direction.front"}],
    )
  },
)

[("6BE8", None), ("6BEA", Some({Input.targetIndex: 1.0, targetCount: 3.0}))]->Array.forEach(((
  ability,
  options,
)) =>
  check(
    "thavnair-ultima-hunts",
    `discards Sphatika's unused Brace after a surviving ${ability} effect`,
    () => {
      let {driver} = start("sphatika")
      driver.log(100.0, "260 104:0:1:0:1")->ignore
      driver.log(1000.0, Input.cast("6BE4", sphatika, None, None))->ignore
      equal(driver.log(10500.0, Input.action(ability, sphatika, options)).alerts, [])
      equal(driver.log(35500.0, Input.cast("6BE8", sphatika, None, None)).alerts, [])
      driver.log(40000.0, Input.cast("6BE6", sphatika, None, None))->ignore
      partial(
        driver.log(45000.0, Input.cast("6BE8", sphatika, None, None)).alerts,
        [{"messageKey": "stanceSequence"}, {"messageKey": "direction.front"}],
      )
    },
  )
)

check(
  "thavnair-ultima-hunts",
  "preserves Sphatika's pending Brace when only another actor executes a Stance",
  () => {
    let {driver} = start("sphatika")
    driver.log(100.0, "260 104:0:1:0:1")->ignore
    driver.log(1000.0, Input.cast("6BE4", sphatika, None, None))->ignore
    let otherSpawn = {...sphatika, id: "40000007"}
    driver.log(2500.0, Input.action("6BE8", otherSpawn, None))->ignore
    partial(
      driver.log(5000.0, Input.cast("6BE8", sphatika, None, None)).alerts,
      [{"messageKey": "stanceSequence"}, {"messageKey": "direction.back"}],
    )
  },
)

[9000.0, 12000.0]->Array.forEach(omit =>
  check(
    "thavnair-ultima-hunts",
    `keeps Sphatika's observed order without evidence that a cast at ${Driver.text(
        omit,
      )} ms was missed`,
    () => {
      let {driver} = start("sphatika")
      driver.log(100.0, "260 104:0:1:0:1")->ignore
      driver.log(1000.0, Input.cast("6BE5", sphatika, None, None))->ignore
      partial(
        driver.log(5000.0, Input.cast("6BE9", sphatika, None, None)).alerts,
        [{"messageKey": "stanceSequence"}, {"messageKey": "direction.front"}],
      )
      let followUps = [(9000.0, "6BEA"), (12000.0, "6BEE"), (15000.0, "6BEA")]
      let observed = followUps->Array.filter(((time, _)) => time != omit)
      observed->Array.forEachWithIndex(
        ((time, id), ordinal) => {
          let messageKey = at(["direction.back", "direction.left"], ordinal)
          partial(
            driver.log(time, Input.cast(id, sphatika, None, None)).alerts,
            [{"messageKey": messageKey}],
          )
        },
      )
    },
  )
)

checkAsync(
  "thavnair-ultima-hunts",
  "renders Sphatika's visual sequence and initial voice independently",
  async () => {
    let {driver, registration} = start("sphatika")
    driver.log(100.0, "260 104:0:1:0:1")->ignore
    driver.log(1000.0, Input.cast("6BE6", sphatika, None, None))->ignore
    let alerts = driver.log(5000.0, Input.cast("6BE8", sphatika, None, None)).alerts
    let sequence = at(alerts, 0)
    let first = at(alerts, 1)
    let i18n = await ContentRuntime.createI18n("en", registration.catalogs)
    equal(sequence.speechKey, None)
    equal(first.speechKey, Some("direction.front"))
    equal(
      translatedMessage(
        i18n,
        "stanceSequence",
        Some({language: "en", values: ?renderValues(sequence)}),
      ),
      Some("Front => Back => Left => Right"),
    )
    equal(
      translatedMessage(
        i18n,
        "stanceSequence",
        Some({language: "ko", values: ?renderValues(sequence)}),
      ),
      Some("앞 => 뒤 => 왼쪽 => 오른쪽"),
    )
  },
)

[false, true]->Array.forEach(aoe =>
  check(
    "thavnair-ultima-hunts",
    `announces an observed Fanged Lunge effect with extra target rows ${Driver.text(aoe)}`,
    () => {
      let {driver} = start("arch-eta")
      let archEta: Input.actor = {id: "40000008", name: "아치 에타"}
      driver.log(100.0, "260 104:0:1:0:1")->ignore
      equal(driver.log(200.0, Input.cast("6A8A", archEta, None, None)).alerts, [])
      let effect = Input.action(
        "6A8A",
        archEta,
        Some(aoe ? {targetIndex: 1.0, targetCount: 2.0} : {}),
      )
      partial(
        driver.log(300.0, effect).alerts,
        [{"messageKey": "awayFromJump", "severity": "alarm"}],
      )
    },
  )
)

[("6AC3", "outThenIn", "global.getIn"), ("6AC4", "inThenOut", "global.getOut")]->Array.forEach(((
  id,
  castKey,
  effectKey,
)) =>
  check(
    "thavnair-ultima-hunts",
    `delivers Narrow-rift's follow-up for ${id} once across 21 and 22`,
    () => {
      let {driver} = start("narrow-rift")
      driver.log(100.0, "260 104:0:1:0:1")->ignore
      partial(
        driver.log(1000.0, Input.cast(id, narrowRift, None, None)).alerts,
        [{"messageKey": castKey, "severity": "info"}],
      )
      let firstReceived = Input.action(
        id,
        narrowRift,
        Some({actionSequence: "1", targetIndex: 1.0, targetCount: 2.0}),
      )
      partial(
        driver.log(2000.0, firstReceived).alerts,
        [{"messageKey": effectKey, "severity": "info"}],
      )
      equal(
        driver.log(2001.0, Input.action(id, narrowRift, Some({actionSequence: "1"}))).alerts,
        [],
      )
      partial(
        driver.log(3000.0, Input.action(id, narrowRift, Some({actionSequence: "2"}))).alerts,
        [{"messageKey": effectKey, "severity": "info"}],
      )
    },
  )
)

let explosive = (x, y) =>
  `StartsCasting 14:${Driver.text(chi.id)}:${Driver.text(
      chi.name,
    )}:656E:Thermobaric Explosive:E0000000::4.7:${x}:${y}:0:0`
check(
  "thavnair-ultima-hunts",
  "waits for a known Chi explosive axis even if the first cast lacks coordinates",
  () => {
    let {driver} = start("chi")
    driver.log(100.0, "260 104:0:1:0:1")->ignore
    equal(driver.log(200.0, explosive("", "")).alerts, [])
    partial(
      driver.log(300.0, explosive("650.00", "15")).alerts,
      [{"messageKey": "eastWestEdge", "severity": "info"}],
    )
    equal(driver.log(301.0, explosive("650.00", "-15")).alerts, [])
    partial(
      driver.log(1300.0, explosive("665.00", "0")).alerts,
      [{"messageKey": "northSouthEdge", "severity": "info"}],
    )
    equal(driver.log(2300.0, explosive("0", "0")).alerts, [])
    equal(driver.failures, [])
  },
)

check(
  "thavnair-ultima-hunts",
  "clears Ultima Thule's burst suppression on a new observed combat",
  () => {
    let {driver} = start("chi")
    driver.log(100.0, "260 104:0:1:0:1")->ignore
    partial(driver.log(200.0, explosive("650.00", "15")).alerts, [{"messageKey": "eastWestEdge"}])
    equal(driver.log(300.0, explosive("650.00", "-15")).alerts, [])
    driver.log(400.0, "260 104:0:0:0:1")->ignore
    equal(driver.log(450.0, explosive("665.00", "0")).alerts, [])
    driver.log(500.0, "260 104:0:1:0:1")->ignore
    partial(driver.log(600.0, explosive("665.00", "0")).alerts, [{"messageKey": "northSouthEdge"}])
  },
)
