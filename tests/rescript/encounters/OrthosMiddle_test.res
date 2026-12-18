open OrthosFixture
module Swipe = OctupleSwipeFixture

let (front, back, right, left) = Swipe.octupleOpening
let firstFour = [front, back, right, left]
let repeating = firstFour->Array.concat(firstFour)
let minotaur = Swipe.minotaur

let enter = (floor, ~job=Jobs.jobIds.war, ~language="en", ()) =>
  enterFloor(floor, language, ~job, ())
let swipe = (run: Driver.driver, atMs, heading) =>
  run.log(atMs, Swipe.octupleTelegraph(atMs, heading))
external changes: array<SessionFrame.alertChange> => array<AlertPresentation.change> = "%identity"
external presented: array<SessionFrame.alert> => array<AlertPresentation.alert> = "%identity"
@get external messageKey: AlertPresentation.alert => string = "messageKey"
let visible = (frame: SessionFrame.t) =>
  AlertPresentation.presentAlerts([], changes(frame.alertChanges)).visible->Array.concat(
    presented(frame.alerts),
  )
let play = (run, start, headings) =>
  headings->Array.flatMapWithIndex((heading, index) =>
    visible(swipe(run, start +. 1000.0 *. Int.toFloat(index + 1), heading))
  )

[
  ("51-60", "7EF0", "Orthos Ice Sprite", "global.getOut"),
  ("51-60", "7EE5", "Orthos Big Claw", "global.goFront"),
  ("51-60", "7EEB", "Orthos Zaratan", "backThenFront"),
  ("51-60", "7EEC", "Orthos Zaratan", "frontThenBack"),
  ("51-60", "81A1", "Orthos Stingray", "global.getOut"),
  ("51-60", "81A2", "Orthos Stingray", "global.getUnder"),
  ("51-60", "801B", minotaur.name, "global.awayFromFront"),
  ("51-60", "7C83", minotaur.name, "global.getOut"),
  ("51-60", "7C84", minotaur.name, "global.getUnder"),
  ("61-70", "80BA", "Orthos Cobra", "global.goFront"),
  ("61-70", "80CF", "Orthos Palleon", "global.getOut"),
  ("61-70", "80D7", "Orthos Gowrow", "global.getBehind"),
  ("61-70", "80DA", "Orthos Gowrow", "global.goFront"),
  ("61-70", "80D3", "Orthos Falak", "global.getIn"),
  ("61-70", "80C7", "Orthos Basilisk", "global.awayFromFront"),
  ("61-70", "7ACD", "Aeturna", "global.getUnder"),
  ("61-70", "7ACC", "Aeturna", "global.getOut"),
]->Array.forEach(((floor, ability, name, messageKey)) =>
  Vitest.verify("Eureka Orthos " ++ floor ++ " observes " ++ ability ++ " from " ++ name, () => {
    let run = enter(floor, ())
    run.log(100.0, cast(ability, {...minotaur, name: "Other"}))->empty
    matches(run.log(200.0, cast(ability, {...minotaur, name})).alerts, [alarm(messageKey, 200.0)])
  })
)

[
  ("51-60", "819C", "C6", "오르토스 위미르"),
  ("61-70", "80B8", "C5", "오르토스 도마뱀"),
]->Array.forEach(((floor, ability, status, name)) =>
  Vitest.verify(
    "Eureka Orthos " ++ floor ++ " observes spikes even when cast " ++ ability ++ " was missed",
    () => {
      let enemy = {...minotaur, name}
      let tank = enter(floor, ~language="ko", ())
      matches(
        tank.log(100.0, cast(ability, enemy)).alerts,
        [{"messageKey": "global.stunTarget", "values": {"target": name}}],
      )
      let healer = enter(floor, ~job=Jobs.jobIds.whm, ~language="ko", ())
      healer.log(100.0, Input.gain(status, enemy, player, None, None))->empty
      matches(
        healer.log(200.0, Input.gain(status, enemy, enemy, None, None)).alerts,
        [{"messageKey": "stopAttackingTarget", "values": {"target": name}, "dueMs": 200}],
      )
      healer.log(300.0, cast(ability, enemy))->empty
    },
  )
)

