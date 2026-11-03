import { logInput as input } from "$src/engine/log/log-input";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

it.each([
  "42|2026-11-03T12:00:00+09:00|10000001|Player|0123456789abcdef",
  "[12:00:00.000] StatusList3 2A:10000001:Player",
])("represents an empty status list as an empty array: %s", (line) => {
  expect(input.read(line).parsed).toMatchObject({
    event: { kind: "StatusList3", statusWords: [] },
    kind: "event",
  });
});

it.each([
  "42|2026-11-03T12:00:00+09:00|10000001|Player|30499|C1700000|10015678||0123456789abcdef",
  "[12:00:00.000] StatusList3 2A:10000001:Player:30499:C1700000:10015678:",
])("retains signed duration bits and a trailing empty word: %s", (line) => {
  const result = input.read(line).parsed;
  if (result.kind !== "event" || result.event.kind !== "StatusList3") {
    throw new Error("Missing status list observation");
  }
  expect(result.event.statusWords).toEqual(["30499", "C1700000", "10015678", ""]);
  expect(Object.isFrozen(result.event.statusWords)).toBe(true);
});
