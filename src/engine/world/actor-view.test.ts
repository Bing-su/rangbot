import { logInput } from "$src/engine/log/log-input";
import { expect, it, vi } from "vite-plus/test";

import { world } from "./world";

vi.setConfig({ testTimeout: 5000 });

const input = (change: string) => {
  const parsed = logInput.read(`[12:00:00.000] 261 105:${change}:400000AB`).parsed;
  if (parsed.kind !== "event") {
    throw new Error("Invalid actor fixture");
  }
  return parsed.event;
};

it("compares canonical identities without requiring a job or position observation", () => {
  const current = world.queries(world.empty, 0);
  const actor = current.actor("ab");
  expect(actor.id).toBe("000000AB");
  expect(actor.matches("000000aB")).toBe(true);
  expect(actor.matches("ac")).toBe(false);
  expect(actor.job().kind).toBe("unobserved");
  expect(actor.reference).toEqual({ id: "000000AB", generation: null });
  expect(actor.matchesReference(actor.reference)).toBe(true);
});

it.each([undefined, "", "00000000", "E0000000"])(
  "keeps unavailable identity %s distinct from another unavailable identity",
  (id) => {
    const current = world.queries(world.empty, 0);
    expect(current.actor(id).id).toBeUndefined();
    expect(current.actor(id).reference).toBeNull();
    expect(current.actor(id).matchesReference(null)).toBe(false);
    expect(current.actor(id).matches(id)).toBe(false);
    expect(current.player.matches(id)).toBe(false);
    expect(current.actor("AB").matches(id)).toBe(false);
  },
);

it("keeps captured references bound to their original actor generation", () => {
  const initial = world.observeActor(world.empty, input("Add"), { elapsedMs: 1, sequence: 1 });
  const before = world.queries(initial, 1).actor("400000AB");
  const removed = world.observeActor(initial, input("Remove"), { elapsedMs: 2, sequence: 2 });
  const replacement = world.observeActor(removed, input("Add"), { elapsedMs: 3, sequence: 3 });
  expect(world.queries(replacement, 3).actor("400000ab").matchesReference(before.reference)).toBe(
    false,
  );
  expect(before.matchesReference(before.reference)).toBe(true);
  expect(Object.isFrozen(before.reference)).toBe(true);
});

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
