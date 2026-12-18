open LogTest

let time = "2026-11-03T12:00:00+09:00"
let words =
  ["3E", "0", "750003", "565D0000"]
  ->Array.concat(Array.make(~length=10, "0"))
  ->Array.concat(["", ""])
let fields = words->Array.concat([
  // Target evidence omits HP and X. The reported zero MP is a real observation.
  "",
  "",
  "0",
  "10000",
  "",
  "",
  "",
  "-1.25",
  "5",
  "-2",
  "123",
  "456",
  "789",
  "1000",
  "",
  "",
  "-1.2E-4",
  "20",
  "30",
  "0.5",
  "ABCDEF",
  "0",
  "1",
  "00",
  "",
  "01",
  "5678",
  "1234",
  "0.600",
  "8D5A",
])

let network = (~tail=fields, ~kind="21", ~target="10000001", ()) =>
  [kind, time, "40000001", "Boss", "ABCD", "Attack: Variant", target, ""]
  ->Array.concat(tail)
  ->Array.concat(["0123456789abcdef"])
  ->Array.join("|")
let display = (~tail=fields, ~kind="ActionEffect 15", ~target="10000001", ()) =>
  "[12:00:00.000] " ++
  kind ++
  ":40000001:Boss:ABCD:Attack: Variant:" ++
  target ++
  "::" ++
  tail->Array.join(":")

