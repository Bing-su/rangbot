open LogTest

type input = {
  elapsedMs: int,
  kind: string,
  sequence: int,
  sourceId: string,
  imported?: bool,
  line?: string,
}

let numbered = CombatInputFixture.numbered

let encounter = raw(WireEncounterFixture.example)
let sourceId = "parser-test"
let castExamples = [
  "20|2026-10-30T12:00:01+09:00|40000001|Boss|ABCD|Attack|E0000000||1.50|0|0|0|0|0123456789abcdef",
  "[12:00:01.000] StartsCasting 14:40000001:Boss:ABCD:Attack:E0000000::1.50:0:0:0:0",
]

Vitest.verify("reads parsed observations as the schema-defined event union", () => {
  // This annotation checks that ingress exposes the parser's discriminated union directly.
  let parsed: LogEventTypes.parsed = LogInput.read(castExamples->Array.getUnsafe(0)).parsed
  switch parsed {
  | Event({event: StartsUsing(_) as event}) =>
    equal(ZodSchema.parse(LogEventCodecs.schema, event), event)
  | _ => JsError.throwWithMessage("Expected the validated cast fixture")
  }
})
Vitest.verify("preserves network and display cast observations", () =>
  castExamples->Array.forEach(line => {
    let parsed = event(line)
    switch parsed {
    | StartsUsing({castTimeMs, target}) =>
      equal(ZodSchema.parse(LogEventCodecs.schema, parsed), parsed)
      equal(castTimeMs, 1500.0)
      equal(target, "")
    | _ => JsError.throwWithMessage("Expected a parsed cast")
    }
  })
)
Vitest.verify("retains transport-specific timestamp validation", () => {
  invalid("02|[12:00:01.000]|10000001|Player|0123456789abcdef")
  invalid("[25:00:00.000] ChangePrimaryPlayer 02:10000001:Player")
})
Vitest.verify("enforces distinct party identities at the shared schema boundary", () => {
  let party = {
    "kind": "party",
    "partyCount": 2,
    "members": ["10FF0001", "10ff0001"],
    "time": "[12:00:01.000]",
  }
  equal(ZodSchema.safeParse(LogEventCodecs.party, party).data->Option.isNone, true)
})

Vitest.verify("rejects an action record missing fields from the numbered catalog", () => {
  let source =
    numbered
    ->Array.find(entry => entry.name == "Ability" && !(entry.line->String.startsWith("[")))
    ->Option.getOrThrow
  let parts = source.line->String.split("|")
  let line =
    parts
    ->Array.slice(~start=0, ~end=47)
    ->Array.concat(parts->Array.slice(~start=-1))
    ->Array.join("|")
  let result = LogInput.read(line)
  equal(result.parsed, Events.Invalid({}))
  equal(result.record, None)
})

Vitest.verify(
  "delivers pinned numbered examples identically in ordered live input and replay",
  () => {
    let inputs: array<input> = numbered->Array.mapWithIndex(({line}, index) => {
      elapsedMs: index,
      imported: false,
      kind: "log",
      line,
      sequence: index + 1,
      sourceId,
    })
    let replayed = Replay.runOrdered(encounter, sourceId, inputs, None)
    let live = inputs->Array.reduceWithIndex(InputAdapter.create(encounter, sourceId, None), (
      live,
      input,
      index,
    ) => {
      let state = InputAdapter.step(live, raw(input)).state
      equal(
        Some(state.session),
        replayed.frames->Array.get(index)->Option.map(frame => frame.state.session),
      )
      equal(state.session.record->Option.map(record => record.raw), input.line)
      state
    })
    let earlier = live.session
    let tick: input = {
      elapsedMs: inputs->Array.length,
      kind: "tick",
      sequence: inputs->Array.length + 1,
      sourceId,
    }
    let next = InputAdapter.step(live, raw(tick)).state.session
    equal(next.record, None)
    equal(earlier.record->Option.isSome, true)
  },
)
