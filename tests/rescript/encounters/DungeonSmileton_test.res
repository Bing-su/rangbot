open EndwalkerDungeonScenario
type roundCase = {gain: float, nextPreparation: option<float>, cast: float}
type faceCase = {time: float, expected: string}
type sourceSchedule = {id: string, start: float, end: float, replaced: array<float>}
@module("$project/tests/fixtures/cactbot/smileton.txt?raw")
external sourceTimeline: string = "default"
@module("$project/src/content/encounters/06-ew/dungeons/smileton/timeline.kdl?raw")
external timeline: string = "default"
let registration = registration("ew-dungeon-smileton")
let entry = registration
let document = readDocument(timeline)
let baseline = createTimeline(document)
let face: Input.actor = {id: "40000001", name: "Face"}
let smallFace: Input.actor = {id: "40000002", name: "Relatively Small Face"}
let cheese: Input.actor = {id: "40000003", name: "The Big Cheese"}
let player: Input.actor = {id: "10000001", name: "Player"}
let other: Input.actor = {id: "10000002", name: "Party Member"}
let mix = Input.cast("6738", face, None, None)
let seal = id => `SystemLogMessage 29:80000001:7DC:0:${id}:F`
let begin = id =>
  TimelineReplay.advance(
    baseline,
    0.0,
    Some("SystemLogMessage"),
    Some(dict{"id": "7DC", "param1": id}),
  )
let upcoming = frame => TimelineRuntime.project(frame, {horizonMs: 20000.0, maxRows: 25.0}).rows
let delayTo = (frame, id) =>
  upcoming(frame)->Array.find(({eventId}) => eventId == id)->Option.map(row => row.remainingMs)
let startReplay = (~language="en", ()) => {
  let driver = createDriver(entry, "smileton", Some(language), None)
  driver.next(Driver.wire(Input.zone(1.0, 0.0, "3D0")))->ignore
  driver.next(
    Driver.wire({"kind": "playerSnapshot", "elapsedMs": 1.0, "playerId": player.id, "job": 24.0}),
  )->ignore
  driver.log(10.0, "260 104:0:0:0:0")->ignore
  driver.log(20.0, "260 104:0:1:0:1")->ignore
  driver
}
check(
  "smileton",
  "preserves source timings, visible rows, and clock-only syncs in each step",
  () => {
    let parsed = TimelineSourceParity.parse({path: "smileton.txt", source: sourceTimeline})
    equal(parsed.diagnostics, [])
    let rows = parsed.rows->Array.filter(row => row.kind == "event")
    let schedule: array<sourceSchedule> = [
      {id: "face/opening", start: 1000000.0, end: 1063800.0, replaced: [1000000.0]},
      {id: "face/rotation", start: 1063800.0, end: 2000000.0, replaced: [1063800.0, 1150400.0]},
      {id: "frameworker/opening", start: 2000000.0, end: 3000000.0, replaced: [2000000.0]},
      {id: "big-cheese/opening", start: 3000000.0, end: 3124700.0, replaced: [3000000.0]},
      {
        id: "big-cheese/rotation",
        start: 3124700.0,
        end: Float.Constants.positiveInfinity,
        replaced: [3124700.0, 3235100.0],
      },
    ]
    schedule->Array.forEach(({id, start, end, replaced}) => {
      let step = document.phases->Array.find(phase => phase.id == id)
      if step == None {
        JsError.throwWithMessage("Missing Smileton step " ++ id)
      }
      let body = rows->Array.filter(row => row.atMs >= start && row.atMs < end)
      let body =
        body->Array.map(row => replaced->Array.includes(row.atMs) ? {...row, signal: None} : row)
      scheduleMatches(body, step, start)->ignore
    })
  },
)

