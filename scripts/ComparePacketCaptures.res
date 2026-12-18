open ZodSchema
module Packets = PacketEvidence

type token = {kind: string, name?: string}
type args = {positionals: array<string>, tokens: array<token>}
type url
type spawnOptions = {input: string, stdio: array<string>}
type spawnResult = {status: Null.t<int>, error?: unknown}
type cause = {cause: option<unknown>}

@module("node:util") external parseArgs: 'settings => args = "parseArgs"
@module("node:fs/promises") external read: ('path, @as("utf8") _) => promise<string> = "readFile"
@module("node:url") external fileURLToPath: url => string = "fileURLToPath"
@module("node:child_process")
external spawn: (string, array<string>, spawnOptions) => spawnResult = "spawnSync"
@module("smol-toml") external toml: string => unknown = "parse"
@val @scope(("process", "stdout")) external stdout: string => unit = "write"
@val @scope("JSON") external json: (unknown, Null.t<unit>, @as(2) _) => string = "stringify"
@val external main: bool = "import.meta.main"
@val external moduleUrl: string = "import.meta.url"
@val external number: string => int = "Number"
@new external url: (string, string) => url = "URL"
@new external replayError: (string, cause) => JsError.t = "Error"
external raw: 'value => unknown = "%identity"

let unsignedDecimal = text()->matchText(/^[0-9]+$/u)->transform(number)
let selectedOpcode = unsignedDecimal->pipe(OpcodeProfile.opcode)
let selectedSlots = unsignedDecimal->pipe(variant(PacketInspection.slotSchema))
external sizeSlots: int => PacketInspection.selection = "%identity"

let profilePath = url("../dotnet/Rangbot.Host/Ffxiv/Packets/ffxiv-opcodes.toml", moduleUrl)
let runReplay = async paths => {
  switch paths {
  | [capture, locale] =>
    let project = fileURLToPath(url("packet-replay/PacketReplay.csproj", moduleUrl))
    let result = spawn(
      "dotnet",
      ["run", "--project", project, "--verbosity", "quiet", "--", locale],
      {
        input: await read(capture),
        stdio: ["pipe", "inherit", "inherit"],
      },
    )
    if result.status != Null.make(0) {
      JsError.throw(replayError("Packet decoder replay failed.", {cause: result.error}))
    }
  | _ => JsError.throwWithMessage("Usage: bun run captures --replay <capture.json> <game-locale>")
  }
}

let runCoverage = async paths => {
  if paths->Array.length == 0 {
    JsError.throwWithMessage("Usage: bun run captures --coverage <capture.json> [...]")
  }
  let profile = toml(await read(profilePath))
  let captures = await paths->Array.map(read)->Promise.all
  raw(Packets.coverage(profile, captures))
}

let runInspect = async (mode, paths) => {
  switch (mode, paths) {
  | ("ability-extra-aoe", [opcode, slots, path]) =>
    let text = await read(path)
    raw(
      PacketInspection.inspectAbilityExtraAoe(
        text,
        parse(selectedOpcode, opcode),
        sizeSlots(parse(selectedSlots, slots)),
      ),
    )
  | ("ability-extra-aoe", _) =>
    JsError.throwWithMessage(
      "Usage: bun run captures --ability-extra-aoe <decimal-opcode> <8|16|24|32> <capture.json>",
    )
  | ("map-effect-single" | "actor-cast", [opcode, path]) =>
    let text = await read(path)
    let opcode = parse(selectedOpcode, opcode)
    mode == "actor-cast"
      ? raw(PacketInspection.inspectActorCast(text, opcode))
      : raw(PacketInspection.inspectSingleMapEffect(text, opcode))
  | ("map-effect-single" | "actor-cast", _) =>
    JsError.throwWithMessage(
      "Usage: bun run captures --" ++ mode ++ " <decimal-opcode> <capture.json>",
    )
  | _ =>
    if paths->Array.length < 3 {
      JsError.throwWithMessage(
        "Usage: bun run captures <baseline.json> <action1.json> <action2.json> [...]",
      )
    }
    let captures = await paths->Array.map(read)->Promise.all
    let baseline = captures->Array.get(0)->Option.getOrThrow
    raw(Packets.compareCaptures(baseline, captures->Array.slice(~start=1)))
  }
}

let run = async () => {
  let flag = {"type": "boolean"}
  let {positionals, tokens} = parseArgs({
    "allowPositionals": true,
    "options": {
      "replay": flag,
      "coverage": flag,
      "ability-extra-aoe": flag,
      "map-effect-single": flag,
      "actor-cast": flag,
    },
    "tokens": true,
  })
  let modes = tokens->Array.filter(token => token.kind == "option")
  if modes->Array.length > 1 {
    JsError.throwWithMessage("Specify at most one capture mode option.")
  }
  let mode = modes->Array.get(0)->Option.flatMap(token => token.name)->Option.getOr("")

  // Replay streams the external ACT protocol; the other modes return one JSON document.
  if mode == "replay" {
    await runReplay(positionals)
  } else {
    let report =
      mode == "coverage" ? await runCoverage(positionals) : await runInspect(mode, positionals)
    stdout(json(report, Null.null) ++ "\n")
  }
}

if main {
  await run()
}
