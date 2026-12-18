open TimelineScenario
let verify = Vitest.verify
let model = body =>
  read(
    `timeline 2 "Updated schema" {
  start "Ability" id="START"
  ${body}
}`,
  )
let bounded = offset =>
  model(
    `phase fight { step main {
  enter "Ability" id="START"
  loop cycle start=0 every=5 {
    branch choice open=0 close=2 {
      option left { when "Ability" id="LEFT"; event hit ${offset} name="Hit"; }
      option right { when "Ability" id="RIGHT"; }
    }
  }
}; }`,
  )
verify(
  "validates continuous exclusive selection bounds rather than rounding to the previous tenth",
  () => {
    compiles(() => bounded("3"))
    rejects(() => bounded("3.1"), Message("iteration boundary"))
    let frame = bounded("3")->begin->hit(1999.75, "LEFT")->tick(4999.75)
    equal(
      cue(frame, "fight/main/loop/cycle/choice/left/hit")->Option.map(cue => cue.dueMs),
      Some(4999.75),
    )
    rejects(
      () =>
        read(`timeline 2 "Empty" { event "hit" 1 name="Hit" { sync 1 "Ability" before=0 after=0; }; }`),
      Message("Window must have positive width"),
    )
  },
)
verify("closes a counted loop after its last corrected iteration", () => {
  let document = model(`phase first { step main {
    enter "Ability" id="START"
    loop rotation start=0 every=3 count=2 {
      until "Ability" id="EXIT" at=0
      event hit 1 name="Hit" { sync 1 "Ability" id="HIT"; }
    }
  }; }`)
  let corrected = begin(document)->hit(1100.0, "HIT")
  let completed = hit(corrected, 6100.0, "EXIT")
  equal(corrected.cues->Array.map(cue => cue.dueMs), [1000.0])
  equal(completed.cues->Array.map(cue => cue.dueMs), [4100.0])
  equal(completed.loops->Array.get(0)->Option.map(loop => loop.status), Some(TimelineState.Exited))
  equal(completed->tick(9000.0)->cues, [])
})
verify("scopes boss completion and resumes a waiting phase at the observed checkpoint", () => {
  let document = model(`boss-complete "Ability" id="DONE" from="second/main" {}
    phase first { step main {
      enter "Ability" id="START"
      event pending 10 name="Pending"
    }; }
    phase second { step main { enter "Ability" id="NEXT" from="first/main"; }; }
    phase third { step main {
      enter "Ability" id="RESUME" resume-at=1.3
      event past 1 name="Past"
      event checkpoint 1.3 name="Checkpoint"
      event future 2 name="Future"
    }; }
  `)
  let unmatched = begin(document)->hits(100.0, ["DONE", "RESUME"])
  let waiting = unmatched->hit(200.0, "NEXT")->hit(300.0, "DONE")
  let resumed = hit(waiting, 405.0, "RESUME")
  equal(unmatched.phaseId, Some("first/main"))
  equal(waiting.phaseId, None)
  equal(cues(resumed), ["third/main/checkpoint"])
  equal(resumed.diagnostics->Array.map(item => item.kind), [TimelineState.SkippedCue])
  equal(resumed->tick(1105.0)->cues, ["third/main/future"])
})
[
  ("", "", true),
  (`event past 0 name="Past"`, "", false),
  ("sync 5 Sync", "", false),
  (`reaction echo { on Echo; event hit 1 name="Hit"; }`, "", false),
  (`loop repeat start=0 every=5 { event hit 1 name="Hit"; }`, "", false),
  ("branch pick open=0 close=5 { option a { when A; }; option b { when B; }; }", "", false),
  ("choice pick at=5 { option a { when A; }; option b { when B; }; }", "", false),
  ("", `phase later { step main { after 5 from="first/main"; } }`, false),
]->Array.forEach(((body, successor, resumable)) =>
  verify("resumes only control-only waiting steps: " ++ body ++ " " ++ successor, () => {
    let document = model(
      `phase first { step main {
      enter Ability id=START
      ${body}
    } }
    phase recovered { step main { enter Ability id=RESUME resume-at=2; event hit 3 name="Hit"; } }
    ${successor}`,
    )
    let result = begin(document)->hit(1000.0, "RESUME")
    equal(result.phaseId, Some(resumable ? "recovered/main" : "first/main"))
  })
)
verify(
  "preserves normal cues and uses the fallback checkpoint when the choice log is absent",
  () => {
    let document = model(`phase first { step main {
    enter "Ability" id="START"
    event phase-event 2 name="Phase"
    branch choice open=0 close=3 {
      option normal {
        when "Ability" id="NORMAL"
        event ordinary 1.7 name="Ordinary"
      }
      option recovery fallback=#true {
        when "Ability" id="RECOVER" at=1.1 before=0.1 after=0.1 resume-at=0.8
        event omitted 0.8 name="Omitted"
        event recovered 2 name="Recovered"
      }
    }
  }; }`)
    let option = (frame: TimelineState.frame) =>
      frame.history->Array.get(0)->Option.flatMap(item => item.optionId)
    let running = begin(document)
    let recovered = hit(running, 1051.0, "RECOVER")
    let selected = hit(running, 500.0, "NORMAL")
    let normal = hit(selected, 1051.0, "RECOVER")
    equal(recovered.cues, [])
    equal(option(recovered), Some("recovery"))
    equal(
      recovered->tick(2300.0)->due,
      [("first/main/phase-event", 2000.0), ("first/main/choice/recovery/recovered", 2251.0)],
    )
    equal(option(normal), Some("normal"))
    equal(normal.clocks, tick(selected, 1051.0).clocks)
    equal(
      normal->tick(2300.0)->due,
      [("first/main/phase-event", 2000.0), ("first/main/choice/normal/ordinary", 2200.0)],
    )
    equal(normal.diagnostics, [])
    equal(hit(initial(document), 1051.0, "RECOVER").running, false)
  },
)
["zone-exit", "wipe", "finish", "boss-complete"]->Array.forEach(lifecycle =>
  verify("gives " ++ lifecycle ++ " precedence over a cold recovery entry", () => {
    let document = model(
      `${lifecycle} Ability id=RESUME
      phase fight { step main {
        enter Ability id=RESUME resume-at=1
        event hit 1 name="Hit"
      }; }`,
    )
    let result = initial(document)->hit(1000.0, "RESUME")
    equal(result.running, false)
    equal(result.cues, [])
  })
)
verify("suspends ambiguous cold recovery until reset", () => {
  let document = model(`wipe Ability id=WIPE
    phase fight {
      step first {
        enter Ability id=RESUME resume-at=1
        event hit 1 name="First"
      }
      step second {
        enter Ability id=RESUME resume-at=2
        enter Ability id=UNIQUE resume-at=2
        event hit 2 name="Second"
      }
    }`)
  let ambiguous = initial(document)->hit(1000.0, "RESUME")
  equal(ambiguous.timelineError->Option.isSome, true)
  equal(ambiguous.cues, [])
  let blocked = hit(ambiguous, 2000.0, "UNIQUE")
  equal(blocked.timelineError->Option.isSome, true)
  equal(blocked.cues, [])
  let recovered = blocked->hit(3000.0, "WIPE")->hit(4000.0, "UNIQUE")
  equal(recovered.timelineError, None)
  equal(recovered.phaseId, Some("fight/second"))
  equal(cues(recovered), ["fight/second/hit"])
})
verify("rejects the same literal discriminator across equally gated options", () => rejects(() =>
    model(`phase first { step main {
    enter "Ability" id="START"
    branch choice open=0 close=3 {
      option normal { when "Ability" id="SAME"; }
      option late { when "Ability" id="SAME" at=4 before=0 after=0.1; }
    }
  }; }`)
  , Message("Conflicting options in first/main/choice: normal/late")))

