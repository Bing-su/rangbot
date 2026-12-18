import process from "node:process";

import { defineConfig } from "@playwright/test";

import { appUrl, sourceUrl } from "./scripts/BrowserServers.res.js";

if (
  process.env.PWTEST_WATCH ||
  process.argv.some((arg) => /^--ui(?:-host|-port)?(?:=|$)/u.test(arg))
) {
  // Workers reload the configuration without the runner's CLI options.
  process.env.RANGBOT_PLAYWRIGHT_SOURCE = "1";
}
const useSource = process.env.RANGBOT_PLAYWRIGHT_SOURCE === "1";
const sourceServer = {
  command: "bun x vp dev --host 127.0.0.1 --port 4173 --strictPort",
  url: sourceUrl,
};
const appServer = {
  command:
    "bun x vp build --outDir .cache/playwright-dist && bun x vp preview --outDir .cache/playwright-dist --host 127.0.0.1 --port 4193 --strictPort",
  url: appUrl,
};

export default defineConfig({
  testDir: "./tests/rescript/browser/specs",
  testMatch: "**/*_spec.res.js",
  use: {
    baseURL: useSource ? sourceUrl : appUrl,
    browserName: "chromium",
    trace: "retain-on-failure",
  },
  webServer: useSource ? [sourceServer] : [sourceServer, appServer],
});
