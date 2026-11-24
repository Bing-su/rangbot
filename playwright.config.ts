import { defineConfig } from "@playwright/test";

import { appUrl, sourceUrl } from "./tests/browser/servers";

const uiOptions = new Set(["--ui", "--ui-host", "--ui-port"]);
if (
  (process.env.PWTEST_WATCH ?? "") !== "" ||
  process.argv.some((arg) => uiOptions.has(arg.split("=")[0] ?? ""))
) {
  // Test workers reload this config without the runner's CLI options.
  process.env.RANGBOT_PLAYWRIGHT_SOURCE = "1";
}
const useSource = process.env.RANGBOT_PLAYWRIGHT_SOURCE === "1";
const sourceServer = {
  command: "bun run dev --host 127.0.0.1 --port 4173 --strictPort",
  url: sourceUrl,
};
const appServer = {
  command:
    "bun run build --outDir .cache/playwright-dist && bun x vp preview --outDir .cache/playwright-dist --host 127.0.0.1 --port 4193 --strictPort",
  url: appUrl,
};

export default defineConfig({
  testDir: "./tests/browser",
  use: {
    baseURL: useSource ? sourceUrl : appUrl,
    browserName: "chromium",
    trace: "retain-on-failure",
  },
  webServer: useSource ? [sourceServer] : [sourceServer, appServer],
});
