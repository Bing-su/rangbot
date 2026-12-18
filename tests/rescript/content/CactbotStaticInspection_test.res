open ImporterTestIo
module Inspect = CactbotInspect
module Report = CactbotReport
module Files = ImporterFiles
module Messages = TriggerMessages

let source = (path, source): StaticSource.source => {path, source}
let inspect = input => Inspect.inspectTriggers(StaticSource.parseSource(input))
let at = EncounterScenario.at
let someObject = EncounterScenario.someObject
let containsObject = (items, pattern) =>
  EncounterTimelineScenario.contains(items, someObject(pattern))
let field = (item: Inspect.trigger, name) =>
  item.fields
  ->Array.find(field => Inspect.info(field).name == name)
  ->Option.getOrThrow(~message="Missing inspected field: " ++ name)
let mentions = (item, name, fragment) =>
  contains(Inspect.info(field(item, name)).implementation, fragment)
@send external errorMatches: (Vitest.matcher, string) => unit = "toThrow"
let check = (title, run) => Vitest.verify("cactbot static extraction " ++ title, run)
let output = source(
  "resources/outputs.ts",
  `export default {
    aoe: { en: 'AoE', ko: '전체 공격' },
    named: { en: 'Stack on \\n"\${player}"', ko: '"\${player}" 쉐어' },
    computed: (() => { throw new Error('must not execute'); })(),
  } as const;`,
)

check("extracts literal outputs without a selection list or executing other expressions", () => {
  let extracted = Inspect.extractResources(output)
  partial(
    extracted.messages,
    [
      Replay.raw({"key": "aoe", "path": output.path, "line": 2}),
      Replay.raw({"key": "named", "variables": ["player"], "path": output.path, "line": 3}),
    ],
  )
  equal(
    Messages.resourceCatalog(extracted.messages, English)->toml,
    {
      "messages": {"aoe": "AoE", "named": "Stack on \n\"{{player}}\""},
    },
  )
  equal(
    Messages.resourceCatalog(extracted.messages, Korean)->toml,
    {
      "messages": {"aoe": "전체 공격", "named": "\"{{player}}\" 쉐어"},
    },
  )
  partial(extracted.diagnostics, [{"key": "computed"}])
})

check("reports missing locales and rejects duplicate top-level properties", () => {
  let extracted = Inspect.extractResources(
    source("bad.ts", "export default { text: { en: 'English' } };"),
  )
  partial(extracted.messages, [{"key": "text", "translations": {"en": "English"}}])
  partial(extracted.diagnostics, [{"key": "text", "reason": "Missing ko text"}])
  Vitest.expect(() =>
    Inspect.extractResources(source("duplicate.ts", "export default { text: 1, text: 2 };"))
  )->errorMatches("Duplicate object properties")
})

check("keeps complex interpolation for review without emitting broken catalog messages", () => {
  let input = source(
    "expression.ts",
    "export default { message: { en: '${player.name}', ko: '${player.name}' } };",
  )
  let extracted = Inspect.extractResources(input)
  partial(extracted.messages, [{"key": "message", "variables": ["player.name"]}])
  equal(extracted.diagnostics->Array.length, 2)
  equal(Messages.resourceCatalog(extracted.messages, English)->toml, {"messages": Dict.make()})
})

check("accounts for dynamic fields and unresolved trigger spreads", () => {
  let inspected = inspect(
    source(
      "fight.ts",
      `const triggerSet = {
    id: 'Fight', zoneId: ZoneId.Example,
    triggers: [{ id: 'Shared', response: Responses.aoe(), netRegex: { id: ['1234', '5678'] } }, ...external],
  };`,
    ),
  )
  equal(inspected.triggers->Array.length, 2)
  let fields = at(inspected.triggers, 0).fields
  containsObject(fields, {"name": "response", "kind": "code"})
  containsObject(fields, {"name": "netRegex", "kind": "literal", "value": {"id": ["1234", "5678"]}})
  equal(at(inspected.triggers, 1).unresolved, "...external")
  containsObject(inspected.fields, {"name": "zoneId", "kind": "code"})
})

check("rejects invalid syntax and ambiguous or computed trigger sets", () => {
  Vitest.expect(() => inspect(source("broken.ts", "const t = { triggers: [")))->errorMatches(
    "expected",
  )
  Vitest.expect(() =>
    inspect(source("two.ts", "const a = {triggers: []}; const b = {triggers: []};"))
  )->errorMatches("found 2")
  Vitest.expect(() =>
    inspect(source("computed.ts", "const a = {triggers: createTriggers()};"))
  )->errorMatches("literal array")
})

check("validates the whole source without executing it or requiring its type dependencies", () => {
  let input = source(
    "in-memory.ts",
    `import type { Missing } from './not-installed';
    throw new Error('must not execute');
    const value: number = 'a semantic error is outside static inspection';
    export default { aoe: { en: 'Hit', ko: '공격' } };`,
  )
  let extracted = Inspect.extractResources(input)
  equal(Messages.resourceCatalog(extracted.messages, English)->toml, {"messages": {"aoe": "Hit"}})
  Vitest.expect(() =>
    Inspect.extractResources({...input, source: input.source ++ "\nconst broken = ;"})
  )->errorMatches("Expression expected")
})

