open EncounterTimelineScenario
let summerford = registration("summerford")
let encounter = summerford.encounter
let catalogs = summerford.catalogs
let stats = "5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:DEADBEEF"
let run = lines => {
  let start = Replay.raw({
    "kind": "zoneSnapshot",
    "elapsedMs": 0.0,
    "sequence": 1.0,
    "zoneId": "86",
  })
  let logs =
    ["ChatLog 00:0038::rangbot start"]
    ->Array.concat(lines)
    ->Array.mapWithIndex((line, ordinal) => {
      let index = Int.toFloat(ordinal)
      Replay.raw({
        "kind": "log",
        "elapsedMs": index +. 1.0,
        "sequence": index +. 2.0,
        "line": `[12:00:00.000] ${line}`,
      })
    })
  Replay.run(encounter, Replay.raw([start]->Array.concat(logs)), None)
}
check(
  "summerford-test-jobs",
  "recognizes repository job on connection and updates it without restarting a running timeline",
  () => {
    let entered = CombatSession.step(
      CombatSession.create(encounter, None),
      Replay.raw({"kind": "zoneSnapshot", "zoneId": "86", "elapsedMs": 0.0, "sequence": 1.0}),
    )
    let observed = CombatSession.step(
      entered,
      Replay.raw({
        "kind": "playerSnapshot",
        "playerId": "10000001",
        "playerName": "Player",
        "job": JobIds.jobIds.brd->Int.toFloat,
        "elapsedMs": 1.0,
        "sequence": 2.0,
      }),
    )
    let started = CombatSession.step(
      observed,
      Replay.raw({
        "kind": "log",
        "line": "[12:00:00.000] ChatLog 00:001D::Player가 나무인형에게 공손하게 인사합니다.",
        "elapsedMs": 5000.0,
        "sequence": 3.0,
      }),
    )
    let changed = CombatSession.step(
      started,
      Replay.raw({
        "kind": "playerSnapshot",
        "playerId": "10000001",
        "playerName": "Player",
        "job": JobIds.jobIds.whm->Int.toFloat,
        "elapsedMs": 5001.0,
        "sequence": 4.0,
      }),
    )
    let lost = CombatSession.step(
      changed,
      Replay.raw({"kind": "sourceLost", "elapsedMs": 5002.0, "sequence": 5.0}),
    )
    equal(observed.job, Some(JobIds.jobIds.brd->Int.toFloat))
    equal(observed.role, "dps")
    equal(
      CombatSession.upcoming(started, None)
      ->Array.map(({id}) => id)
      ->Array.includes("centerGather"),
      true,
    )
    equal(changed.job, Some(JobIds.jobIds.whm->Int.toFloat))
    equal(changed.role, "healer")
    equal(
      CombatSession.upcoming(changed, None)
      ->Array.map(({id}) => id)
      ->Array.includes("centerGather"),
      true,
    )
    equal(lost.job, None)
    equal(lost.playerId, None)
  },
)

[
  (JobIds.jobIds.pld->Int.toFloat, "silenceAvailable"),
  (JobIds.jobIds.mnk->Int.toFloat, "silenceUnavailable"),
  (JobIds.jobIds.brd->Int.toFloat, "silenceAvailable"),
  (JobIds.jobIds.whm->Int.toFloat, "silenceUnavailable"),
  (JobIds.jobIds.blu->Int.toFloat, "silenceAvailable"),
  (JobIds.jobIds.bst->Int.toFloat, "silenceAvailable"),
  (JobIds.jobIds.crp->Int.toFloat, "silenceUnavailable"),
  (0.0, "silenceUnknown"),
  (255.0, "silenceUnknown"),
]->Array.forEach(((job, expected)) =>
  check("summerford-test-jobs", `reports interrupt capability for job ${Driver.text(job)}`, () => {
    let {frames, current} = run([
      `PlayerStats 0C:${Driver.text(job)}:${stats}`,
      "ChatLog 00:0038::rangbot silence",
    ])
    equal(
      frames->Array.flatMap(({alerts}) => alerts)->Array.map(({messageKey}) => messageKey),
      [expected],
    )
    equal(current.job, Some(job))
  })
)

check(
  "summerford-test-jobs",
  "reports unknown jobs and invalidates evidence when the player changes",
  () => {
    let {frames} = run([
      "ChatLog 00:0038::rangbot silence",
      `PlayerStats 0C:${Driver.text(JobIds.jobIds.pld->Int.toFloat)}:${stats}`,
      "ChatLog 00:0038::rangbot silence",
      `PlayerStats 0C:${Driver.text(JobIds.jobIds.whm->Int.toFloat)}:${stats}`,
      "ChatLog 00:0038::rangbot silence",
      `PlayerStats 0C:${Driver.text(JobIds.jobIds.bst->Int.toFloat)}:${stats}`,
      "ChangePrimaryPlayer 02:E0000000:",
      "ChatLog 00:0038::rangbot start",
      "ChatLog 00:0038::rangbot silence",
    ])
    equal(
      frames->Array.flatMap(({alerts}) => alerts)->Array.map(({messageKey}) => messageKey),
      ["silenceUnknown", "silenceAvailable", "silenceUnavailable", "silenceUnknown"],
    )
  },
)

checkAsync(
  "summerford-test-jobs",
  "accepts Korean log text and translates independently of the selected UI language",
  async () => {
    let {frames} = run([
      `PlayerStats 0C:${Driver.text(JobIds.jobIds.brd->Int.toFloat)}:${stats}`,
      "ChatLog 00:0038::여름여울 침묵",
    ])
    let alert = EncounterScenario.at(frames->Array.flatMap(({alerts}) => alerts), 0)
    let i18n = await ContentRuntime.createI18n("ko", catalogs)
    partial(alert, {"messageKey": "silenceAvailable"})
    equal(
      translatedMessage(i18n, "silenceAvailable", Some({language: "en"})),
      Some("Your job has an interrupt capability"),
    )
    equal(
      translatedMessage(i18n, "silenceAvailable", Some({language: "ko"})),
      Some("시전 방해 능력이 있는 직업입니다"),
    )
  },
)