Vitest.verify("Eureka Orthos keeps Aqua Spear and Ferocity personal when log names overlap", () => {
  let spear = enter("51-60", ~language="ko", ())
  let rockfin = {...minotaur, name: "오르토스 바위지느러미"}
  spear.log(100.0, castOn("7EF4", rockfin, {...other, name: player.name}))->ignore
  spear.log(200.0, cast("7EF4", rockfin))->ignore
  spear.log(300.0, castOn("7EF4", rockfin, {...player, name: "Another display name"}))->ignore
  matches(
    spear.alerts,
    [{"messageKey": "global.breakLineOfSight", "values": {"target": rockfin.name}, "dueMs": 300}],
  )
  let aeturna = enter("61-70", ~language="ko", ())
  aeturna.log(
    100.0,
    "Tether 23:40000001:아이테르나:10000002:Player:0000:0000:0039:0:0:0",
  )->ignore
  aeturna.log(200.0, "Tether 23:40000001:다른 적:10000001:Player:0000:0000:0039:0:0:0")->ignore
  aeturna.log(
    300.0,
    "Tether 23:40000001:아이테르나:10000001:Other:0000:0000:0039:0:0:0",
  )->ignore
  matches(aeturna.alerts, [cue("awayFromBoss", 300.0)])
})
[("51-60", "7C81", minotaur), ("61-70", "7ACB", {...minotaur, name: "Aeturna"})]->Array.forEach(((
  floor,
  ability,
  source,
)) =>
  Vitest.verify("Eureka Orthos " ++ floor ++ " announces the boss raidwide as Info", () =>
    matches(
      enter(floor, ()).log(100.0, cast(ability, source)).alerts,
      [{"messageKey": "global.aoe", "severity": "info", "dueMs": 100}],
    )
  )
)
Vitest.verify("Eureka Orthos announces Aeturna's Steel Claw on the observed player", () => {
  let source = {...minotaur, name: "Aeturna"}
  matches(
    enter("61-70", ()).log(100.0, castOn("7AD5", source, player)).alerts,
    [{"messageKey": "global.tankBusterOnYou"}],
  )
})
[
  ("single-target", ({}: Input.aim), ({targetIndex: 1.0, targetCount: 2.0}: Input.aim)),
  ("area", {targetIndex: 1.0, targetCount: 2.0}, {}),
]->Array.forEach(((name, initial, sibling)) =>
  Vitest.verify(
    "Eureka Orthos closes Octuple Swipe on the " ++ name ++ " effect and starts a fresh use",
    () => {
      let run = enter("51-60", ())
      equal(visible(run.log(1000.0, Swipe.octupleCast())), [])
      matches(
        play(run, 1000.0, repeating),
        [{"messageKey": "swipeRepeat", "severity": "alert", "durationMs": 18000, "dueMs": 6000}],
      )
      run.log(
        11800.0,
        Input.action("7C80", minotaur, Some({...initial, actionSequence: "A1"})),
      )->empty
      run.log(19000.0, Swipe.octupleCast())->ignore
      run.log(
        19001.0,
        Input.action("7C80", minotaur, Some({...sibling, actionSequence: "000000a1"})),
      )->empty
      matches(
        play(run, 19000.0, Swipe.octupleRewind),
        [{"messageKey": "swipeRewind", "severity": "alert", "durationMs": 18000, "dueMs": 24000}],
      )
    },
  )
)
[(left, "swipeRewind"), (front, "swipeRepeat")]->Array.forEach(((heading, message)) =>
  Vitest.verify(
    "Eureka Orthos can infer " ++ message ++ " from a surviving eighth telegraph",
    () => {
      let run = enter("51-60", ())
      run.log(1000.0, Swipe.octupleCast())->ignore
      equal(play(run, 1000.0, firstFour), [])
      matches(visible(swipe(run, 9000.0, heading)), [cue(message, 9000.0)])
      run.log(19000.0, Swipe.octupleCast())->ignore
      matches(play(run, 19000.0, Swipe.octupleRewind), [cue("swipeRewind", 24000.0)])
    },
  )
)
[
  ("swipeRepeat", [2.356, -0.785, 0.785, -2.356, 2.356, -0.785, 0.785, -2.356]),
  ("swipeRewind", [2.356, -0.785, 0.785, -2.356, -2.356, 0.785, -0.785, 2.356]),
]->Array.forEach(((message, headings)) =>
  Vitest.verify("Eureka Orthos recognizes diagonal " ++ message, () => {
    let run = enter("51-60", ())
    run.log(1000.0, Swipe.octupleCast())->ignore
    matches(play(run, 1000.0, headings), [cue(message, 6000.0)])
  })
)
Vitest.verify(
  "Eureka Orthos retracts an Octuple route when contradicted by a later heading",
  () => {
    let run = enter("51-60", ())
    run.log(1000.0, Swipe.octupleCast())->ignore
    equal(play(run, 1000.0, firstFour), [])
    let exact = AlertPresentation.presentAlerts([], changes(swipe(run, 6000.0, front).alertChanges))
    matches(exact.announce, [{"messageKey": "swipeRepeat", "speechKey": "swipeRepeat"}])
    let fallback = AlertPresentation.presentAlerts(
      exact.visible,
      changes(swipe(run, 7000.0, right).alertChanges),
    )
    matches(fallback.visible, [{"messageKey": "avoidSwipes"}])
    matches(fallback.announce, [{"messageKey": "avoidSwipes", "speechKey": "avoidSwipes"}])
    equal(play(run, 7000.0, [right, left]), [])
  },
)
Vitest.verify(
  "Eureka Orthos warns generically when Octuple's fifth heading fits neither pattern",
  () => {
    let run = enter("51-60", ())
    run.log(1000.0, Swipe.octupleCast())->ignore
    matches(
      play(run, 1000.0, firstFour->Array.concat([back, right, front])),
      [cue("avoidSwipes", 6000.0)],
    )
  },
)
Vitest.verify("Eureka Orthos warns generically once without an Octuple cast", () =>
  matches(play(enter("51-60", ()), 1000.0, repeating), [cue("avoidSwipes", 2000.0)])
)
[true, false]->Array.forEach(observed =>
  Vitest.verify(
    "Eureka Orthos warns again without cleanup or opener, observed start=" ++
    Bool.toString(observed),
    () => {
      let run = enter("51-60", ())
      let first = observed ? run.log(1000.0, Swipe.octupleCast()) : swipe(run, 1000.0, front)
      matches(visible(first), observed ? [] : [cue("avoidSwipes", 1000.0)])
      swipe(run, 2000.0, back)->ignore
      matches(play(run, 60000.0, repeating), [cue("avoidSwipes", 61000.0)])
    },
  )
)
Vitest.verify("Eureka Orthos withholds the Octuple route after the cast deadline", () => {
  let run = enter("51-60", ())
  run.log(1000.0, Swipe.octupleCast())->ignore
  equal(play(run, 1000.0, firstFour), [])
  matches(visible(swipe(run, 11801.0, front)), [cue("avoidSwipes", 11801.0)])
})
[
  "260 104:0:0:0:1",
  "Director 21:80034E6C:4000000F:B5D:00:00:00",
  "Director 21:80034E6C:40000010:B5D:00:00:00",
]->Array.forEachWithIndex((reset, index) =>
  Vitest.verify(
    "Eureka Orthos clears Octuple state on boundary " ++ Int.toString(index + 1),
    () => {
      let run = enter("51-60", ())
      run.log(100.0, "260 104:0:1:0:1")->ignore
      run.log(1000.0, Swipe.octupleCast())->ignore
      play(run, 1000.0, firstFour)->ignore
      run.log(5500.0, reset)->ignore
      play(run, 5500.0, firstFour)->ignore
      equal(run.frames->Array.flatMap(visible)->Array.map(messageKey), ["avoidSwipes"])
    },
  )
)
