import { combatInput } from "$project/tests/helpers/combat-input";
import { registry } from "$src/content/registry";
import { replay } from "$src/engine/replay";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const routes = registry
  .filter(({ id }) => id.startsWith("ew-hunt-"))
  .map(({ id, zoneIds, encounter }) => ({ id, zoneIds, encounter }));
const sourceId = "endwalker-hunts";
const player = { id: "10000001", name: "Player" };
const yilan = { id: "40000001", name: "Yilan" };
const daivadipa = { id: "40000002", name: "Daivadipa" };
const ker = { id: "40000003", name: "Ker" };

function log(sequence: number, atMs: number, line: string) {
  return { ...combatInput.log(sequence, atMs, line), sourceId, imported: false };
}

it("routes the shared march effects to the caster's hunt and scopes combat evidence to the territory", () => {
  const { frames } = replay.runRouted(routes, sourceId, [
    { ...combatInput.zone(1, 0, "3BD"), sourceId },
    log(2, 1, "ChangePrimaryPlayer 02:10000001:Player"),
    log(3, 100, combatInput.gain("7A6", yilan, player, "00", 7)),
    log(4, 200, combatInput.gain("7A6", daivadipa, player, "00", 7)),
    { ...combatInput.tick(5, 3099), sourceId },
    { ...combatInput.tick(6, 3100), sourceId },
    log(7, 3200, "260 104:0:1:0:1"),
    log(8, 3300, combatInput.cast("6BFB", ker)),
    log(9, 3400, "Territory 01:3BC:Labyrinthos"),
    log(10, 3500, combatInput.cast("6BFB", ker)),
    log(11, 3600, "260 104:0:1:0:1"),
    log(12, 3700, combatInput.cast("6BFB", ker)),
  ]);
  const alerts = frames.flatMap(({ state }) => state.session.alerts);
  expect(alerts).toMatchObject([
    { contentId: "ew-hunt-daivadipa", messageKey: "forwardMarch", severity: "info", dueMs: 200 },
    { contentId: "ew-hunt-yilan", messageKey: "forwardMarch", severity: "alert", dueMs: 3100 },
    { contentId: "ew-hunt-ker", messageKey: "global.goLeft", dueMs: 3300 },
    { contentId: "ew-hunt-ker", messageKey: "global.goLeft", dueMs: 3700 },
  ]);
  expect(frames.flatMap(({ state }) => state.session.contentFailures)).toEqual([]);
});
