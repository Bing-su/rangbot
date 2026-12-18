module F = LightHeavyweightFixture
module Fixture = WickedThunderNormalFixture
open F

let verify = (title, run) => check(Fixture.raid, title, run)
let start = () => Fixture.driver("r4n-progress")
let pi = CompassGeometry.pi
let hit = (run: Driver.driver, atMs, id) => run.log(atMs, Fixture.action(id))
let cast = (run: Driver.driver, atMs, id) => run.log(atMs, Fixture.cast(id))
let place = (run: Driver.driver, atMs, id, heading) =>
  run.log(atMs, Fixture.position(id, heading))->ignore
let cleave = (run: Driver.driver, atMs, id, side) => run.log(atMs, Fixture.cleave(id, side))->ignore
let unknown = "cloneSequenceUnknown"
let at = (now, data) => partial(data, [{"messageKey": unknown, "dueMs": now, "durationMs": 7300}])

["en", "ko"]->Array.forEach(language =>
  checkAsync(
    Fixture.raid,
    "keeps unknown clone order explicit in " ++ language ++ " at the original warning time",
    async () => {
      let run = start()
      run.log(0.0, "260 104:1:1:1:1")->ignore
      cleave(run, 100.0, "40000002", "left")
      place(run, 200.0, "40000002", pi)
      equal(run.tick(599.0).alerts, [])
      let frame = run.tick(600.0)
      partial(
        frame.alerts,
        [
          {
            "messageKey": unknown,
            "speechKey": unknown,
            "dueMs": 600,
            "durationMs": 7300,
            "severity": "info",
          },
        ],
      )
      equal(frame.positionRequests, [])
      let locale = await ContentRuntime.createI18n(language, entry(Fixture.raid).catalogs)
      let text =
        language == "en"
          ? "Watch cleaves (sequence unknown)"
          : "측면 공격 확인 (순서 불명)"
      equal(translated(locale, language, unknown), Some(text))
    },
  )
)
verify("discards pre-checkpoint clones when recovering progress", () => {
  let run = start()
  [(2, "left", pi), (3, "right", pi /. 2.0), (4, "left", pi), (5, "right", pi)]->Array.forEach(((
    index,
    side,
    heading,
  )) => {
    let id = "4000000" ++ Int.toString(index)
    let now = Int.toFloat(index * 100)
    place(run, now, id, heading)
    cleave(run, now +. 1.0, id, side)
  })
  partial(run.tick(701.0).alerts, [{"messageKey": unknown}])
  hit(run, 800.0, "9B56")->ignore
  place(run, 900.0, Fixture.boss.id, 0.0)
  at(1000.0, cast(run, 1000.0, "92BC").alerts)
  equal(run.failures, [])
})
verify("cancels an unknown preview invalidated by a progress checkpoint", () => {
  let run = start()
  cleave(run, 100.0, "40000002", "left")
  hit(run, 200.0, "9B56")->ignore
  equal(run.tick(600.0).alerts, [])
})
verify("preserves a pending grouped preview across duplicate and earlier milestones", () => {
  let run = start()
  hit(run, 100.0, "9B56")->ignore
  place(run, 200.0, "40000002", pi)
  cleave(run, 210.0, "40000002", "left")
  place(run, 300.0, "40000003", pi /. 2.0)
  cleave(run, 310.0, "40000003", "right")
  hit(run, 400.0, "9B56")->ignore
  hit(run, 500.0, "92AD")->ignore
  partial(run.tick(810.0).alerts, [{"messageKey": "twice", "dueMs": 810, "values": {"dir": "NE"}}])
})
[0, 1, 2, 3]->Array.forEach(count =>
  verify(
    "does not present an incomplete grouped combo with " ++
    Int.toString(count) ++ " observed clones",
    () => {
      let run = start()
      hit(run, 100.0, "9B56")->ignore
      for index in 0 to count - 1 {
        let id = "4000000" ++ Int.toString(index + 2)
        let now = Int.toFloat(200 + index * 10)
        place(run, now, id, pi)
        cleave(run, now +. 1.0, id, "left")
      }
      let frame = cast(run, 300.0, "92BC")
      at(300.0, frame.alerts)
      equal(frame.positionRequests, [])
    },
  )
)
verify(
  "establishes grouped progress after two observed boss casts even without the opening",
  () => {
    let run = start()
    [100.0, 2000.0]->Array.forEach(atMs => {
      at(atMs, cast(run, atMs, "92BC").alerts)
      run.tick(atMs +. 1000.0)->ignore
    })
    place(run, 3100.0, "40000002", pi)
    cleave(run, 3200.0, "40000002", "left")
    equal(run.tick(3700.0).alerts, [])
    place(run, 3800.0, "40000003", pi /. 2.0)
    cleave(run, 3900.0, "40000003", "right")
    partial(run.tick(4400.0).alerts, [{"messageKey": "twice", "values": {"dir": "NE"}}])
  },
)
verify("does not use a previous pull's opening or progress after wipe", () => {
  let run = start()
  run.log(0.0, "260 104:1:0:1:1")->ignore
  run.log(0.0, "260 104:1:1:1:1")->ignore
  hit(run, 100.0, "9B56")->ignore
  run.log(200.0, "Director 21:80000000:4000000F:00:00:00:00")->ignore
  cleave(run, 300.0, "40000002", "left")
  partial(run.tick(800.0).alerts, [{"messageKey": unknown}])
})
verify("cancels the unknown clone preview when the boss cast takes over", () => {
  let run = start()
  cleave(run, 100.0, "40000002", "left")
  partial(cast(run, 200.0, "92BC").alerts, [{"messageKey": unknown, "dueMs": 200}])
  equal(run.tick(600.0).alerts, [])
  equal(run.session.positionRequests, [])
})
