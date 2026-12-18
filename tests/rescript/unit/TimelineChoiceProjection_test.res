open TimelineScenario

let source = `timeline 2 "Choices" {
  start Pull
  phase fight {
    step opening {
      enter Pull
      sync 8 Anchor
      choice dodge at=5 {
        shared { event common 3 name=Common; }
        option left { when Left; event hit 4 name=Left; event tail 5 name=Tail; }
        option right { when Right; event hit 4.5 name=Right; event tail 5.5 name=Tail; }
        option up { when Up; event hit 4 name=Up; event tail 5 name=Tail; }
        option down { when Down; event hit 4 name=Down; event tail 5 name=Tail; }
        join "fight/end" after=6
      }
    }
    step end { event joined 1 name=Joined; }
  }
}`

let start = () => source->read->initial->observe(0.0, "Pull")
let forecast = (frame, ~maxRows=100) => project(frame, 20_000.0, maxRows)

Vitest.verify(
  "derives four conditional paths and one common schedule without mutating execution",
  () => {
    let frame = start()
    let before = json(frame)
    let result = forecast(frame)
    equal(result.alternatives->Array.length, 4)
    equal(
      result.alternatives->Array.map(option => fromFirst(option.rows)),
      [Some(9000.0), Some(9500.0), Some(9000.0), Some(9000.0)],
    )
    equal(
      result.rows->Array.map(row => row.eventId),
      ["fight/opening/dodge/shared/common", "fight/end/joined"],
    )
    equal(
      result.alternatives
      ->Array.flatMap(option => option.rows)
      ->Array.every(row =>
        row.route == TimelineState.UnresolvedRoute &&
          row.originBasis == TimelineState.ScheduledOrigin
      ),
      true,
    )
    partial(
      choices(frame),
      [
        {
          "options": [
            {"id": "fight/opening/dodge/left"},
            {"id": "fight/opening/dodge/right"},
            {"id": "fight/opening/dodge/up"},
            {"id": "fight/opening/dodge/down"},
          ],
        },
      ],
    )
    equal(json(frame), before)
  },
)
Vitest.verify("shows only the selected route using the observed origin", () => {
  let result = start()->observe(5100.0, "Right")->forecast
  equal(result.alternatives, [])
  let hit = result.rows->Array.find(row => row.eventId->String.endsWith("/right/hit"))
  partial(hit, {"remainingMs": 4500, "originBasis": "observed", "route": "selected"})
  equal(result.rows->Array.filter(row => row.eventId->String.includes("/shared/"))->Array.length, 1)
})
Vitest.verify("keeps missing choices unresolved while a nominal anchor corrects their time", () => {
  let frame = start()->observe(8200.0, "Anchor")
  let result = forecast(frame)
  equal(frame.phaseId, Some("fight/opening"))
  equal(
    result.alternatives->Array.every(option => option.state == TimelineUpcoming.UnresolvedOption),
    true,
  )
  equal(
    result.alternatives->Array.get(0)->Option.flatMap(option => fromFirst(option.rows)),
    Some(1000.0),
  )
  equal(frame->tick(10_000.0)->cues->Array.some(id => id->String.endsWith("/hit")), false)
})
Vitest.verify("allocates limited alternative rows evenly and reports omitted rows", () => {
  let result = forecast(start(), ~maxRows=4)
  equal(
    result.alternatives->Array.map(option => (option.rows->Array.length, option.omitted)),
    [(1, 1), (1, 1), (1, 1), (1, 1)],
  )
  partial(result, {"truncated": true, "reason": "maxRows"})
})
Vitest.verify("rejects authored preview bodies", () =>
  rejects(
    () => source->String.replace("choice dodge at=5 {", "choice dodge at=5 { preview {};")->read,
    Message("Unsupported"),
  )
)