verify("uses ordinary entry during a pull and only the checkpoint on cold recovery", () => {
  let document = model(`phase fight {
    step waiting { enter Ability id=START; }
    step recovery {
      enter Ability id=NEXT resume-at=1
      event late 2 name="Late"
    }
    step normal {
      enter Ability id=NEXT
      event early 0.5 name="Early"
    }
  }`)
  let normal = begin(document)->hit(1000.0, "NEXT")
  equal(normal.timelineError, None)
  equal(normal->tick(1500.0)->due, [("fight/normal/early", 1500.0)])
  let cold = initial(document)->hit(1000.0, "NEXT")
  equal(cold.timelineError, None)
  equal(cold->tick(2000.0)->due, [("fight/recovery/late", 2000.0)])
})

verify("prefers a guarded checkpoint to an unguarded recovery in a waiting step", () => {
  let document = model(`phase fight {
    step waiting { enter Ability id=START; }
    step normal { enter Ability id=NEXT from="fight/waiting" resume-at=2; }
    step recovery { enter Ability id=NEXT resume-at=1; }
  }`)
  equal((begin(document)->hit(1000.0, "NEXT")).phaseId, Some("fight/normal"))
  equal((initial(document)->hit(1000.0, "NEXT")).phaseId, Some("fight/recovery"))
})

verify("uses a broad fallback only when no ordinary option matches", () => {
  let document = model(`phase fight { step main {
    enter Ability id=START
    branch choice open=0 close=3 {
      option recovery fallback=#true {
        when Ability { regex "id" "A[0-9]+"; }
        event late 1 name="Late"
      }
      option normal {
        when Ability id=A1
        event early 0.5 name="Early"
      }
    }
  }; }`)
  let running = begin(document)
  equal(running->hit(500.0, "A1")->tick(1000.0)->due, [("fight/main/choice/normal/early", 1000.0)])
  equal(running->hit(500.0, "A2")->tick(1500.0)->due, [("fight/main/choice/recovery/late", 1500.0)])
})
