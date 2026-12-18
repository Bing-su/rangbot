open OrthosFixture

let administrator = boss("Administrator")
let alpha = actor("40000011", "Interceptor α")
let beta = actor("40000012", "Interceptor β")
let gamma = actor("40000013", "Interceptor γ")
let eastEgg = {...alpha, id: "40000014"}
let secondCube = {...beta, id: "40000015"}
let enter = (~language="en", ()) => enterFloor("81-90", language, ())
let marker = (id, target: Input.actor) =>
  `TargetIcon 1B:${target.id}:${target.name}:0000:0000:${id}:0000:0000:0000`
let salvoEgg = (source: Input.actor, x, y, heading) => {
  let coordinate = x->Option.map(number => Float.toString(number))->Option.getOr("")
  `StartsCasting 14:${source.id}:${source.name}:8040:Salvo:E0000000::1.5:${coordinate}:${Float.toString(
      y,
    )}:0:${Float.toString(heading)}`
}

let northInward = salvoEgg(alpha, Some(-300.0), -310.0, 0.0)
let eastInward = salvoEgg(eastEgg, Some(-290.0), -300.0, -.Math.Constants.pi /. 2.0)
let eastFacingNorth = salvoEgg(eastEgg, Some(-290.0), -300.0, Math.Constants.pi)
let sequence = {"first": "cube", "second": "ball", "third": "egg"}
let opening = cast("7ADA", administrator)
let cube = cast("7ADC", beta)
let ball = cast("7ADD", gamma)
let egg = cast("7ADB", alpha)
let salvo = cast("7ADF", administrator)
let markers = [("0186", beta), ("0187", gamma), ("0188", alpha)]
let markRoute = (run: Driver.driver, startsAt, ~omitted=?, ()) =>
  markers->Array.forEachWithIndex(((id, target), index) => {
    if Some(id) != omitted {
      run.log(startsAt +. Int.toFloat(index), marker(id, target))->ignore
    }
  })
external substitutions: option<RuleTask.values> => option<ContentRuntime.values> = "%identity"

let translate = async (key, values) => {
  let catalogs = registration(prefix ++ "-81-90").catalogs
  let translator = await ContentRuntime.createI18n("en", catalogs)
  ["en", "ko"]->Array.map(language =>
    ContentRuntime.translate(translator, key, Some({language, values: ?substitutions(values)}))
  )
}
let options: Vitest.options = {timeout: 5000}

[
  ("7FF7", "Orthoiron Corse", "global.awayFromFront", "alert"),
  ("7FED", "Orthos Gourmand", "global.getBehind", "alert"),
  ("7FF9", "Orthos Catoblepas", "global.lookAway", "alert"),
  ("7FDB", "Orthos Hecteyes", "global.lookAway", "alert"),
  ("7FE1", "Orthos Deepeye", "global.lookAway", "alert"),
  ("7FE4", "Orthos Spartoi", "global.getBehind", "alert"),
  ("8008", "Orthos Specter", "global.goRight", "alert"),
  ("8009", "Orthos Specter", "global.goLeft", "alert"),
  ("8007", "Orthos Specter", "global.getIn", "alert"),
  ("8006", "Orthos Specter", "global.getOut", "alert"),
  ("8004", "Orthos Wraith", "global.getOut", "alert"),
  ("7FF4", "Orthos Ahriman", "global.awayFromFront", "alert"),
  ("8000", "Orthos Pegasus", "global.getOut", "alert"),
  ("7AD7", administrator.name, "global.getUnder", "alert"),
  ("7AE0", administrator.name, "global.bigAoe", "info"),
]->Array.forEach(((ability, name, messageKey, severity)) => {
  Vitest.verify(`calls floor 81–90 cast ${ability} only for ${name}`, () => {
    let run = enter()
    run.log(100.0, cast(ability, boss("Other")))->empty
    matches(
      run.log(200.0, cast(ability, boss(name))).alerts,
      [{"messageKey": messageKey, "severity": severity, "dueMs": 200}],
    )
  })
})

Vitest.verify("distinguishes the out-of-combat Demon Eye from the localized combat cast", () => {
  let run = enter(~language="ko", ())
  let source = boss("오르토스 카토블레파스")
  run.log(100.0, cast("7FFA", source))->empty
  matches(
    run.log(200.0, cast("7FF9", source)).alerts,
    [{"messageKey": "global.lookAway", "severity": "alert"}],
  )
})

asyncTest("renders Cross Lasers relative to the boss in both languages", options, async () => {
  let run = enter()
  let alerts = run.log(100.0, cast("7AD8", administrator)).alerts
  matches(alerts, [{"severity": "alert", "dueMs": 100}])
  let alert = alerts[0]->Option.getOrThrow
  matches(
    await translate(alert.messageKey, None),
    [{"text": "Go Intercardinal of Boss"}, {"text": "보스의 대각선 방향으로 피하기"}],
  )
})

