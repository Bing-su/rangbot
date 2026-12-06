import { logInput } from "$src/engine/log/log-input";
import { expect, it, vi } from "vite-plus/test";

import { world } from "./world";

vi.setConfig({ testTimeout: 5000 });

const input = (change: string, fields = "") => {
  const parsed = logInput.read(`[12:00:00.000] 261 105:${change}:400000AB${fields}`).parsed;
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
  expect(actor.isJob("BLU")).toBe(false);
  expect(actor.reference).toEqual({ id: "000000AB", generation: null });
  expect(actor.matchesReference(actor.reference)).toBe(true);
});

it("matches a job only while the observation is fresh", () => {
  const observed = world.observeActor(world.empty, input("Add", ":Job:36"), {
    elapsedMs: 10,
    sequence: 1,
  });
  const actor = world.queries(observed, 20).actor("400000AB");
  expect(actor.isJob("BLU", 10)).toBe(true);
  expect(actor.isJob("BLU", 9)).toBe(false);
  expect(actor.isJob("PLD")).toBe(false);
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

it.each([
  "261 105:Remove:400000AB",
  "RemoveCombatant 04:400000AB:Actor:0:64:0000:0::0:0:1:1:0:0:0:0:100:100:0:0",
])("does not revive an unobserved reference after %s", (line) => {
  const before = world.queries(world.empty, 0).actor("400000AB");
  const parsed = logInput.read(`[12:00:00.000] ${line}`).parsed;
  if (parsed.kind !== "event") {
    throw new Error("Invalid removal fixture");
  }
  for (const initial of [
    world.empty,
    world.observeActor(world.empty, input("Add"), { elapsedMs: 1, sequence: 1 }),
  ]) {
    const removed = world.observeActor(initial, parsed.event, { elapsedMs: 2, sequence: 2 });
    const actor = world.queries(removed, 2).actor("400000AB");
    expect(actor.matchesReference(before.reference)).toBe(false);
    expect(actor.reference).toBeNull();
    expect(actor.generation).toBeUndefined();
    expect(actor.job()).toEqual({ kind: "unobserved" });
    const replacement = world.observeActor(removed, input("Add"), { elapsedMs: 3, sequence: 3 });
    expect(world.queries(replacement, 3).actor("400000AB").matchesReference(before.reference)).toBe(
      false,
    );
  }
  expect(before.matchesReference(before.reference)).toBe(true);
});

it("does not erase actor identity when a job field is invalid", () => {
  const before = world.queries(world.empty, 0).actor("400000AB");
  const added = world.observeActor(world.empty, input("Add"), { elapsedMs: 1, sequence: 1 });
  const invalid = world.observeActor(added, input("Change", ":Job:invalid"), {
    elapsedMs: 2,
    sequence: 2,
  });
  expect(world.queries(invalid, 2).actor("400000AB").matchesReference(before.reference)).toBe(
    false,
  );
});
