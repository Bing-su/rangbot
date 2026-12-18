module Matcher = RuleMatcher
let equal = LogTest.equal
@send external errorMatches: (Vitest.matcher, string) => unit = "toThrow"

let parse = (eventKind, matchFields) =>
  Matcher.parse(Matcher.matcherSchema, {"eventKind": eventKind, "match": matchFields})

Vitest.verify(
  "matches fixed-width map fields by value and keeps a missing instance distinct from zero",
  () => {
    let event = LogInput.eventView(
      LogTest.event("257|2026-11-02T00:00:00.000Z||00020001|0A|0|0|0123456789ABCDEF"),
    )
    equal(Matcher.matches(event, parse("MapEffect", {"flags": "20001", "location": "a"})), true)
    equal(Matcher.matches(event, parse("MapEffect", {"instance": "0"})), false)
    equal(Matcher.matches(event, parse("MapEffect", {"instance": ""})), true)
    Vitest.expect(() => parse("MapEffect", {"location": "1FF"}))->errorMatches(
      "Invalid log match field or value",
    )
  },
)

Vitest.verify("retains the spellings of chat filter codes and text", () => {
  let event = LogInput.eventView(
    LogTest.event("00|2026-11-02T00:00:00.000Z|0038||02|0123456789ABCDEF"),
  )
  [("0038", "02", true), ("38", "02", false), ("0038", "2", false)]->Array.forEach(((
    code,
    text,
    expected,
  )) => {
    equal(Matcher.matches(event, parse("gameLog", {"code": code, "text": text})), expected)
  })
})