Vitest.verify("reports Interception in marker order at the first observed component cast", () => {
  let run = enter()
  run.log(100.0, opening)->ignore
  run.log(1000.0, marker("0188", alpha))->ignore
  run.log(1001.0, marker("0186", beta))->ignore
  run.log(1002.0, marker("0187", gamma))->ignore
  matches(
    run.log(3000.0, cube).alerts,
    [
      {
        "messageKey": "interceptionSequence",
        "durationMs": 12000,
        "severity": "info",
        "dueMs": 3000,
        "values": sequence,
      },
    ],
  )
  run.log(5000.0, ball)->empty
  run.log(7000.0, egg)->empty
})

Vitest.verify("keeps an Interception slot when distinct cubes agree on the same marker", () => {
  let run = enter()
  run.log(100.0, opening)->ignore
  run.log(1000.0, marker("0186", beta))->ignore
  run.log(1001.0, marker("0186", secondCube))->ignore
  run.log(1002.0, marker("0187", gamma))->ignore
  run.log(1003.0, marker("0188", alpha))->ignore
  matches(
    run.log(3000.0, cube).alerts,
    [{"messageKey": "interceptionSequence", "values": sequence}],
  )
})

Vitest.verify(
  "rejects two Interception slots for a cube that already corroborated the first",
  () => {
    let run = enter()
    run.log(100.0, opening)->ignore
    run.log(1000.0, marker("0186", beta))->ignore
    run.log(1001.0, marker("0186", secondCube))->ignore
    run.log(1002.0, marker("0187", secondCube))->ignore
    run.log(1003.0, marker("0188", alpha))->ignore
    run.log(3000.0, cube)->empty
  },
)

Vitest.verify(
  "does not announce the whole Interception route on a later cast after missing an opening marker",
  () => {
    let run = enter()
    run.log(100.0, opening)->ignore
    run.log(1000.0, marker("0186", beta))->ignore
    run.log(1002.0, marker("0188", alpha))->ignore
    run.log(3000.0, cube)->empty
    run.log(3150.0, marker("0187", gamma))->ignore
    run.log(5000.0, ball)->empty
  },
)

["0186", "0187", "0188"]->Array.forEach(omitted => {
  Vitest.verify(`withholds Interception with marker ${omitted} missing`, () => {
    let run = enter()
    run.log(100.0, opening)->ignore
    markRoute(run, 1000.0, ~omitted, ())
    run.log(3000.0, cube)->empty
  })
})

Vitest.verify(
  "never reuses the prior Interception order after a second start with cleanup omitted",
  () => {
    let run = enter()
    run.log(100.0, opening)->ignore
    markRoute(run, 1000.0, ())
    equal(run.log(3000.0, cube).alerts->Array.length, 1)

    run.log(31000.0, opening)->ignore
    run.log(32000.0, marker("0188", gamma))->ignore
    run.log(34000.0, cube)->empty
  },
)

Vitest.verify("does not complete Interception from marks across unobserved uses", () => {
  let run = enter()
  run.log(100.0, opening)->ignore
  run.log(1000.0, marker("0186", beta))->ignore
  run.log(1001.0, marker("0187", gamma))->ignore
  // The prior third marker, component casts and cleanup are missing along with the new opener.
  run.log(31000.0, marker("0188", alpha))->ignore
  run.log(33000.0, cube)->empty
})

Vitest.verify(
  "withholds the full Interception route when the first observed component contradicts its start",
  () => {
    let run = enter()
    run.log(100.0, opening)->ignore
    markRoute(run, 1000.0, ())
    run.log(3000.0, ball)->empty
    run.log(5000.0, cube)->empty
  },
)

[(13599.0, [{"messageKey": "interceptionSequence"}]), (13600.0, [])]->Array.forEach(((
  componentAt,
  alerts,
)) => {
  Vitest.verify(
    "checks the Interception evidence horizon at " ++ Float.toString(componentAt) ++ " ms",
    () => {
      let run = enter()
      run.log(100.0, duration("7ADA", administrator, None, 1.5))->ignore
      markRoute(run, 1700.0, ())
      matches(run.log(componentAt, cube).alerts, alerts)
    },
  )
})

Vitest.verify(
  "invalidates Salvo on the observed Parallel Execution even before the cast deadline",
  () => {
    let run = enter()
    run.log(100.0, salvo)->ignore
    run.log(2000.0, northInward)->ignore
    run.log(2001.0, cast("7ADE", administrator))->ignore
    run.log(2002.0, eastInward)->empty
  },
)

