import { expect, it, vi } from "vite-plus/test";

import { world } from "./world";

vi.setConfig({ testTimeout: 5000 });

it("compares canonical identities without requiring a job or position observation", () => {
  const current = world.queries(world.empty, 0);
  const actor = current.actor("ab");
  expect(actor.id).toBe("000000AB");
  expect(actor.matches("000000aB")).toBe(true);
  expect(actor.matches("ac")).toBe(false);
  expect(actor.job().kind).toBe("unobserved");
});

it.each([undefined, "", "00000000", "E0000000"])(
  "keeps unavailable identity %s distinct from another unavailable identity",
  (id) => {
    const current = world.queries(world.empty, 0);
    expect(current.actor(id).id).toBeUndefined();
    expect(current.actor(id).matches(id)).toBe(false);
    expect(current.player.matches(id)).toBe(false);
    expect(current.actor("AB").matches(id)).toBe(false);
  },
);

it("binds player comparison to the callback snapshot", () => {
  const before = world.queries(world.empty, 0);
  const observed = world.observePlayer(world.empty, "ab", { elapsedMs: 1, sequence: 1 });
  const after = world.queries(observed, 1);
  expect(before.player.matches("ab")).toBe(false);
  expect(after.player.matches("ab")).toBe(true);
  const changed = world.queries(
    world.observePlayer(observed, "ac", { elapsedMs: 2, sequence: 2 }),
    2,
  );
  expect(changed.player.matches("ab")).toBe(false);
  expect(after.player.matches("ab")).toBe(true);
});
