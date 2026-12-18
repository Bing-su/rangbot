type config
@module("@playwright/test") external defineConfig: 'settings => config = "defineConfig"
@val @scope("process") external env: dict<string> = "env"
@val @scope("process") external argv: array<string> = "argv"
let uiOptions = Set.fromArray(["--ui", "--ui-host", "--ui-port"])
let interactive =
  env->Dict.get("PWTEST_WATCH")->Option.getOr("") != "" ||
    argv->Array.some(arg =>
      arg
      ->String.split("=")
      ->Array.get(0)
      ->Option.mapOr(false, option => uiOptions->Set.has(option))
    )

if interactive {
  // Workers reload the configuration without the runner's CLI options.
  env->Dict.set("RANGBOT_PLAYWRIGHT_SOURCE", "1")
}
let useSource = env->Dict.get("RANGBOT_PLAYWRIGHT_SOURCE") == Some("1")
let sourceServer = {
  "command": "bun run dev --host 127.0.0.1 --port 4173 --strictPort",
  "url": BrowserServers.sourceUrl,
}
let appServer = {
  "command": "bun run build --outDir .cache/playwright-dist && bun x vp preview --outDir .cache/playwright-dist --host 127.0.0.1 --port 4193 --strictPort",
  "url": BrowserServers.appUrl,
}
let config = defineConfig({
  "testDir": "./tests/rescript/browser/specs",
  "testMatch": "**/*_spec.res.js",
  "use": {
    "baseURL": useSource ? BrowserServers.sourceUrl : BrowserServers.appUrl,
    "browserName": "chromium",
    "trace": "retain-on-failure",
  },
  "webServer": useSource ? [sourceServer] : [sourceServer, appServer],
})
