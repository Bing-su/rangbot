module Runtime = ContentRuntime
module Fixture = WireEncounterFixture
@module("$project/tests/fixtures/synthetic-example/en.toml?raw")
external english: string = "default"
@module("$project/tests/fixtures/synthetic-example/ko.toml?raw") external korean: string = "default"
@send external throws: (Vitest.matcher, string) => unit = "toThrow"
@send external throwsPattern: (Vitest.matcher, RegExp.t) => unit = "toThrow"
let equal = LogTest.equal
let strict = (actual, expected) => Vitest.expect(actual)->LogTest.strictlyEqual(expected)
let partial = EncounterScenario.partial
let read = (en, ko) => ContentCatalog.readCatalogs({en, ko})
let create = (language, en, ko) => Runtime.createI18n(language, read(en, ko))
let sync = (name, check) => Vitest.verify("localized encounter replay " ++ name, check)
let verify = (name, check) => Vitest.verifyAsync("localized encounter replay " ++ name, check)
let message = (i18n, key) => Runtime.translate(i18n, key, None)
let translated = (language, text): Runtime.translation => Translated({language, text})
let missing = (key: string): Runtime.translation => Missing({key: key})
let withValues = (i18n, key, ~language=?, values) =>
  Runtime.translate(
    i18n,
    key,
    Some({
      ?language,
      values: values
      ->Dict.toArray
      ->Array.map(((key, value)) => (key, Runtime.Text(value)))
      ->Dict.fromArray,
    }),
  )
let text = (translation: Runtime.translation) =>
  switch translation {
  | Translated({text}) => Some(text)
  | Missing(_) => None
  }

let aliasEnglish = `[messages]
warning = ["Move {{place}}", "Alternate wording"]
[names]
"Charge" = "Charge"
"Heavy Strike" = "Heavy Strike"
"Power Strike" = "Power Strike"
`
let aliasKorean = `[messages]
direction = ["북쪽", "위쪽"]
warning = ["{{place}}으로 이동", "다른 문구"]
nested = '$t(direction, {"lng": "ko"})'
[names]
"Charge" = ["돌진", "충전"]
"Heavy Strike" = "강타"
"Power Strike" = "강타"
`

verify("formats Korean particles without changing the template argument contract", async () => {
  let catalogs = read(
    "[messages]\nwarning = \"Watch {{target}}\"",
    "[messages]\nwarning = \"{{target, josa-이/가}} 대상입니다\"",
  )
  let i18n = await Runtime.createI18n("ko", catalogs)
  equal(Runtime.content.inspectParameters(catalogs), [])
  equal(withValues(i18n, "warning", dict{"target": "용"})->text, Some("용이 대상입니다"))
  equal(
    withValues(i18n, "warning", dict{"target": "마녀"})->text,
    Some("마녀가 대상입니다"),
  )
  equal(
    withValues(i18n, "warning", dict{"target": "용", "pair": "은/는"})->text,
    Some("용이 대상입니다"),
  )
  partial(message(i18n, "warning"), {"kind": "missing", "parameters": ["target"]})
})

verify("reports missing interpolation values without returning unresolved alert text", async () => {
  let i18n = await create(
    "ko",
    "[messages]\nwarning = \"Stack on {{target}}\"\nnested = \"$t(warning)\"",
    "[messages]",
  )
  equal(
    message(i18n, "warning"),
    Runtime.Missing({
      key: "warning",
      language: "en",
      namespace: "translation",
      parameters: ["target"],
      reason: Parameters,
    }),
  )
  equal(message(i18n, "nested")->text, None)
  equal(
    withValues(i18n, "warning", dict{"target": "{{literal}}"})->text,
    Some("Stack on {{literal}}"),
  )
})

sync("checks parameter parity in every translation alternative", () => {
  equal(
    Runtime.content.inspectParameters(read(aliasEnglish, aliasKorean)),
    [
      {"actual": [], "alternative": 1, "expected": ["place"], "key": "warning", "locale": "en"},
      {"actual": [], "alternative": 1, "expected": ["place"], "key": "warning", "locale": "ko"},
    ],
  )
})

verify(
  "displays the first array value with interpolation, nesting and English fallback",
  async () => {
    let i18n = await create("ko", aliasEnglish, aliasKorean)
    let fallback = await create("ko", aliasEnglish, "[messages]")
    equal(
      withValues(i18n, "warning", dict{"place": "북쪽"}),
      translated("ko", "북쪽으로 이동"),
    )
    equal(message(i18n, "nested")->text, Some("북쪽"))
    equal(message(i18n, "Charge"), missing("Charge"))
    equal(withValues(fallback, "warning", dict{"place": "north"}), translated("en", "Move north"))
  },
)

