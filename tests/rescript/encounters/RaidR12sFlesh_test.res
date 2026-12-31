open EncounterTimelineScenario
open R12sFleshModel
check("r12s-flesh", "classifies order effects without exposing dictionary membership rules", () => {
  equal(["BBC", "BBD", "BBE", "D7B"]->Array.map(inLineOrder), [1.0, 2.0, 3.0, 4.0])
  ["1290", "1292", "unknown", "constructor", "__proto__"]->Array.forEach(effect => {
    equal(inLineOrder(effect), None)
  })
})

let registration = registration("dt-raid-r12s")
let boss: Input.actor = {id: "40000001", name: "Lindwurm"}
let player: Input.actor = {id: "10000001", name: "Player"}
let beginning = [
  Driver.wire(Input.zone(1.0, 0.0, "52F")),
  Driver.wire(Input.log(2.0, 0.0, "ChangePrimaryPlayer 02:10000001:Player")),
]
let effects = ["BBC", "BBD", "BBE", "D7B"]
let gain = (effectId, ~seconds=10.0, ()) =>
  Input.gain(effectId, boss, player, Some("00"), Some(seconds))
let action = abilityId => Input.action(abilityId, boss, None)
let soak = (abilityId, ~targetId=player.id, ()) => {
  let fields = action(abilityId)->String.split("|")
  fields->Array.setUnsafe(6, targetId)
  fields->Array.setUnsafe(7, "Player")
  fields->Array.join("|")
}
[
  (120.0, 120.0, ["SE", "NW", "SW", "NE"]),
  (120.0, 80.0, ["NE", "SW", "NW", "SE"]),
  (80.0, 80.0, ["NW", "SE", "NE", "SW"]),
  (80.0, 120.0, ["SW", "NE", "SE", "NW"]),
]->Array.forEach(((x, y, expected)) =>
  check(
    "r12s-flesh",
    `uses the entire observed quadrant plan for (${Driver.text(x)}, ${Driver.text(y)})`,
    () => {
      equal(blobTowerPattern({x, y}), expected)
      equal(blobTowerPattern({x: 100.0, y: 100.0}), None)
    },
  )
)

check(
  "r12s-flesh",
  "rotates coil exits in reverse and does not count a duplicate chain as another round",
  () => {
    equal(coilExit(initialFlesh(), None), None)
    equal(coilExit({...initialFlesh(), coilStart: Null.make("E"), splits: 1}, None), "N")
    equal(coilExit({...initialFlesh(), coilStart: Null.make("E"), splits: 1}, Some(true)), "S")
    let state = addChainLink(initialFlesh(), "10000001", "10000002")
    equal(addChainLink(state, "10000002", "10000001"), state)
  },
)

["alpha", "beta"]->Array.forEach(bond =>
  checkAsync(
    "r12s-flesh",
    `combines the late ${bond} bond with each personal order and localized speech`,
    async () => {
      let i18n = await ContentRuntime.createI18n("ko", registration.catalogs)
      effects->Array.forEachWithIndex(
        (effect, ordinal) => {
          let index = Int.toFloat(ordinal)
          let {session: current} = Driver.runEncounter(
            EncounterCompiler.unknown(registration.encounter),
            beginning->Array.concat([
              Driver.wire(Input.log(3.0, 1.0, gain(effect, ()))),
              Driver.wire(Input.log(4.0, 200.0, gain(bond == "alpha" ? "1290" : "1292", ()))),
              Driver.wire(Input.tick(5.0, 501.0)),
            ]),
            None,
            None,
          )
          let messageKey = `fleshOrder${bond}${Driver.text(index +. 1.0)}`
          partial(
            current.alerts,
            [
              {
                "messageKey": messageKey,
                "speechKey": `${messageKey}Speech`,
                "severity": "info",
                "durationMs": 10000.0,
              },
            ],
          )
          equal(translated(i18n, `${messageKey}Speech`, None)->Option.isSome, true)
          equal(current.contentFailures, [])
        },
      )
    },
  )
)

check(
  "r12s-flesh",
  "keeps the first alpha receipt scheduled while later receipts update the bond",
  () => {
    let {frames, session: current} = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      beginning->Array.concat([
        Driver.wire(Input.log(3.0, 1.0, gain("1290", ~seconds=35.0, ()))),
        Driver.wire(Input.log(4.0, 200.0, gain("1290", ~seconds=40.01, ()))),
        Driver.wire(Input.log(5.0, 300.0, gain("1292", ()))),
        Driver.wire(Input.tick(6.0, 26001.0)),
        Driver.wire(Input.tick(7.0, 40000.0)),
      ]),
      None,
      None,
    )
    partial(frames->Array.get(4)->Option.map(item => item.sharedState), {"flesh": {"bond": "beta"}})
    partial(
      frames->Array.get(5)->Option.map(item => item.alerts),
      [{"messageKey": "fleshAlphaInitial3", "dueMs": 26001.0}],
    )
    equal(current.alerts, [])
    equal(current.contentFailures, [])
  },
)

