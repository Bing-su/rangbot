import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";

import { recordingSchema } from "$src/engine/timeline/timeline-recording";
import { expect, test } from "@playwright/test";
import { z } from "zod";

for (const width of [320, 1024]) {
  test(`inspects declarations and bounded replay at ${width}px`, async ({ page }) => {
    const sample = z
      .object({ recording: recordingSchema })
      .parse(JSON.parse(await readFile("tests/fixtures/fflogs/r12s-p2-observations.json", "utf8")));
    const recording = {
      ...sample.recording,
      observations: [
        // The cast-only projection omits the packet that opens P2.
        {
          at_ms: 0,
          type: "ActorControl",
          fields: { command: "80000027", data0: "15", data1: "02", data2: "330A" },
        },
        ...sample.recording.observations,
      ],
    };
    const errors: string[] = [];
    page.on("pageerror", (error) => errors.push(error.message));
    await page.setViewportSize({ width, height: 800 });
    await test.step("Inspect the source declarations", async () => {
      await page.goto("/", { waitUntil: "domcontentloaded" });
      await page.getByRole("tab", { name: "Diagnostics", exact: true }).click();
      if (!(await page.getByRole("tab", { name: "Timeline authoring", exact: true }).isVisible())) {
        await page.getByRole("tab", { name: "Developer tools", exact: true }).click();
      }
      await page.getByRole("tab", { name: "Timeline authoring", exact: true }).click();
      await page.getByRole("button", { name: "Inspect R12S example" }).click();
      await expect(
        page.getByRole("region", { name: "Timeline declarations" }).getByRole("row"),
      ).toHaveCount(340);
      await page.getByLabel("Find event or mechanic").fill("reenactment-1");
      await expect(page.getByRole("region", { name: "Timeline declarations" })).toContainText(
        "Reenactment 1",
      );
    });
    await page.getByLabel("Normalized recording JSON").setInputFiles({
      name: "wrong-projection.json",
      mimeType: "application/json",
      buffer: Buffer.from(
        JSON.stringify({
          version: 1,
          timeline_sha256: "0".repeat(64),
          recording,
        }),
      ),
    });
    await expect(page.getByRole("alert")).toContainText("different timeline");
    const hash = createHash("sha256")
      .update(await readFile("src/content/encounters/07-dt/raids/r12s/timeline.kdl"))
      .digest("hex");
    await page.getByLabel("Normalized recording JSON").setInputFiles({
      name: "observations.json",
      mimeType: "application/json",
      buffer: Buffer.from(
        JSON.stringify(
          width === 320 ? { version: 1, timeline_sha256: hash, recording } : recording,
        ),
      ),
    });
    await page.getByLabel("Observation cutoff (ms)").fill("30000");
    await page.getByLabel("Observation cutoff (ms)").press("Tab");
    await expect(page.getByText("Phase at cutoff", { exact: false })).toContainText("p2/main");
    expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(width);
    expect(errors).toEqual([]);
  });
}
