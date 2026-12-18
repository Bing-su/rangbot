let chat = ChatRules.chatRules
module Check = LogTest.Check
@module("$project/tests/fixtures/chat-rules.json") external shared: unknown = "default"
@module("fast-check") external record: 'generators => Check.generator<'value> = "record"
@val external copy: 'value => 'value = "structuredClone"
@send external throws: (Vitest.matcher, string) => unit = "toThrow"
type input = {
  code: string,
  mode?: string,
  text: string,
  delayMs?: float,
}
external input: ChatRuleCodecs.hostRule => input = "%identity"
let equal = LogTest.equal
let filters = (rules: array<input>) =>
  rules->Array.mapWithIndex((rule, index) =>
    {
      "id": Int.toString(index),
      "scope": "encounter",
      "on": {
        "eventKind": "gameLog",
        "match": {"code": rule.code, "text": rule.text},
        "textMode": rule.mode,
      },
      "delayMs": rule.delayMs,
    }
  )
let encounter = rules =>
  Replay.raw({
    "timeline": "timeline 2 \"Chat filters\" {}",
    "zoneId": "86",
    "encounterLogRules": filters(rules),
  })
let definition = encounter(
  ZodSchema.parse(chat.rulesSchema, shared)
  ->Array.map(input)
  ->Array.concat([
    {code: "0038", mode: "exact", text: "rangbot start"},
    {code: "0039", mode: "prefix", text: "전투 시작!"},
    {code: "001D", mode: "suffix", text: "나무인형을 쿡쿡 찌릅니다."},
  ]),
)
let verify = (name, check) => Vitest.verify("active encounter chat rules " ++ name, check)

verify("keeps filter order for timelines, triggers, cancellation and reset signals", () => {
  let on = text => {"eventKind": "gameLog", "match": {"code": "0038", "text": text}}
  let rules = [
    {
      "id": "0",
      "scope": "encounter",
      "on": on("trigger"),
      "task": {"cancelOn": {"on": on("cancel"), "matches": () => true}},
    },
  ]
  let definition = timeline =>
    Replay.raw({
      "zoneId": "86",
      "timeline": timeline,
      "resetOn": [on("reset")],
      "encounterLogRules": rules,
    })
  let texts = timeline =>
    chat.fromEncounters([definition(timeline)])->Array.map(rule => rule.ChatRuleCodecs.text)
  equal(
    texts(Some("timeline 2 \"Chat\" { start GameLog code=\"0038\" line=\"start\"; }")),
    ["start", "trigger", "cancel", "reset"],
  )
  equal(texts(None), ["reset", "trigger", "cancel"])
})

verify("derives the same bounded subscriptions from already prepared sessions", () => {
  equal(
    chat.fromSessions([CombatSession.create(definition, None)]),
    chat.fromEncounters([definition]),
  )
})

verify("exports deduplicated literal rules without exposing unrelated chat", () => {
  let expected = ZodSchema.parse(chat.rulesSchema, shared)
  let extra = ZodSchema.parse(
    chat.rulesSchema,
    Replay.raw([{"code": "0039", "mode": "prefix", "text": "전투 시작!"}]),
  )
  equal(chat.fromEncounters([definition]), expected->Array.concat(extra))
})

verify("rejects input rules that exceed host limits", () => {
  let tooLong = encounter([{code: "001D", text: "x"->String.repeat(257)}])
  Vitest.expect(() => chat.fromEncounters([tooLong]))->throws(
    "Too big: expected string to have <=256 characters",
  )
})

verify(
  "keeps first-seen filter order while distinguishing modes and ignoring trigger timing",
  () => {
    let rule: Check.generator<input> = record({
      "code": Check.constants(["0038", "0039", "001d", "001D"]),
      "mode": Check.constants(["exact", "prefix", "suffix"]),
      "text": Check.constants(["ready", "go", "전투 시작!"]),
      "delayMs": Check.integer({"min": 0.0, "max": 2000.0}),
    })
    let groups = Check.array(Check.array(rule, {"maxLength": 8}), {"maxLength": 4})
    Check.verify(
      Check.property(groups, inputs => {
        let original = copy(inputs)
        let expected = []
        inputs
        ->Array.flat
        ->Array.forEach(
          rule => {
            let current = {
              "code": rule.code->String.toUpperCase,
              "mode": rule.mode,
              "text": rule.text,
            }
            if (
              !(
                expected->Array.some(
                  candidate =>
                    candidate["code"] == current["code"] &&
                    candidate["mode"] == current["mode"] &&
                    candidate["text"] == current["text"],
                )
              )
            ) {
              expected->Array.push(current)->ignore
            }
          },
        )
        let definitions = inputs->Array.map(
          rules => {
            let duplicates = rules->Array.map(
              rule => {
                ...rule,
                delayMs: rule.delayMs->Option.getOr(0.0) +. 1.0,
              },
            )
            encounter(rules->Array.concat(duplicates))
          },
        )
        equal(chat.fromEncounters(definitions), expected)
        equal(chat.fromEncounters(definitions->Array.concat(definitions)), expected)
        equal(inputs, original)
      }),
      {
        "numRuns": 50,
        "examples": [
          [[]],
          [
            [
              [
                {
                  code: "0038",
                  delayMs: 1000.0,
                  mode: "exact",
                  text: "ready",
                },
                {
                  code: "0038",
                  delayMs: 0.0,
                  mode: "prefix",
                  text: "ready",
                },
                {
                  code: "0038",
                  delayMs: 2000.0,
                  mode: "exact",
                  text: "ready",
                },
                {
                  code: "0038",
                  delayMs: 0.0,
                  mode: "exact",
                  text: "go",
                },
              ],
            ],
          ],
        ],
      },
    )
  },
)

verify("enforces the combined limit after merging individually valid encounter filters", () => {
  let many = Array.fromInitializer(~length=257, index => {
    {code: "0038", delayMs: 0.0, text: "test-" ++ Int.toString(index)}
  })
  let left = encounter(many->Array.slice(~end=128))
  let right = encounter(many->Array.slice(~start=128, ~end=256))
  let overflowing = encounter(many->Array.slice(~start=128))
  equal(chat.fromEncounters([left, right])->Array.length, 256)
  Vitest.expect(() => chat.fromEncounters([left, overflowing]))->throws(
    "Too big: expected array to have <=256 items",
  )
})