check(
  "r12s-flesh",
  "keeps the earlier alpha receipt ahead of an order reminder with the same deadline",
  () => {
    let {session: current} = Driver.runEncounter(
      EncounterCompiler.unknown(registration.encounter),
      beginning->Array.concat([
        Driver.wire(Input.log(3.0, 1.0, gain("1290", ~seconds=35.0, ()))),
        Driver.wire(Input.log(4.0, 25501.0, gain("BBC", ()))),
        Driver.wire(Input.tick(5.0, 26001.0)),
      ]),
      None,
      None,
    )
    equal(
      current.alerts->Array.map(alert => (alert.messageKey, alert.dueMs)),
      [("fleshAlphaInitial3", 26001.0), ("fleshOrderalpha1", 26001.0)],
    )
    equal(current.contentFailures, [])
  },
)

[
  (35.0, 26001.0, 3.0),
  (37.0, 26001.0, 3.0),
  (37.01, 31001.0, 3.0),
  (40.0, 31001.0, 3.0),
  (40.01, 31001.0, 4.0),
]->Array.forEach(((duration, dueMs, order)) =>
  check(
    "r12s-flesh",
    `preserves independent duration thresholds for ${Driver.text(duration)}-second alpha`,
    () => {
      let {frames, session: current} = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        beginning->Array.concat([
          Driver.wire(Input.log(3.0, 1.0, gain("1290", ~seconds=duration, ()))),
          Driver.wire(Input.tick(4.0, dueMs -. 1.0)),
          Driver.wire(Input.tick(5.0, dueMs)),
        ]),
        None,
        None,
      )
      equal(frames->Array.get(3)->Option.map(item => item.alerts), [])
      partial(
        current.alerts,
        [{"messageKey": `fleshAlphaInitial${Driver.text(order)}`, "dueMs": dueMs}],
      )
    },
  )
)

[
  ("en", "alpha", "N"),
  ("en", "beta", "S"),
  ("ko", "alpha", "북"),
  ("ko", "beta", "남"),
]->Array.forEach(((language, bond, exit)) =>
  checkAsync(
    "r12s-flesh",
    `renders ${language} ${bond} chain orders with the observed ${exit} coil exit`,
    async () => {
      let i18n = await ContentRuntime.createI18n(language, registration.catalogs)
      effects->Array.forEachWithIndex(
        (effect, ordinal) => {
          let index = Int.toFloat(ordinal)
          let {session: current} = Driver.runEncounter(
            EncounterCompiler.unknown(registration.encounter),
            beginning->Array.concat([
              Driver.wire(Input.log(3.0, 1.0, gain(effect, ()))),
              Driver.wire(Input.log(4.0, 2.0, gain(bond == "alpha" ? "1290" : "1292", ()))),
              Driver.wire(Input.log(5.0, 100.0, "263 107:40000001:B4B6:120:120:0:0")),
              Driver.wire(Input.log(6.0, 200.0, Input.cast("B4B8", boss, None, None))),
              Driver.wire(Input.log(7.0, 300.0, action("B4BC"))),
              Driver.wire(Input.log(8.0, 400.0, gain(bond == "alpha" ? "1291" : "1293", ()))),
            ]),
            None,
            None,
          )
          let alert = EncounterScenario.at(current.alerts, 0)
          equal(
            Some(alert.messageKey),
            Some(
              `fleshChains${bond}${Driver.text(index +. 1.0)}${Driver.text(
                  bond == "alpha" && index < 2.0 ? "Direction" : "",
                )}`,
            ),
          )
          equal(
            renderValues(alert)->Option.flatMap(values => values->Dict.get("exit")),
            Some(ContentRuntime.Text(bond == "alpha" ? "N" : "S")),
          )
          let translated = translatedMessage(
            i18n,
            Some(alert.messageKey)->Option.getOr("missing"),
            Some({values: ?renderValues(alert)}),
          )
          if translated == None {
            JsError.throwWithMessage("Expected a translated chain reminder")
          }
          equal(translated->Option.mapOr(false, text => text->String.includes(`(${exit})`)), true)
          equal(current.contentFailures, [])
        },
      )
    },
  )
)

check("r12s-flesh", "collects all order packets before the shared delayed task resolves", () => {
  let {session: current} = Driver.runEncounter(
    EncounterCompiler.unknown(registration.encounter),
    beginning->Array.concat([
      Driver.wire(
        Input.log(3.0, 1.0, Input.gain("BBC", boss, {id: "10000002", name: "Other"}, None, None)),
      ),
      Driver.wire(Input.log(4.0, 200.0, gain("D7B", ()))),
      Driver.wire(Input.tick(5.0, 501.0)),
    ]),
    None,
    None,
  )
  partial(current.alerts, [{"messageKey": "fleshOrder", "values": {"num": 4.0}}])
})