[
  ("Responses.aoe()", "responses.aoe()"),
  ("Responses.knockback()", "responses.knockback()"),
  ("Responses.goLeftThenRight()", "responses.leftThenRight()"),
  ("Responses.goRightThenLeft()", "responses.rightThenLeft()"),
  ("Responses.tankBuster()", "responses.tankBuster()"),
  ("Responses.stackMarkerOn()", "responses.stack()"),
]->Array.forEach(((expression, expected)) =>
  check("reports the reviewed authoring path for " ++ expression, () => {
    let trigger = source(
      "responses.ts",
      `const t = { triggers: [{ id: 'response', response: ${expression} }] };`,
    )
    let result = Report.inspectEncounter(
      StaticSource.parseSource(trigger),
      source("responses.txt", ""),
    )
    let report = Report.renderReport(dict{"example": result}, [])
    let first = at(result.triggers, 0)
    partial(field(first, "response"), {"name": "response", "kind": "code"})
    mentions(first, "response", expected)
    contains(report, "Verify the imported Responses binding")
  })
)

[
  ("Responses.tankBuster('alarm')", "arguments require reviewed adaptation"),
  ("Responses.aoe(computeSeverity())", "arguments require reviewed adaptation"),
  ("Responses.unknown()", "Unsupported Responses.unknown factory"),
  ("Responses['aoe']()", "Unsupported response expression"),
  ("Responses?.aoe()", "Unsupported response expression"),
  ("(() => { throw new Error('must not execute'); })()", "Unsupported response expression"),
]->Array.forEach(((expression, expected)) =>
  check("keeps unsupported response syntax accountable: " ++ expression, () => {
    let result = inspect(
      source("unsupported.ts", `const t = { triggers: [{ response: ${expression} }] };`),
    )
    mentions(at(result.triggers, 0), "response", expected)
  })
)

check("accepts quoted TypeScript property names through the same AST path", () => {
  let result = inspect(
    source("quoted.ts", "const t = { 'triggers': [{ 'id': 'Quoted', 'type': 'Ability' }] };"),
  )
  containsObject(
    at(result.triggers, 0).fields,
    {"name": "id", "kind": "literal", "value": "Quoted"},
  )
})

check("keeps every active timeline line, including inline comments and flow syntax", () => {
  let result = Inspect.inspectTimeline(
    source(
      "fight.txt",
      "# heading\r\n\r\nhideall \"--sync--\"\r\n0 \"Hit\" # Ability disabled\r\n10 label \"loop\"\r\n20 \"Hit\" forcejump \"loop\"\r\nunknown syntax\r\n",
    ),
  )
  equal(result->Array.map(item => item.Inspect.line), [3, 4, 5, 6, 7])
  equal(at(result, 1).source, "0 \"Hit\" # Ability disabled")
  equal(
    result->Array.map(item => item.Inspect.status),
    Array.fromInitializer(~length=5, _ => Inspect.RequiresConversion),
  )
})

["alpha", "beta"]->Array.forEach(name =>
  check(
    "uses the same inspection path for " ++ name ++ " without encounter-specific switches",
    () => {
      let trigger = source(
        name ++ ".ts",
        `const t = { id: '${name}', triggers: [{ id: 'pending', condition: () => true }] };`,
      )
      let result = Report.inspectEncounter(
        StaticSource.parseSource(trigger),
        source(name ++ ".txt", "1 \"Hit\""),
      )
      let report = Report.renderReport(Dict.fromArray([(name, result)]), [])
      equal(result.triggers->Array.length, 1)
      contains(report, "condition")
      contains(report, "unavailable identity")
      contains(report, "inspection and global-text extraction only")
    },
  )
)

let checkDrafts = (title, run) =>
  Vitest.verifyAsync("draft output files " ++ title, inTemporaryDirectory(run))

checkDrafts("writes and checks drafts without a manifest", async directory => {
  let files = dict{"a.toml": "a = 1\n"}
  await Files.writeGenerated(directory, files)
  equal(await Files.writeGenerated(directory, files, ~options={check: true}), ())
  await missing(join(directory, "import.toml"))
  await failsWith(
    Files.writeGenerated(directory, dict{"missing.toml": "a = 1\n"}, ~options={check: true}),
    "missing or stale",
  )
  await missing(join(directory, "missing.toml"))
})

checkDrafts(
  "preflights existing files and permits explicit replacement without ownership bookkeeping",
  async directory => {
    let a = Files.containedPath(directory, "a.toml")
    let b = Files.containedPath(directory, "b.toml")
    await Files.writeGenerated(directory, dict{"a.toml": "a = 1\n", "b.toml": "b = 1\n"})
    await write(b, "manual edit")
    await failsWith(
      Files.writeGenerated(directory, dict{"new.toml": "new = 1\n", "b.toml": "b = 2\n"}),
      "--force",
    )
    equal(await read(a), "a = 1\n")
    equal(await read(b), "manual edit")
    await missing(join(directory, "new.toml"))
    await Files.writeGenerated(directory, dict{"b.toml": "b = 2\n"}, ~options={force: true})
    equal(await read(b), "b = 2\n")
    await failsWith(
      Files.writeGenerated(
        directory,
        dict{"b.toml": "b = 3\n"},
        ~options={check: true, force: true},
      ),
      "missing or stale",
    )
    equal(await read(b), "b = 2\n")
  },
)

@module("node:path") external resolve: (string, string) => string = "resolve"
Vitest.verify(
  "draft output files allows dot-prefixed names while rejecting paths outside the selected directory",
  () => {
    let directory = "D:/import"
    ["../private.txt", ".", "..", "../import-other/private.txt"]->Array.forEach(path =>
      Vitest.expect(() => Files.containedPath(directory, path))->errorMatches("must stay within")
    )
    equal(Files.containedPath(directory, "..notes.txt"), resolve(directory, "..notes.txt"))
  },
)
