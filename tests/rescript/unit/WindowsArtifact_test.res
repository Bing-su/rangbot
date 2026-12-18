open WindowsArtifact
@module("node:os") external temp: unit => string = "tmpdir"
@module("vite-plus/test") external afterEach: (unit => unit) => unit = "afterEach"
@send external throws: (Vitest.matcher, string) => unit = "toThrow"

let roots = []
afterEach(() => {
  roots->Array.forEach(cleanup)
  roots->Array.splice(~start=0, ~remove=roots->Array.length, ~insert=[])->ignore
})

let identity: identity = {revision: "a"->String.repeat(40)}
let fixture = () => {
  let directory = stagingPath(join(temp(), "rangbot-package-"))
  roots->Array.push(directory)->ignore
  mkdir(join(directory, "web"))
  write(join(directory, "web/index.html"), "abc")
  write(join(directory, "Rangbot.ActPlugin.dll"), "")
  let manifest: manifest = {
    revision: identity.revision,
    actReferenceVersion: "3.8.4.287",
    files: [
      {
        path: "Rangbot.ActPlugin.dll",
        sha256: "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
      },
      {
        path: "web/index.html",
        sha256: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
      },
    ],
  }
  write(join(directory, "manifest.json"), pretty(manifest))
  directory
}

Vitest.verify("packaging reads only the built payload in stable order", () => {
  let files = PackageWindows.checkedEntries(fixture(), identity)
  Vitest.expect(files->Array.map(((name, _)) => name))->Vitest.equal([
    "Rangbot.ActPlugin.dll",
    "web/index.html",
    "manifest.json",
  ])
})

Vitest.verify("packaging rejects added, changed and missing files", () => {
  let directory = fixture()
  let check = () => PackageWindows.checkedEntries(directory, identity)
  let extra = join(directory, "web/stale.js")
  write(extra, "stale")
  Vitest.expect(check)->throws("changed since the build")
  remove(extra, {"recursive": true})
  let page = join(directory, "web/index.html")
  write(page, "changed")
  Vitest.expect(check)->throws("changed since the build")
  remove(page, {"recursive": true})
  Vitest.expect(check)->throws("incomplete")
})

Vitest.verify("a development build cannot be packaged as a release or a different commit", () => {
  let directory = fixture()
  Vitest.expect(() =>
    PackageWindows.checkedEntries(directory, {...identity, version: "2026.12.17"})
  )->throws("another revision or release")
  Vitest.expect(() =>
    PackageWindows.checkedEntries(directory, {revision: "b"->String.repeat(40)})
  )->throws("another revision or release")
})

Vitest.verify(
  "release versions preserve hotfix numbers and reject invalid dates and revisions",
  () => {
    Vitest.expect(readRelease("v2026.12.17.2"))->Vitest.equal("2026.12.17.2")
    Vitest.expect(() => readRelease("v2026.02.29"))->throws("Invalid release date")
    Vitest.expect(() => readRelease("v2026.12.17.65536"))->throws("Windows file version limit")
  },
)
