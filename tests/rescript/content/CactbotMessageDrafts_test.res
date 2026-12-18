module Messages = TriggerMessages
open EncounterScenario
@module("smol-toml") external toml: string => unknown = "parse"

let source = output =>
  StaticSource.parseSource({
    path: "encounter.ts",
    source: `export default { triggers: [{ id: 'Example', outputStrings: { ${output} } }] };`,
  })
let review = (title, check) => Vitest.verify("reaction message drafts " ++ title, check)

review("extracts every literal message with original translations and variable names", () => {
  let extracted = Messages.extractTriggerMessages(
    source(
      "text: { en: '${player}', ko: '${player} 대상' }, other: { en: 'Move', ko: '이동' }",
    ),
  )
  equal(extracted.diagnostics, [])
  partial(
    extracted.messages,
    [
      Replay.raw({
        "key": "Example.text",
        "translations": {"en": "${player}", "ko": "${player} 대상"},
        "variables": ["player"],
      }),
      Replay.raw({"key": "Example.other", "variables": []}),
    ],
  )
  equal(
    Messages.resourceCatalog(extracted.messages, English)->toml,
    {
      "messages": {"Example.text": "{{player}}", "Example.other": "Move"},
    },
  )
})

[
  ("text: { en: 'a', ko: 'b' }, ...mustNotExecute()", "mustNotExecute()"),
  ("text: { en: 'a', ko: 'b' }, text: { en: 'c', ko: 'd' }", "text: { en: 'c'"),
  ("[dynamic]: { en: 'a', ko: 'b' }", "[dynamic]"),
  ("text: compute()", "compute()"),
]->Array.forEach(((output, fragment)) =>
  review("retains unresolved source for manual review: " ++ output, () => {
    let extracted = Messages.extractTriggerMessages(source(output))
    equal(extracted.messages, [])
    equal(extracted.diagnostics->Array.length > 0, true)
    let diagnostic = at(extracted.diagnostics, 0)
    partial(diagnostic, {"path": "encounter.ts", "line": 1})
    equal(diagnostic.original->String.includes(fragment), true)
  })
)

review(
  "does not invent missing translations or substitute variables with per-content recipes",
  () => {
    let extracted = Messages.extractTriggerMessages(source("text: { en: '${dir} (Stay)' }"))
    partial(
      extracted.messages,
      [{"key": "Example.text", "translations": {"en": "${dir} (Stay)"}, "variables": ["dir"]}],
    )
    partial(extracted.diagnostics, [{"reason": "Missing ko text"}])
    equal(Messages.resourceCatalog(extracted.messages, Korean)->toml, {"messages": Dict.make()})
  },
)

["${player.name}", "${unfinished"]->Array.forEach(text =>
  review("keeps unresolved interpolation out of catalogs: " ++ text, () => {
    let extracted = Messages.extractTriggerMessages(
      source(`text: { en: '${text}', ko: '${text}' }`),
    )
    equal(at(extracted.messages, 0).translations->Dict.get("en"), Some(text))
    equal(extracted.diagnostics->Array.length, 2)
    equal(Messages.resourceCatalog(extracted.messages, English)->toml, {"messages": Dict.make()})
  })
)

review("accepts sources with no trigger-local messages", () => {
  let input = StaticSource.parseSource({path: "empty.ts", source: "export default {};"})
  equal(Messages.extractTriggerMessages(input), {"messages": [], "diagnostics": []})
})