check(
  "smileton",
  "keeps Face's same-ID mid-rotation and late forecast separate from the repeat",
  () => {
    let upsideDown = dict{"id": "6739", "source": face.name}
    equal(
      TimelineReplay.advance(
        baseline,
        63800.0,
        Some("Ability"),
        Some(upsideDown),
      ).TimelineState.running,
      false,
    )
    let opening = begin("EBE")
    equal(
      TimelineReplay.advance(opening, 63799.0, None, None).TimelineState.phaseId,
      Some("face/opening"),
    )
    equal(
      TimelineReplay.advance(
        opening,
        63799.0,
        Some("Ability"),
        Some(withSource(upsideDown, "Other Actor")),
      ).TimelineState.phaseId,
      Some("face/opening"),
    )
    equal(
      delayTo(
        TimelineReplay.advance(opening, 63700.0, Some("Ability"), Some(upsideDown)),
        "face/rotation/lines-of-fire-10720",
      ),
      8200.0,
    )
    let rotation = TimelineReplay.advance(opening, 63800.0, None, None)
    equal(rotation.TimelineState.phaseId, Some("face/rotation"))
    equal(
      delayTo(
        TimelineReplay.advance(rotation, 91300.0, Some("Ability"), Some(upsideDown)),
        "face/rotation/lines-of-fire-10995",
      ),
      8200.0,
    )
    equal(
      delayTo(
        TimelineReplay.advance(rotation, 150400.0, Some("Ability"), Some(upsideDown)),
        "face/rotation/lines-of-fire-10720",
      ),
      8200.0,
    )
    equal(
      delayTo(
        TimelineReplay.advance(rotation, 177900.0, Some("Ability"), Some(upsideDown)),
        "face/rotation/lines-of-fire-11861",
      ),
      8200.0,
    )
    [100400.0, 175399.0]->Array.forEach(atMs => {
      equal(
        delayTo(
          TimelineReplay.advance(rotation, atMs, Some("Ability"), Some(upsideDown)),
          "face/rotation/lines-of-fire-10720",
        ),
        8200.0,
      )
    })
    [100399.0, 175400.0]->Array.forEach(atMs => {
      let ignored = TimelineReplay.advance(rotation, atMs, Some("Ability"), Some(upsideDown))
      equal(ignored.scopes->Array.map(({id}) => id), rotation.scopes->Array.map(({id}) => id))
    })
  },
)

check(
  "smileton",
  "corrects Frameworker's clock on the hidden sync and restarts even after the forecast ends",
  () => {
    let opening = begin("EBF")
    let synced = TimelineReplay.advance(
      opening,
      18400.0,
      Some("Ability"),
      Some(dict{"id": "674A", "source": "Frameworker"}),
    )
    equal(delayTo(synced, "frameworker/opening/leap-forward-20228"), 5200.0)
    let restarted = TimelineReplay.advance(
      synced,
      160000.0,
      Some("SystemLogMessage"),
      Some(dict{"id": "7DC", "param1": "EBF"}),
    )
    equal(delayTo(restarted, "frameworker/opening/circular-saw-20110"), 11000.0)
  },
)

[
  ("line 21", Input.action("6739", face, None)),
  ("first row of line 22", Input.action("6739", face, Some({targetIndex: 0.0, targetCount: 4.0}))),
  ("later row of line 22", Input.action("6739", face, Some({targetIndex: 1.0, targetCount: 4.0}))),
]->Array.forEach(((packet, line)) =>
  check("smileton", `synchronizes Upside Down from the ${packet} observation`, () => {
    let nextId = "lines-of-fire-10720"
    let driver = startReplay()
    driver.log(100.0, seal("EBE"))->ignore
    driver.log(150500.0, line)->ignore
    contains(
      driver.upcoming(),
      someObject({"id": `face/rotation/${nextId}`, "remainingMs": 8200.0}),
    )
  })
)

