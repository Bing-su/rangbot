@module("node:fs/promises") external temporaryDirectory: string => promise<string> = "mkdtemp"
@module("node:fs/promises") external read: (string, @as("utf8") _) => promise<string> = "readFile"
@module("node:fs/promises") external remove: (string, {"recursive": bool}) => promise<unit> = "rm"
@module("node:fs/promises") external write: (string, string) => promise<unit> = "writeFile"
@module("node:os") external temp: unit => string = "tmpdir"
@module("node:path") external join: (string, string) => string = "join"
@module("smol-toml") external toml: string => unknown = "parse"
@get external rejected: Vitest.matcher => Vitest.matcher = "rejects"
@send external fails: (Vitest.matcher, string) => promise<unit> = "toThrow"
@send external rejectsWith: (Vitest.matcher, 'value) => promise<unit> = "toMatchObject"

let equal = LogTest.equal
let partial = EncounterScenario.partial
let contains = (text, content) => equal(text->String.includes(content), true)
let failsWith = (operation, message) => operation->Vitest.expect->rejected->fails(message)
let missing = path => read(path)->Vitest.expect->rejected->rejectsWith({"code": "ENOENT"})

let inTemporaryDirectory = check =>
  async () => {
    let directory = await temporaryDirectory(join(temp(), "rangbot-cactbot-"))
    try {
      await check(directory)
      await remove(directory, {"recursive": true})
    } catch {
    | error =>
      await remove(directory, {"recursive": true})
      throw(error)
    }
  }
