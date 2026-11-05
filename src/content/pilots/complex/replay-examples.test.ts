import { helloWorld } from "$project/tests/reference/hello-world";
import { mechanicPilot as pilot } from "$project/tests/reference/mechanic-pilot";
import { examples } from "$project/tests/reference/replay-examples";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

it.each(examples)("replays the short author example: $name", ({ input, expected }) => {
  const module = helloWorld.create({ language: "en", playerId: "P1" }),
    frames = pilot.run(module, input);
  expect(frames.at(-1)?.alerts).toEqual({ [expected.id]: expected });
  expect(frames.flatMap((frame) => frame.trace).filter((entry) => entry.stage === "error")).toEqual(
    [],
  );
  expect(pilot.run(module, input)).toEqual(frames);
});

it("cancels a short example's pending decision on reset", () => {
  const module = helloWorld.create({ language: "en", playerId: "P1" }),
    [, example] = examples,
    frames = pilot.run(module, [
      ...example.input.slice(0, -1),
      { atMs: 100, event: { kind: "reset" } },
      { atMs: 500, event: { kind: "tick" } },
    ]);
  expect(frames.at(-1)?.alerts).toEqual({});
  expect(frames.at(-1)?.tasks).toEqual([]);
});