["674F", "6750"]->Array.forEach(id =>
  check(
    "smileton",
    `uses Big Cheese ${id} only at the scheduled opening and repeat boundaries`,
    () => {
      let cleave = dict{"id": id, "source": cheese.name}
      equal(
        TimelineReplay.advance(
          baseline,
          124700.0,
          Some("Ability"),
          Some(cleave),
        ).TimelineState.running,
        false,
      )
      let opening = begin("EC0")
      equal(
        TimelineReplay.advance(
          opening,
          77100.0,
          Some("Ability"),
          Some(cleave),
        ).TimelineState.phaseId,
        Some("big-cheese/opening"),
      )
      equal(
        TimelineReplay.advance(opening, 124699.0, None, None).TimelineState.phaseId,
        Some("big-cheese/opening"),
      )
      equal(
        delayTo(
          TimelineReplay.advance(opening, 124500.0, Some("Ability"), Some(cleave)),
          "big-cheese/rotation/iron-kiss-31378",
        ),
        13100.0,
      )
      let rotation = TimelineReplay.advance(opening, 124700.0, None, None)
      equal(rotation.TimelineState.phaseId, Some("big-cheese/rotation"))
      equal(
        delayTo(
          TimelineReplay.advance(rotation, 186500.0, Some("Ability"), Some(cleave)),
          "big-cheese/rotation/dispense-explosives-31966",
        ),
        10100.0,
      )
      [205100.0, 235100.0, 265099.0]->Array.forEach(
        atMs => {
          equal(
            delayTo(
              TimelineReplay.advance(rotation, atMs, Some("Ability"), Some(cleave)),
              "big-cheese/rotation/iron-kiss-31378",
            ),
            13100.0,
          )
        },
      )
      [205099.0, 265100.0]->Array.forEach(
        atMs => {
          let ignored = TimelineReplay.advance(rotation, atMs, Some("Ability"), Some(cleave))
          equal(
            ignored.scopes->Array.map(scope => scope.id),
            rotation.scopes->Array.map(scope => scope.id),
          )
        },
      )
      equal(
        delayTo(
          TimelineReplay.advance(rotation, 235100.0, None, None),
          "big-cheese/rotation/iron-kiss-32483",
        ),
        13200.0,
      )
    },
  )
)

[45000.0, 160000.0]->Array.forEach(atMs =>
  check(
    "smileton",
    `uses a retry seal at ${Driver.text(atMs)}ms when both exit rows were lost`,
    () => {
      let driver = startReplay()
      driver.log(100.0, seal("EBE"))->ignore
      driver.log(18300.0, Input.gain("ACB", smallFace, player, Some("00"), Some(200.0)))->ignore
      driver.log(atMs, seal("EBE"))->ignore
      contains(
        driver.upcoming(),
        someObject({"id": "face/opening/lines-of-fire-10090", "remainingMs": 9000.0}),
      )
      equal(
        driver.log(atMs +. 16600.0, mix).alerts->Array.map(({messageKey}) => messageKey),
        ["eitherFace"],
      )
    },
  )
)

["SystemLogMessage 29:80000001:7DE:0:EBE:F", "260 104:0:0:0:0"]->Array.forEach(exit =>
  check("smileton", `clears the arena clock on ${exit}`, () => {
    let driver = startReplay()
    driver.log(100.0, seal("EBE"))->ignore
    driver.log(250.0, exit)->ignore
    equal(driver.upcoming(), [])
  })
)

check(
  "smileton",
  "uses each observed color once and ignores other players and late removal of the old color",
  () => {
    let driver = startReplay()
    driver.log(100.0, seal("EBE"))->ignore
    equal(driver.log(16700.0, mix).alerts->Array.map(({messageKey}) => messageKey), ["eitherFace"])
    equal(driver.log(16701.0, mix).alerts, [])
    driver.log(18300.0, Input.gain("ACB", smallFace, player, Some("00"), Some(40.0)))->ignore
    driver.log(18301.0, Input.gain("ACC", smallFace, other, Some("00"), Some(40.0)))->ignore
    equal(driver.log(30900.0, mix).alerts->Array.map(({messageKey}) => messageKey), ["redFace"])
    driver.log(32400.0, Input.gain("ACC", smallFace, player, Some("00"), Some(100.0)))->ignore
    driver.log(
      32401.0,
      `StatusRemove 1E:ACB:Effect:0.00:${smallFace.id}:${smallFace.name}:${player.id}:${player.name}:00:50000:50000`,
    )->ignore
    driver.log(72100.0, Input.action("6735", face, None))->ignore
    equal(driver.log(79700.0, mix).alerts->Array.map(({messageKey}) => messageKey), ["blueFace"])
    equal(
      driver.log(107300.0, mix).alerts->Array.map(({messageKey}) => messageKey),
      ["checkFaceColor"],
    )
  },
)