examples("preserves shifted and unavailable action slots in order", [network(), display()], line =>
  matches(
    line,
    {
      "event": {
        "ability": "Attack: Variant",
        "actionSequence": "ABCDEF",
        "effects": [{"flags": "3E", "value": "0"}, {"flags": "750003", "value": "565D0000"}]
        ->Array.concat(Array.make(~length=5, {"flags": "0", "value": "0"}))
        ->Array.concat([{"flags": "", "value": ""}]),
        "kind": "Ability",
        "lineType": "21",
        "messageType": "ActionEffect",
        "metadata": {
          "actionAnimationId": "1234",
          "actionId": "5678",
          "animationLockTime": "0.600",
          "effectDisplayType": "01",
          "ownerId": "00",
          "ownerName": "",
          "rotationHex": "8D5A",
        },
        "sourceSnapshot": {
          "currentHp": 123,
          "currentMp": 789,
          "heading": 0.5,
          "maxHp": 456,
          "maxMp": 1000,
          "x": -0.00012,
          "y": 20,
          "z": 30,
        },
        "targetSnapshot": {
          "currentHp": "",
          "currentMp": 0,
          "heading": -2,
          "maxHp": "",
          "maxMp": 10000,
          "x": "",
          "y": -1.25,
          "z": 5,
        },
      },
      "kind": "event",
    },
  )
)
Vitest.verify("preserves the area action's identity and exposes the raw effect words", () => {
  let owned = fields->Array.copy
  // The first eight fields are already in the line prefix.
  owned->Array.setUnsafe(40, "Owning Player")
  [
    network(~tail=owned, ~kind="22", ()),
    display(~tail=owned, ~kind="AOEActionEffect 16", ()),
  ]->Array.forEach(line =>
    switch event(line) {
    | NetworkAOEAbility({
        lineType,
        messageType,
        metadata,
        sourceSnapshot,
        targetSnapshot,
        effects,
      }) =>
      equal(lineType, Events.Line22)
      equal(messageType, #AOEActionEffect)
      metadata
      ->Vitest.expect
      ->Vitest.matches({"actionAnimationId": "1234", "ownerName": "Owning Player"})
      equal(sourceSnapshot.x, Events.Observed(-0.00012))
      equal(targetSnapshot.currentMp, Events.Observed(0.0))
      equal(effects->Array.get(1)->Option.map(effect => effect.value), Some("565D0000"))
    | _ => JsError.throwWithMessage("Expected area action evidence")
    }
  )
})
examples(
  "preserves a blank action target",
  [network(~target="", ()), display(~target="", ())],
  line => matches(line, {"event": {"target": "", "targetId": ""}, "kind": "event"}),
)
examples(
  "rejects malformed action records",
  [
    network(~tail=["not-hex"]->Array.concat(fields->Array.slice(~start=1)), ()),
    display(
      ~tail=fields
      ->Array.slice(~start=0, ~end=15)
      ->Array.concat(["123456789"])
      ->Array.concat(fields->Array.slice(~start=16)),
      (),
    ),
    network(~tail=fields->Array.slice(~start=0, ~end=-1), ()),
    display(~tail=fields->Array.slice(~start=0, ~end=-1), ()),
    network()->String.replace("|123|456|", "|-1|456|"),
    display()->String.replace(":-1.2E-4:", ":1E999:"),
    network()->String.replace(time, "[12:00:00.000]"),
    display()->String.replace("[12:00:00.000]", "[25:00:00.000]"),
  ],
  invalid,
)
Vitest.verify("freezes evidence shared by all action consumers", () => {
  switch event(network()) {
  | Ability({effects, metadata, sourceSnapshot, targetSnapshot}) =>
    equal(set(effects, "0", {"flags": "0", "value": "0"}), false)
    let first = effects->Array.get(0)->Option.getOrThrow
    equal(set(first, "flags", "0"), false)
    equal(first.flags, "3E")
    equal(set(metadata, "ownerName", "Changed"), false)
    equal(set(sourceSnapshot, "x", 0), false)
    equal(set(targetSnapshot, "currentHp", 0), false)
  | _ => JsError.throwWithMessage("Expected action-effect evidence")
  }
})

module Extended = {
  let timestamp = "2026-10-30T12:00:00.0000000+09:00"
  let checksum = "0123456789abcdef"
  let ability = (kind, index, count) => {
    // Fill documented field offsets using synthetic actor IDs.
    let fields = Array.make(~length=55, "0")
    let prefix = [kind, timestamp, "40000001", "Boss", "3FC4", "Attack", "10000001", "Player"]
    prefix->Array.forEachWithIndex((value, index) => fields->Array.setUnsafe(index, value))
    [(44, "ABCDEF01"), (45, index), (46, count), (54, checksum)]->Array.forEach(((index, value)) =>
      fields->Array.setUnsafe(index, value)
    )
    fields->Array.join("|")
  }

  examples(
    "normalizes exponent notation in the pinned UpdateHp record",
    [
      "39|2021-04-26T14:13:21.6370000-04:00|10592642|Senor Esteban|54792|54792|10000|10000|0|0|100.268|114.22|-1.837917E-09|3.141593|883da0db11a9c950eefdbcbc50e86eca",
      "[14:13:21.637] UpdateHp 27:10592642:Senor Esteban:54792:54792:10000:10000:0:0:100.268:114.22:-1.837917E-09:3.141593",
    ],
    line => {
      matches(line, {"event": {"kind": "NetworkUpdateHP", "z": -1.837917e-9}, "kind": "event"})
      invalid(line->String.replace("-1.837917E-09", "1E999"))
    },
  )

  Vitest.verify("extracts the local job from documented player-stat records", () => {
    let fields = "21:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:DEADBEEF"
    let line = "12|" ++ timestamp ++ "|" ++ fields->String.replaceAll(":", "|") ++ "|" ++ checksum
    let display = "[12:00:00.000] PlayerStats 0C:" ++ fields
    equal(parse(line), Events.Event({event: PlayerStats({job: 21, time: timestamp})}))
    equal(parse(display), Events.Event({event: PlayerStats({job: 21, time: "[12:00:00.000]"})}))
    invalid(line->String.replace("|21|", "|bad|"))
    invalid("[12:00:00.000] PlayerStats 0C:21:incomplete")
  })
  Vitest.verify("parses the documented Korean ACT display event layout", () => {
    let line = "[23:52:29.585] ActionEffect 15:10000001:Player:406F:Action:40000001:Dummy:722003:858E0000:1B:406F8000:0:0:0:0:0:0:0:0:0:0:0:0:44:44:0:10000:::253.56:-214.08:105.98:-2.43:206712:206712:10000:10000:::245.39:-238.26:111.49:0.42:002118CF:0:1:00::01:406F:406F:0.600:8D5A"
    matches(
      line,
      {
        "event": {
          "ability": "Action",
          "abilityId": "406F",
          "actionSequence": "002118CF",
          "effects": [
            {"flags": "722003", "value": "858E0000"},
            {"flags": "1B", "value": "406F8000"},
          ]->Array.concat(Array.make(~length=6, {"flags": "0", "value": "0"})),
          "kind": "Ability",
          "lineType": "21",
          "messageType": "ActionEffect",
          "source": "Player",
          "sourceId": "10000001",
          "target": "Dummy",
          "targetCount": 1,
          "targetId": "40000001",
          "targetIndex": 0,
          "time": "[23:52:29.585]",
        },
        "kind": "event",
      },
    )
    matches(
      line->String.replace("ActionEffect 15", "AOEActionEffect 16"),
      {
        "event": {"kind": "NetworkAOEAbility", "lineType": "22", "messageType": "AOEActionEffect"},
      },
    )
    matches(
      line->String.replace(":Action:", ":Action: Variant:"),
      {"event": {"ability": "Action: Variant"}},
    )
    invalid("[23:52:29.585] ActionEffect 15:truncated")
    invalid(line->String.replace("002118CF:0:1", "bad!:0:1"))
  })
  Vitest.verify("parses the local player and head markers in both layouts", () => {
    [
      ("00|" ++ timestamp ++ "|0038||rangbot start|" ++ checksum, timestamp),
      ("[12:00:00.000] ChatLog 00:0038::rangbot start", "[12:00:00.000]"),
    ]->Array.forEach(((line, time)) =>
      equal(
        parse(line),
        Events.Event({event: GameLog({code: "0038", text: "rangbot start", time})}),
      )
    )
    [
      ("02|" ++ timestamp ++ "|10000001|Player|" ++ checksum, timestamp),
      ("[12:00:00.000] ChangePrimaryPlayer 02:10000001:Player", "[12:00:00.000]"),
    ]->Array.forEach(((line, time)) =>
      equal(
        parse(line),
        Events.Event({event: Player({name: "Player", playerId: "10000001", time})}),
      )
    )
    [
      (
        "27|" ++ timestamp ++ "|10000001|Player|0000|0000|00A9|0000|0000|0000|" ++ checksum,
        timestamp,
      ),
      (
        "[12:00:00.000] TargetIcon 1B:10000001:Player:0000:0000:00A9:0000:0000:0000",
        "[12:00:00.000]",
      ),
    ]->Array.forEach(((line, time)) =>
      equal(
        parse(line),
        Events.Event({
          event: HeadMarker({
            data0: "0000",
            markerId: "00A9",
            target: "Player",
            targetId: "10000001",
            time,
          }),
        }),
      )
    )
  })
  Vitest.verify("distinguishes absent and blank head marker payloads", () => {
    let marker = "[12:00:00.000] TargetIcon 1B:10000001:Player:0000:0000:00A9"
    matches(marker, {"event": {"kind": "headMarker", "markerId": "00A9"}})
    parse(marker)->Vitest.expect->negated->hasProperty("event.data0")
    matches(marker ++ ":", {"event": {"data0": ""}})
  })
  Vitest.verify("preserves action identity and target indices for both action transports", () => {
    [
      ("21", "Ability", "ActionEffect"),
      ("22", "NetworkAOEAbility", "AOEActionEffect"),
    ]->Array.forEach(((lineType, kind, messageType)) => {
      matches(
        ability(lineType, "1", "8"),
        {
          "event": {
            "ability": "Attack",
            "abilityId": "3FC4",
            "actionSequence": "ABCDEF01",
            "effects": Array.make(~length=8, {"flags": "0", "value": "0"}),
            "kind": kind,
            "lineType": lineType,
            "messageType": messageType,
            "source": "Boss",
            "sourceId": "40000001",
            "target": "Player",
            "targetCount": 8,
            "targetId": "10000001",
            "targetIndex": 1,
            "time": timestamp,
          },
          "kind": "event",
        },
      )
      switch parse(ability(lineType, "0", "0")) {
      | Event(_) => ()
      | _ => JsError.throwWithMessage("Expected an action observation with zero targets")
      }
    })
  })
  Vitest.verify("rejects truncated and invalid supported action and identity records", () => {
    invalid("02|" ++ timestamp ++ "|missing")
    invalid("27|" ++ timestamp ++ "|10000001|Player|0000|0000|not-hex|" ++ checksum)
    invalid(ability("21", "bad", "1"))
  })
}
