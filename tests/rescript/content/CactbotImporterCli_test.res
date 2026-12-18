open ImporterTestIo

type execFile
type execution = {stdout: string, stderr: string}
@module("node:child_process") external execFile: execFile = "execFile"
@module("node:util")
external promisify: execFile => (
  string,
  array<string>,
  option<{"env": dict<string>}>,
) => promise<execution> = "promisify"
@module("node:fs/promises") external entries: string => promise<array<string>> = "readdir"
@module("node:path") external delimiter: string = "delimiter"
@val @scope("process") external environment: dict<string> = "env"

let command = ["run", "import:cactbot"]
let exec = promisify(execFile)
let run = (arguments, ~options=?, ()) => exec("bun", arguments, options)
let runImporter = arguments => run(command->Array.concat(arguments), ())
let check = (title, run) => Vitest.testAsync(title, {timeout: 10000}, inTemporaryDirectory(run))

// An ordinary source export requires neither Git nor a selection file.
check("extracts all shared messages from an ordinary source directory", async directory => {
  let source = join(directory, "outputs.ts")
  let output = join(directory, "output")
  let arguments = ["resources", "--source", directory, "--outputs", "outputs.ts", "--out", output]
  await write(
    source,
    "export default { aoe: { en: \"AoE\", ko: \"전체 공격\" }, move: { en: \"Move\" }, dynamic: mustNotExecute() };",
  )
  await runImporter(arguments)->Promise.thenResolve(ignore)
  equal(toml(await read(join(output, "en.toml"))), {"messages": {"aoe": "AoE", "move": "Move"}})
  partial(
    toml(await read(join(output, "messages.toml"))),
    {"diagnostics": [{"key": "move"}, {"key": "dynamic"}]},
  )
  await write(source, "export default { aoe: { en: \"Updated\", ko: \"갱신\" } };")
  await runImporter(arguments->Array.concat(["--check"]))
  ->Vitest.expect
  ->rejected
  ->fails("missing or stale")
  await runImporter(arguments->Array.concat(["--force"]))->Promise.thenResolve(ignore)
  equal(toml(await read(join(output, "en.toml"))), {"messages": {"aoe": "Updated"}})
})

check(
  "uses encounter paths and infers explicit lifecycle without reading shared resources",
  async directory => {
    let output = join(directory, "output")
    let arguments = ["--source", directory, "--encounter", "fight.ts", "--out", output]
    await write(
      join(directory, "fight.ts"),
      "const t = { id: 'ExampleFight', triggers: [{ id: 'Warning', outputStrings: { text: { en: '${dir}', ko: '${dir} 방향' } } }] };",
    )
    await write(
      join(directory, "fight.txt"),
      `hideall "--Reset--"
hideall "--sync--"
0 "--Reset--" ActorControl { command: "4000000F" } window 0,100000 jump 0
0 "--sync--" InCombat { inGameCombat: "1" } window 0,1
2 "Hit"
`,
    )
    await runImporter(["timeline"]->Array.concat(arguments))->Promise.thenResolve(ignore)
    equal(
      (await entries(output))->Set.fromArray,
      Set.fromArray(["conversion.toml", "en.toml", "ko.toml", "messages.toml", "timeline.kdl"]),
    )
    let kdl = await read(join(output, "timeline.kdl"))
    contains(kdl, "timeline 2 \"ExampleFight\" {")
    contains(kdl, "wipe \"ActorControl\"")
    partial(
      toml(await read(join(output, "messages.toml"))),
      {"messages": [{"key": "Warning.text", "variables": ["dir"]}]},
    )
    let invalidPath = join(directory, "fight.ts")
    let path = environment->Dict.get("PATH")->Option.getOr("")
    let env = environment->Dict.toArray->Dict.fromArray
    env->Dict.set("PATH", [invalidPath, path, invalidPath]->Array.join(delimiter))
    await run(
      ["--bun"]->Array.concat(command)->Array.concat(["inspect"])->Array.concat(arguments),
      ~options={"env": env},
      (),
    )->Promise.thenResolve(ignore)
    contains(await read(join(output, "report.md")), "## fight")
  },
)

check(
  "saves diagnostics for unsupported flow without generating a playable partial timeline",
  async directory => {
    let output = join(directory, "output")
    let arguments = ["timeline", "--source", directory, "--encounter", "fight", "--out", output]
    await write(join(directory, "fight.ts"), "const t = { triggers: [] };")
    await write(
      join(directory, "fight.txt"),
      "hideall \"Start\"\n0 \"Start\" Ability { id: \"START\" } window 0,1\n2 \"Hit\"\n",
    )
    await runImporter(arguments)->Vitest.expect->rejected->fails("manual authoring")
    equal(
      (await entries(output))->Set.fromArray,
      Set.fromArray(["conversion.toml", "messages.toml"]),
    )
    let report = await read(join(output, "conversion.toml"))
    contains(report, "--start")
    partial(
      toml(report),
      {
        "diagnostics": [{"path": "fight.txt", "line": 1}],
        "events": [{"id": "start-0"}, {"id": "hit-20"}],
      },
    )
    await runImporter(
      arguments->Array.concat(["--title", "Authored title", "--start", "start-0", "--force"]),
    )->Promise.thenResolve(ignore)
    contains(await read(join(output, "timeline.kdl")), "timeline 2 \"Authored title\" {")
  },
)

check("inspects trigger-only content without inventing a sibling timeline", async directory => {
  let output = join(directory, "output")
  await write(join(directory, "hunt.ts"), "const t = { triggers: [] };")
  let arguments = encounter => [
    "inspect",
    "--source",
    directory,
    "--encounter",
    encounter,
    "--out",
    output,
  ]
  await runImporter(arguments("hunt"))->Promise.thenResolve(ignore)
  partial(toml(await read(join(output, "inventory.toml"))), {"timelineAvailable": false})
  await runImporter(arguments("../outside"))->Vitest.expect->rejected->fails("must stay within")
})