[
  ("21", Input.action("6738", face, Some({actionSequence: "A1"}))),
  (
    "22",
    Input.action("6738", face, Some({actionSequence: "A1", targetIndex: 1.0, targetCount: 3.0})),
  ),
]->Array.forEach(((kind, resolution)) =>
  check("smileton", `clears stale color on line ${kind} when the cast log is missing`, () => {
    let driver = startReplay()
    driver.log(18100.0, Input.action("6738", face, Some({actionSequence: "B1"})))->ignore
    driver.log(18300.0, Input.gain("ACB", smallFace, player, Some("00"), Some(100.0)))->ignore
    driver.log(32300.0, resolution)->ignore
    driver.log(32301.0, Input.gain("ACC", smallFace, player, Some("00"), Some(100.0)))->ignore
    driver.log(
      32302.0,
      Input.action(
        "6738",
        face,
        Some({actionSequence: "000000a1", targetIndex: 2.0, targetCount: 3.0}),
      ),
    )->ignore
    driver.log(
      32303.0,
      Input.action("6738", face, Some({actionSequence: "B1", targetIndex: 1.0, targetCount: 3.0})),
    )->ignore
    driver.log(72000.0, Input.action("6735", face, None))->ignore
    equal(driver.log(79600.0, mix).alerts->Array.map(({messageKey}) => messageKey), ["blueFace"])
    let missingGain = startReplay()
    missingGain.log(18300.0, Input.gain("ACB", smallFace, player, Some("00"), Some(100.0)))->ignore
    missingGain.log(32300.0, resolution)->ignore
    equal(
      missingGain.log(79600.0, mix).alerts->Array.map(({messageKey}) => messageKey),
      ["checkFaceColor"],
    )
  })
)

check(
  "smileton",
  "prefers the replacement gain when the old color's removal row is missing",
  () => {
    let driver = startReplay()
    driver.log(18300.0, Input.gain("ACB", smallFace, player, Some("00"), Some(60.0)))->ignore
    driver.log(32400.0, Input.gain("ACC", smallFace, player, Some("00"), Some(60.0)))->ignore
    driver.log(72100.0, Input.action("6735", face, None))->ignore
    equal(driver.log(79700.0, mix).alerts->Array.map(({messageKey}) => messageKey), ["blueFace"])
  },
)

(
  [
    {time: 30800.0, expected: "redFace"},
    {time: 34899.0, expected: "redFace"},
    {time: 34900.0, expected: "checkFaceColor"},
    {time: 79600.0, expected: "checkFaceColor"},
  ]: array<faceCase>
)->Array.forEach(({time, expected}) =>
  check(
    "smileton",
    `limits color evidence to the prepared Mixed Feelings at ${Driver.text(time)}`,
    () => {
      let driver = startReplay()
      driver.log(18100.0, Input.gain("ACB", smallFace, player, Some("00"), Some(90.0)))->ignore
      driver.log(
        23200.0,
        Input.action(
          "6735",
          face,
          Some({actionSequence: "B1", targetIndex: 1.0, targetCount: 3.0}),
        ),
      )->ignore
      driver.log(
        23201.0,
        Input.action(
          "6735",
          face,
          Some({actionSequence: "B1", targetIndex: 2.0, targetCount: 3.0}),
        ),
      )->ignore
      equal(driver.log(time, mix).alerts->Array.map(({messageKey}) => messageKey), [expected])
    },
  )
)

