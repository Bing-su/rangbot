open TimelineScenario

let source = `branch "order" open=1 close=3 {
  option "left" {
    when "Ability" id="LEFT"
    event "left-zero" 0 name="Left zero"
    event "left-hit" 1 name="Left hit" { sync 1 "Ability" id="HIT" before=1 after=1; }
    event "left-late" 5 name="Left late"
  }
  option "right" {
    when "Ability" id="RIGHT"
    event "right-hit" 1 name="Right hit"
  }
  merge {
    when "Ability" id="MERGE" at=5 before=1 after=1.1
    event "merged" 0 name="Merged"
  }
}`

let model = (~body=?) => {
  let body = body->Option.getOr(source)
  read(
    `timeline 2 "Branches" {
    start "Ability" id="START"
    wipe "Ability" id="WIPE"
    boss-complete "Ability" id="DONE"
    phase one { step main {
      enter "Ability" id="START"
      event shared 6 name="Shared"
      ${body}
    }; }
  }`,
  )
}
let started = () => begin(model())
let option = (frame: TimelineState.frame) =>
  frame.history->Array.get(0)->Option.flatMap(item => item.optionId)
let status = (frame: TimelineState.frame) =>
  frame.branches->Array.get(0)->Option.map(item => item.status)
let diagnostics = (frame: TimelineState.frame) => frame.diagnostics->Array.map(item => item.kind)
let left = "one/main/order/left/left-hit"
let merged = "one/main/order/merge/merged"

Vitest.verify(
  "selects only inside the half-open window and runs zero-offset events at original precision",
  () => {
    let early = started()->hit(900.0, "LEFT")
    let selected = hit(early, 1051.0, "LEFT")
    let executed = tick(selected, 2100.0)
    equal(early.history, [])
    partial(
      selected.cues,
      [{"eventId": "one/main/order/left/left-zero", "atMs": 1051, "dueMs": 1051}],
    )
    equal(cues(executed), [left])
    equal(option(executed), Some("left"))
    equal(started()->hit(3000.0, "RIGHT")->option, None)
  },
)
Vitest.verify("merges unresolved choices without guessing an option", () => {
  let closed = started()->hit(3000.0, "LEFT")
  let frame = hit(closed, 5000.0, "MERGE")
  equal(diagnostics(closed), [TimelineState.Unresolved])
  equal(cues(frame), [merged])
  equal(option(frame), None)
  equal(status(frame), Some(BranchWindow.Merged))
})
Vitest.verify("cancels remaining option work at merge before equal-time delivery", () => {
  let frame = started()->hit(1000.0, "LEFT")->hit(6000.0, "MERGE")
  equal(cues(frame), [left, "one/main/shared", merged])
  equal(frame.cancelledScopes->Array.length, 1)
  equal(frame->tick(8000.0)->cues, [])
})
Vitest.verify("keeps option sync on the shared phase clock", () => {
  let corrected = started()->hit(1000.0, "LEFT")->hit(1500.0, "HIT")
  let shared = tick(corrected, 5500.0)
  equal(cues(corrected), [left])
  equal(cues(shared), ["one/main/shared", "one/main/order/left/left-late"])
})
Vitest.verify(
  "uses only the latest prerequisite and retains choices across boss completion",
  () => {
    let document = read(
      `timeline 2 "History" {
    start "Ability" id="START"
    boss-complete "Ability" id="DONE"
    phase one { step main {
      enter "Ability" id="START"
      ${source}
    }; }
    phase two { step main {
      enter "Ability" id="NEXT"
      branch follow open=0 close=2 {
        option yes { when "Ability" id="CHOOSE"; requires "one/main/order" "left"; event yes 0 name="Yes"; }
        option no { when "Ability" id="CHOOSE"; requires "one/main/order" "right"; event no 0 name="No"; }
      }
    }; }
  }`,
    )
    let next =
      begin(document)->hit(1000.0, "LEFT")->hit(2000.0, "DONE")->hits(3000.0, ["NEXT", "CHOOSE"])
    let latest =
      next->hit(4000.0, "START")->tick(5000.0)->tick(7000.0)->hits(8000.0, ["NEXT", "CHOOSE"])
    equal(cues(next), ["two/main/follow/yes/yes"])
    equal(next.history->Array.map(item => item.optionId), [Some("left"), Some("yes")])
    equal(latest.cues, [])
    equal(status(latest), Some(BranchWindow.Open))
    equal(diagnostics(latest), [TimelineState.Unresolved])
    equal(choices(latest), [])
    equal(
      latest.history
      ->Array.filter(item => item.branchId == "one/main/order")
      ->Array.map(item => item.optionId),
      [Some("left"), None],
    )
  },
)
Vitest.verify("does not reopen an unresolved branch after backward sync", () => {
  let document = model(
    ~body=`${source}
event "anchor" 2 name="Anchor" { sync 2 "Ability" id="BACK" before=0 after=2; }`,
  )
  let retry = begin(document)->tick(3000.0)->hit(3100.0, "BACK")->hit(3200.0, "LEFT")
  equal(status(retry), Some(BranchWindow.Unresolved))
  equal(retry.cues, [])
})
Vitest.verify(
  "reports overlapping regex options and selection/merge collisions without choosing",
  () => {
    let document = model(
      ~body=`branch "collision" open=0 close=2 {
    option "one" { when "Ability" { regex "id" "A.*"; }; }
    option "two" { when "Ability" { regex "id" ".*B"; }; }
    merge { when "Ability" id="AB"; }
  }`,
    )
    let frame = initial(document)->hits(0.0, ["START", "AB"])
    equal(frame.timelineError->Option.map(error => error.kind), Some(TimelineState.AmbiguousState))
    equal(frame.branches, [])
    equal(
      frame.diagnostics,
      [({id: "branch", kind: TimelineState.Ambiguous}: TimelineState.diagnostic)],
    )
  },
)
Vitest.verify("waits for every same-original-time signal before zero-offset delivery", () => {
  let frame = started()->hits(1000.0, ["LEFT", "WIPE"])
  equal(frame.cues, [])
  equal(frame.history, [])
})
Vitest.verify(
  "distinguishes missing prerequisites from a contradiction in both preview and execution",
  () => {
    let document = model(
      ~body=`${source}
    branch second open=1 close=3 {
      option north { when "Ability" id="NORTH"; }
      option south { when "Ability" id="SOUTH"; }
    }
    branch follow open=1 close=4 {
      option hit {
        requires "one/main/second" "north"
        requires "one/main/order" "left"
        when "Ability" id="HIT_PAIR"
        event hit 0 name="Hit"
      }
      option skip { when "Ability" id="SKIP"; }
    }`,
    )
    let initial = begin(document)
    let contradicted = hits(initial, 1000.0, ["RIGHT", "HIT_PAIR"])
    let missing = hits(initial, 1000.0, ["LEFT", "HIT_PAIR"])
    let ready = hit(missing, 1500.0, "NORTH")
    let selected = hit(ready, 1600.0, "HIT_PAIR")
    equal(contradicted.diagnostics, [])
    partial(missing.diagnostics, [{"kind": "unresolved"}])
    equal(choices(missing), [])
    partial(choices(ready), [{"options": [{"id": "hit"}]}])
    equal(cues(selected), ["one/main/follow/hit/hit"])
  },
)
