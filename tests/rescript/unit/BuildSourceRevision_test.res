module Revision = BuildRevision

type server
type socket
type mock
type transform = {code: string}
@module("node:fs") external mkdir: string => unit = "mkdirSync"
@module("node:fs") external temporaryDirectory: string => string = "mkdtempSync"
@module("node:fs")
external unlink: (string, ~flags: {"recursive": bool, "force": bool}=?) => unit = "rmSync"
@module("node:fs") external write: (string, string) => unit = "writeFileSync"
@module("node:os") external temp: unit => string = "tmpdir"
@module("node:path") external join: (string, string) => string = "join"
@module("vite-plus") external createServer: 'config => promise<server> = "createServer"
@get external socket: server => socket = "ws"
@send external transform: (server, string) => promise<Null.t<transform>> = "transformRequest"
@send external close: server => promise<unit> = "close"
@module("vite-plus/test") @scope("vi") external spy: (socket, string) => mock = "spyOn"
@module("vite-plus/test") @scope("expect")
external poll: (unit => 'value) => Vitest.matcher = "poll"
@send external calledWith: (Vitest.matcher, 'value) => promise<unit> = "toHaveBeenCalledWith"
@module("vite-plus/test") external afterEach: (unit => unit) => unit = "afterEach"

let equal = LogTest.equal
let different = EncounterTimelineScenario.different
let roots = []
let fixture = () => {
  let root = temporaryDirectory(join(temp(), "rangbot-revision-"))
  roots->Array.push(root)->ignore
  mkdir(join(root, "src"))
  mkdir(join(root, "scripts"))
  Revision.rootInputs->Array.forEach(name =>
    write(join(root, name), name->String.endsWith(".json") ? "{}" : "fixture")
  )
  write(join(root, "src/Main.res"), "let value = 1")
  write(join(root, "src/Main.res.js"), "export const value = 1;")
  root
}
afterEach(() => {
  roots->Array.forEach(root => unlink(root, ~flags={"recursive": true, "force": true}))
  roots->Array.splice(~start=0, ~remove=roots->Array.length, ~insert=[])
})

Vitest.verify(
  "identifies source contents independently of checkout location and Git metadata",
  () => {
    let first = fixture()
    let second = fixture()
    equal(/^source-sha256:[0-9a-f]{64}$/->RegExp.test(Revision.sourceRevision(first)), true)
    equal(Revision.sourceRevision(first), Revision.sourceRevision(second))
    mkdir(join(second, ".git"))
    write(join(second, ".git/HEAD"), "different commit")
    equal(Revision.sourceRevision(first), Revision.sourceRevision(second))
  },
)

[
  "src/Main.res",
  "rescript.json",
  "bun.lock",
  "vite.config.mjs",
  "scripts/BuildRevision.res",
  "scripts/ViteConfig.res",
]->Array.forEach(name =>
  Vitest.verify("distinguishes uncommitted changes to " ++ name, () => {
    let root = fixture()
    let before = Revision.sourceRevision(root)
    write(join(root, name), "changed")
    different(Revision.sourceRevision(root), before)
  })
)

Vitest.verify("fingerprints ReScript sources independently of generated modules", () => {
  let root = fixture()
  let before = Revision.sourceRevision(root)
  write(join(root, "src/Example.res"), "let example = 1")
  let compiled = Revision.sourceRevision(root)
  different(compiled, before)
  write(join(root, "src/Example.res.js"), "generated")
  equal(Revision.sourceRevision(root), compiled)
})

Vitest.verify(
  "includes newly added source and public assets but excludes tests and snapshots",
  () => {
    let root = fixture()
    let original = Revision.sourceRevision(root)
    write(join(root, "src/Example_test.res"), "native test")
    write(join(root, "src/Example_test.resi"), "native test interface")
    mkdir(join(root, "src/__snapshots__"))
    write(join(root, "src/__snapshots__/example.snap"), "snapshot")
    equal(Revision.sourceRevision(root), original)
    write(join(root, "src/New.res"), "new module")
    different(Revision.sourceRevision(root), original)
    unlink(join(root, "src/New.res"))
    equal(Revision.sourceRevision(root), original)
    mkdir(join(root, "public"))
    write(join(root, "public/icon.svg"), "icon")
    different(Revision.sourceRevision(root), original)
  },
)

Vitest.verifyAsync(
  "reloads the dev session and regenerates its identity after a source edit",
  async () => {
    let root = fixture()
    let server = await createServer({
      "root": root,
      "configFile": false,
      "server": {"middlewareMode": true},
      "plugins": [Revision.buildRevisionPlugin(root)],
    })
    try {
      let send = spy(socket(server), "send")
      let before = await transform(server, "virtual:rangbot-build")
      await transform(server, "/src/Main.res.js")->Promise.thenResolve(ignore)
      write(join(root, "src/Main.res"), "let value = 2")
      await poll(() => send)->calledWith({"type": "full-reload"})
      let after = await transform(server, "virtual:rangbot-build")
      different(
        after->Null.toOption->Option.map(result => result.code),
        before->Null.toOption->Option.map(result => result.code),
      )
      equal(
        after
        ->Null.toOption
        ->Option.mapOr(false, result =>
          result.code->String.includes(Revision.sourceRevision(root))
        ),
        true,
      )
      await close(server)
    } catch {
    | error =>
      await close(server)
      throw(error)
    }
  },
)