(
  [
    {gain: 18100.0, nextPreparation: Some(72000.0), cast: 79600.0},
    {gain: 81100.0, nextPreparation: Some(112700.0), cast: 120300.0},
    {gain: 81100.0, nextPreparation: None, cast: 120300.0},
  ]: array<roundCase>
)->Array.forEach(({gain, nextPreparation, cast}) => {
  let preparation = nextPreparation->Option.mapOr("omitted", at => Float.toString(at))
  check(
    "smileton",
    `uses neutral guidance after a lost round before the cast at ${Float.toString(
        cast,
      )} after preparation ${preparation}`,
    () => {
      let driver = startReplay()
      driver.log(gain, Input.gain("ACB", smallFace, player, Some("00"), Some(90.0)))->ignore
      nextPreparation->Option.forEach(
        at => driver.log(at, Input.action("6735", face, None))->ignore,
      )
      equal(
        driver.log(cast, mix).alerts->Array.map(({messageKey}) => messageKey),
        ["checkFaceColor"],
      )
    },
  )
})

check(
  "smileton",
  "uses neutral guidance after the opening expires or a color expires without a removal row",
  () => {
    let driver = startReplay()
    equal(
      driver.log(16600.0, mix).alerts->Array.map(({messageKey}) => messageKey),
      ["checkFaceColor"],
    )
    driver.log(16700.0, seal("EBE"))->ignore
    driver.log(35000.0, Input.gain("ACB", smallFace, player, Some("00"), Some(10.0)))->ignore
    equal(
      driver.log(47600.0, mix).alerts->Array.map(({messageKey}) => messageKey),
      ["checkFaceColor"],
    )
    let missedOpening = startReplay()
    missedOpening.log(100.0, seal("EBE"))->ignore
    equal(
      missedOpening.log(30900.0, mix).alerts->Array.map(({messageKey}) => messageKey),
      ["checkFaceColor"],
    )
  },
)

check(
  "smileton",
  "uses the Korean actors and preserves cast responses with no timeline running",
  () => {
    let driver = startReplay(~language="ko", ())
    let koreanFace: Input.actor = {...face, name: "얼굴"}
    let koreanSmallFace: Input.actor = {...smallFace, name: "작은 얼굴"}
    let koreanCheese: Input.actor = {...cheese, name: "빅치즈"}
    driver.log(18300.0, Input.gain("ACB", koreanSmallFace, player, Some("00"), Some(40.0)))->ignore
    equal(
      driver.log(30800.0, Input.cast("6738", koreanFace, None, None)).alerts->Array.map(({
        messageKey,
      }) => messageKey),
      ["redFace"],
    )
    equal(
      driver.log(43500.0, Input.cast("673E", koreanFace, None, None)).alerts->Array.map(({
        messageKey,
      }) => messageKey),
      ["oneRowKnockback"],
    )
    equal(
      driver.log(70000.0, Input.cast("674F", koreanCheese, None, None)).alerts->Array.map(({
        messageKey,
      }) => messageKey),
      ["global.goRight"],
    )
    equal(
      driver.log(77100.0, Input.cast("6750", koreanCheese, None, None)).alerts->Array.map(({
        messageKey,
      }) => messageKey),
      ["global.goLeft"],
    )
    equal(driver.log(140000.0, Input.cast("6755", koreanCheese, Some(other), None)).alerts, [])
    equal(
      driver.log(
        140500.0,
        Input.cast("6755", koreanCheese, Some(player), None),
      ).alerts->Array.map(({messageKey}) => messageKey),
      ["global.spread"],
    )
    equal(
      driver.log(141900.0, Input.action("6754", koreanCheese, Some({target: player}))).alerts,
      [],
    )
    equal(driver.failures, [])
  },
)

checkAsync(
  "smileton",
  "renders the combined Disassembler timeline label in English and Korean",
  async () => {
    let locale = await ContentRuntime.createI18n("en", entry.catalogs)
    let label = "Left Disassembler/Right Disassembler"
    equal(
      translatedTimeline(locale, label, Some({language: "en"})),
      Some("Left/Right Disassembler"),
    )
    equal(
      translatedTimeline(locale, label, Some({language: "ko"})),
      Some("왼팔 분해포/오른팔 분해포"),
    )
  },
)