[
  (
    "Northeast between inward eggs",
    northInward,
    eastInward,
    "betweenEggs",
    "NE",
    "Northeast, between eggs",
    "북동쪽, 알 사이",
  ),
  (
    "Northwest for opposed headings",
    northInward,
    eastFacingNorth,
    "safeCorner",
    "NW",
    "Northwest",
    "북서쪽",
  ),
  (
    "Northwest for the reverse arrival order",
    eastFacingNorth,
    northInward,
    "safeCorner",
    "NW",
    "Northwest",
    "북서쪽",
  ),
]->Array.forEach(((label, first, second, messageKey, safe, enText, koText)) => {
  asyncTest(`calls the Salvo corner ${label}`, options, async () => {
    let run = enter()
    run.log(100.0, salvo)->ignore
    run.log(2000.0, first)->empty
    let alerts = run.log(2001.0, second).alerts
    matches(
      alerts,
      [
        {
          "messageKey": messageKey,
          "speechKey": messageKey,
          "durationMs": 8000,
          "severity": "info",
          "dueMs": 2001,
          "values": {"safe": safe},
        },
      ],
    )
    let values = alerts[0]->Option.flatMap(alert => alert.values)
    matches(await translate(messageKey, values), [{"text": enText}, {"text": koText}])
  })
})

Vitest.verify(
  "cannot pair a duplicate actor row or an egg with an unavailable cast coordinate",
  () => {
    let run = enter()
    run.log(100.0, salvo)->ignore
    run.log(2000.0, northInward)->empty
    run.log(2001.0, salvoEgg(alpha, Some(-290.0), -300.0, -.Math.Constants.pi /. 2.0))->empty
    run.log(2002.0, salvoEgg(eastEgg, None, -300.0, Math.Constants.pi))->empty
  },
)

Vitest.verify(
  "retires a Salvo with incomplete evidence before the next pair without start or cleanup",
  () => {
    let run = enter()
    run.log(100.0, salvo)->ignore
    run.log(2000.0, northInward)->empty
    run.log(2001.0, salvoEgg(eastEgg, None, -300.0, -.Math.Constants.pi /. 2.0))->empty
    let newEast = {...alpha, id: "40000016"}
    let newNorth = {...alpha, id: "40000017"}
    run.log(33000.0, salvoEgg(newEast, Some(-290.0), -300.0, -.Math.Constants.pi /. 2.0))->empty
    run.log(33001.0, salvoEgg(newNorth, Some(-300.0), -310.0, 0.0))->empty
  },
)

Vitest.verify("discards an unpaired egg when a second Salvo starts without cleanup", () => {
  let run = enter()
  run.log(100.0, salvo)->ignore
  run.log(2000.0, northInward)->ignore

  run.log(31000.0, salvo)->ignore
  run.log(33000.0, eastInward)->empty
  matches(
    run.log(33001.0, northInward).alerts,
    [{"messageKey": "betweenEggs", "values": {"safe": "NE"}}],
  )
})

Vitest.verify(
  "cannot pair an old Salvo egg with a later use when its opener and cleanup are missing",
  () => {
    let run = enter()
    run.log(100.0, salvo)->ignore
    run.log(2000.0, northInward)->ignore
    let west = {...alpha, id: "40000016"}
    let south = {...alpha, id: "40000017"}
    run.log(32000.0, salvoEgg(west, Some(-310.0), -300.0, Math.Constants.pi /. 2.0))->empty
    run.log(32001.0, salvoEgg(south, Some(-300.0), -290.0, Math.Constants.pi))->empty
  },
)

[
  (3499.0, [{"messageKey": "betweenEggs", "values": {"safe": "NE"}}]),
  (3500.0, []),
]->Array.forEach(((secondAt, alerts)) => {
  Vitest.verify(
    "requires two simultaneously active Salvo casts at " ++ Float.toString(secondAt) ++ " ms",
    () => {
      let run = enter()
      run.log(100.0, salvo)->ignore
      run.log(2000.0, northInward)->ignore
      matches(run.log(secondAt, eastInward).alerts, alerts)
    },
  )
})

["260 104:0:1:0:1", "Director 21:80034E6C:4000000F:B5D:00:00:00"]->Array.forEach(reset => {
  Vitest.verify(`clears interrupted Salvo evidence on ${reset}`, () => {
    let run = enter()
    run.log(50.0, "260 104:0:0:0:0")->ignore
    run.log(100.0, salvo)->ignore
    run.log(2000.0, northInward)->ignore
    run.log(3000.0, reset)->ignore
    run.log(4000.0, eastInward)->empty
    run.log(4001.0, northInward)->empty
  })
})
