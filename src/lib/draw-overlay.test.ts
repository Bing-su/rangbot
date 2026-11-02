// Exercise the fixed overlay dimensions with a crowded timeline.
import { expect, it } from "vitest";

import drawOverlay from "./draw-overlay";

it("keeps four current text alerts visible when future timeline rows fill the canvas", async () => {
  const labels: string[] = [],
    context = {
      clearRect: () => {},
      fillRect: () => {},
      fillText: (text: string) => labels.push(text),
      measureText: (text: string) => ({ width: text.length * 8 }),
      scale: () => {},
    },
    canvas = { getContext: () => context, height: 0, width: 0 },
    alerts = ["Alert A", "Alert B", "Alert C", "Alert D"];
  // The renderer only needs these canvas operations for text-only alerts.
  // oxlint-disable-next-line typescript/no-unsafe-type-assertion
  await drawOverlay(canvas as unknown as HTMLCanvasElement, {
    alerts: alerts.map((text) => ({ instruction: undefined, text })),
    northLabel: "N",
    overflowLabel: (count) => `+${count} more`,
    scale: 100,
    style: "dark",
    timeline: Array.from({ length: 12 }, () => ({
      label: "Future",
      remaining: "10",
      remainingMs: 10_000,
    })),
    timelineDensity: "comfortable",
  });
  for (const alert of alerts) {
    expect(labels).toContain(alert);
  }
  expect(labels.filter((label) => label === "Future").length).toBeGreaterThan(0);
  expect(labels.filter((label) => label === "Future").length).toBeLessThan(12);
  expect(labels.some((label) => label.includes("more"))).toBe(false);
});
