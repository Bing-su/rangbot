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
let paths = [
  "LICENSE.md",
  "Rangbot.ActPlugin.dll",
  "licenses/third-party-attributions.md",
  "licenses/webview2-LICENSE.txt",
  "licenses/webview2-NOTICE.txt",
  "runtimes/win-arm64/native/WebView2Loader.dll",
  "runtimes/win-x64/native/WebView2Loader.dll",
  "runtimes/win-x86/native/WebView2Loader.dll",
  "web/index.html",
]
let fixture = (~paths=paths, ()) => {
  let directory = stagingPath(join(temp(), "rangbot-package-"))
  roots->Array.push(directory)->ignore
  paths->Array.forEach(path => {
    let file = join(directory, path)
    mkdir(dirname(file), ~options={"recursive": true})
    write(file, "abc")
  })
  let manifest: manifest = {
    revision: identity.revision,
    actReferenceVersion: "3.8.4.287",
    files: paths->Array.map(path => {
      path,
      sha256: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
    }),
  }
  write(join(directory, "manifest.json"), pretty(manifest))
  directory
}

Vitest.verify("packaging reads only the built payload in stable order", () => {
  let files = PackageWindows.checkedEntries(fixture(), identity)
  Vitest.expect(files->Array.map(((name, _)) => name))->Vitest.equal(
    paths->Array.concat(["manifest.json"]),
  )
})

Vitest.verify("rejects a matching manifest that omits a required loader or notice", () => {
  [
    "runtimes/win-x64/native/WebView2Loader.dll",
    "licenses/webview2-NOTICE.txt",
  ]->Array.forEach(missing => {
    let directory = fixture(~paths=paths->Array.filter(path => path != missing), ())
    Vitest.expect(() => PackageWindows.checkedEntries(directory, identity))->throws(missing)
  })
})

Vitest.verify("rejects empty plugin files and paths that collide on Windows", () => {
  let files = Map.fromArray(paths->Array.map(path => (path, toBytes("abc"))))
  files->Map.set("Rangbot.ActPlugin.dll", toBytes(""))
  Vitest.expect(() => requirePayload(files))->throws("empty Rangbot.ActPlugin.dll")
  files->Map.set("Rangbot.ActPlugin.dll", toBytes("abc"))
  files->Map.set("web/INDEX.html", toBytes("abc"))
  Vitest.expect(() => requirePayload(files))->throws("Conflicting Windows paths")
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