[
  "[messages]\nwarning = []",
  "[messages]\nwarning = [\"\"]",
  "[messages]\nwarning = [\"valid\", \"\"]",
  "[messages]\nwarning = [\"valid\", 1]",
  "[messages]\n[names]\n\"Charge\" = []",
  "[messages]\n[names]\n\"Charge\" = [\"돌진\", \"\"]",
]->Array.forEach(invalid =>
  sync("rejects empty or invalid translation alternatives: " ++ invalid, () => {
    Vitest.expect(() => read(aliasEnglish, invalid))->throwsPattern(/(Invalid input|Too small)/)
  })
)

verify("matches by ID independently of display language", async () => {
  let en = await create("en", english, korean)
  let ko = await create("ko", english, korean)
  let initial = CombatSession.create(Replay.raw(Fixture.example), None)
  let entered = CombatSession.step(
    initial,
    Replay.raw(CombatInputFixture.log(1.0, 0.0, "Territory 01:123:Example")),
  )
  let cast = CombatSession.step(
    entered,
    Replay.raw(
      CombatInputFixture.log(
        2.0,
        1000.0,
        "StartsCasting 14:40000001:Boss:ABCD:Test:40000001:Boss:1.00:0:0:0:0",
      ),
    ),
  )
  let due = CombatSession.step(cast, Replay.raw(CombatInputFixture.tick(3.0, 2000.0)))
  strict(
    CombatSession.upcoming(due, Some(5.0)),
    [
      {"id": "incoming", "remainingMs": 9000.0},
      {"id": "movement", "remainingMs": 17000.0},
      {"id": "followup", "remainingMs": 25000.0},
    ],
  )
  strict(
    due.alerts,
    [
      {
        "scope": "encounter",
        "dueMs": 2000.0,
        "instruction": Fixture.movement.alert.instruction,
        "messageKey": "move",
      },
    ],
  )
  strict(
    Runtime.translateTimeline(en, "Incoming attack", None),
    translated("en", "Incoming attack"),
  )
  strict(Runtime.translateTimeline(ko, "Incoming attack", None), translated("ko", "공격 예정"))
  let key = due.alerts->Array.get(0)->Option.mapOr("", alert => alert.messageKey)
  strict(message(en, key), translated("en", "Move to the northeast cell"))
  strict(message(ko, key), translated("ko", "북동쪽 칸으로 이동"))
})

verify("falls back to English and reports a missing key", async () => {
  let i18n = await create("ko", english, "[messages]")
  strict(message(i18n, "move"), translated("en", "Move to the northeast cell"))
  strict(message(i18n, "unknown"), missing("unknown"))
  Vitest.expect(() => read(english, "[messages]\nmove = \"\""))->throws(
    "Too small: expected string to have >=1 characters",
  )
})

verify("selects a content language without changing the i18n instance", async () => {
  let i18n = await create("en", english, korean)
  strict(
    Runtime.translateTimeline(i18n, "Incoming attack", Some({language: "ko"})),
    translated("ko", "공격 예정"),
  )
  equal(I18nextRuntime.language(i18n), "en")
})

verify(
  "keeps static nesting in the selected content language without expanding values",
  async () => {
    let i18n = await create(
      "en",
      "[messages]\ndirection = \"Left\"\nsequence = \"$t(direction) → {{next}}\"",
      "[messages]\ndirection = \"왼쪽\"\nsequence = \"$t(direction) → {{next}}\"",
    )
    partial(
      withValues(i18n, "sequence", ~language="ko", dict{"next": "오른쪽"}),
      {
        "language": "ko",
        "text": "왼쪽 → 오른쪽",
      },
    )
    let nested = withValues(i18n, "sequence", ~language="ko", dict{"next": "$t(direction)"})->text
    equal(nested->Option.mapOr(false, value => value->String.includes("→ $t(direction)")), true)
    equal(I18nextRuntime.language(i18n), "en")
  },
)

verify("treats message IDs literally and interpolates named values", async () => {
  let i18n = await create(
    "ko",
    "[messages]\n\"mechanic.move\" = \"Move to {{place}}\"",
    "[messages]",
  )
  strict(
    withValues(i18n, "mechanic.move", dict{"place": "north"}),
    translated("en", "Move to north"),
  )
})
