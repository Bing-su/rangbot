import { combatInput } from "$project/tests/helpers/combat-input";
import { encounterDriver } from "$project/tests/helpers/encounter-driver";
import { registry } from "$src/content/registry";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const entry = registry.find(({ id }) => id === "dt-deep-dungeon-pilgrims-traverse-61-70");
if (entry === undefined) {
  throw new Error("Missing Pilgrim's Traverse Stones 61–70");
}
const registration = entry;
const boss = { id: "40000001", name: "면죄된 열의" };
const swipe = (angle: number) => "263 107:40000002:A9AD:0:0:0:" + angle.toFixed(4);

it.each([
  [Math.PI, "swipeRewind", { first: "front", fourth: "left" }],
  [0, "swipeRepeat", { first: "front", fourth: "left", fifth: "right", eighth: "back" }],
])(
  "distinguishes rewind and repeat when the last telegraph is %s",
  (heading, messageKey, values) => {
    const run = encounterDriver(registration, "forgiven-zeal", "ko");
    run.next(combatInput.zone(1, 0, "507"));
    const headings = [Math.PI, 0, Math.PI / 2, -Math.PI / 2, Math.PI / 2, Math.PI, -Math.PI / 2];
    expect(
      headings.flatMap((angle, index) => run.log((index + 1) * 100, swipe(angle)).alerts),
    ).toEqual([]);
    expect(run.log(800, swipe(heading)).alerts).toMatchObject([
      { messageKey, values, dueMs: 800, durationMs: 18000 },
    ]);

    run.log(1000, combatInput.action("A9A9", boss));
    const next = headings.flatMap(
      (angle, index) => run.log(1200 + index * 100, swipe(angle)).alerts,
    );
    expect(next).toEqual([]);
    expect(run.log(1900, swipe(heading)).alerts).toMatchObject([
      { messageKey, values, dueMs: 1900 },
    ]);
  },
);