[("BBC", 3.0), ("BBD", 4.0), ("BBE", 1.0), ("D7B", 2.0)]->Array.forEach(((effect, count)) =>
  check(
    "r12s-flesh",
    `follows beta ${effect} with observed chain tower ${Driver.text(count)}`,
    () => {
      let links = Array.fromInitializer(
        ~length=Int.fromFloat(count),
        ordinal => {
          let index = Int.toFloat(ordinal)
          Driver.wire(
            Input.log(
              index +. 5.0,
              1000.0 +. index *. 1000.0,
              `Tether 23:1000001${Driver.text(index)}:One:1000002${Driver.text(
                  index,
                )}:Two:0000:0000:016E:0000:0000:0000`,
            ),
          )
        },
      )
      let {session: current} = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        beginning
        ->Array.concat([
          Driver.wire(Input.log(3.0, 0.0, gain(effect, ()))),
          Driver.wire(Input.log(4.0, 1.0, gain("1292", ()))),
        ])
        ->Array.concat(links)
        ->Array.concat([Driver.wire(Input.log(count +. 5.0, 5000.0, action("B4B4")))]),
        None,
        None,
      )
      partial(current.alerts, [{"messageKey": "fleshChainTower", "values": {"num": count}}])
      equal(current.contentFailures, [])
    },
  )
)

[(4.0, "fleshMiddle"), (5.0, "fleshOut")]->Array.forEach(((splits, key)) =>
  check(
    "r12s-flesh",
    `updates a beta tower exit after ${Driver.text(splits)} Skinsplitters`,
    () => {
      let {session: current} = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        beginning
        ->Array.concat([Driver.wire(Input.log(3.0, 0.0, gain("1292", ())))])
        ->Array.concat(
          Array.fromInitializer(
            ~length=Int.fromFloat(splits),
            ordinal => {
              let index = Int.toFloat(ordinal)
              Driver.wire(Input.log(index +. 4.0, 100.0 +. index *. 1200.0, action("B4BC")))
            },
          ),
        )
        ->Array.concat([Driver.wire(Input.log(splits +. 4.0, 7000.0, soak("B4B3", ())))]),
        None,
        None,
      )
      partial(current.alerts, [{"messageKey": key, "severity": "info"}])
      equal(current.contentFailures, [])
    },
  )
)

effects->Array.forEach(effect =>
  check(
    "r12s-flesh",
    `sends alpha ${Driver.text(effect)} back to the middle only after its own matching tower`,
    () => {
      let order = Int.toFloat(effects->Array.findIndex(item => item == effect) + 1)
      let inputs =
        beginning
        ->Array.concat([
          Driver.wire(Input.log(3.0, 0.0, gain(effect, ()))),
          Driver.wire(Input.log(4.0, 1.0, gain("1290", ()))),
        ])
        ->Array.concat(
          Array.fromInitializer(
            ~length=Int.fromFloat(order),
            ordinal => {
              let index = Int.toFloat(ordinal)
              Driver.wire(Input.log(index +. 5.0, 100.0 +. index *. 1200.0, action("B4BC")))
            },
          ),
        )
      let other = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        inputs->Array.concat([
          Driver.wire(Input.tick(order +. 5.0, 5500.0)),
          Driver.wire(Input.log(order +. 6.0, 6000.0, soak("B4B7", ~targetId="10000002", ()))),
        ]),
        None,
        None,
      ).session
      let self = Driver.runEncounter(
        EncounterCompiler.unknown(registration.encounter),
        inputs->Array.concat([
          Driver.wire(Input.tick(order +. 5.0, 5500.0)),
          Driver.wire(Input.log(order +. 6.0, 6000.0, soak("B4B7", ()))),
        ]),
        None,
        None,
      ).session
      equal(other.alerts, [])
      partial(self.alerts, [{"messageKey": "fleshMiddle", "severity": "info"}])
      equal(self.contentFailures, [])
    },
  )
)

check("r12s-flesh", "uses an order received between a beta tether and its tower hit", () => {
  let run = Driver.runEncounter(
    EncounterCompiler.unknown(registration.encounter),
    beginning,
    None,
    None,
  )
  run.log(1.0, gain("1292", ()))->ignore
  let link = "Tether 23:10000010:One:10000020:Two:0000:0000:016E:0000:0000:0000"
  partial(run.log(100.0, link).alerts, [{"messageKey": "fleshTether", "values": {"num": 1.0}}])
  run.log(200.0, gain("BBE", ()))->ignore
  partial(
    run.log(300.0, action("B4B4")).alerts,
    [{"messageKey": "fleshChainTower", "values": {"num": 1.0}}],
  )
})

check("r12s-flesh", "orders on either side of a delivery start separate 500 ms windows", () => {
  let run = Driver.runEncounter(
    EncounterCompiler.unknown(registration.encounter),
    beginning,
    None,
    None,
  )
  run.log(1.0, gain("BBC", ()))->ignore
  run.log(501.0, gain("BBD", ()))->ignore
  partial(run.tick(501.0).alerts, [{"messageKey": "fleshOrder", "values": {"num": 2.0}}])
  run.log(501.0, gain("BBE", ()))->ignore
  equal(run.tick(1000.0).alerts, [])
  partial(run.tick(1001.0).alerts, [{"messageKey": "fleshOrder", "values": {"num": 3.0}}])
  equal(run.failures, [])
})
