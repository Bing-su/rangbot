import assert from "node:assert/strict";
import { readFileSync } from "node:fs";

import { world } from "./load.mjs";
const root = process.cwd() + "/src/";
const load = (name) => import(root + name + ".res.js");
const dir = "content/encounters/07-dt/trials/byakko-un/";
const text = (name) => readFileSync(root + dir + name, "utf8");
const { encounter } = await load(dir + "ByakkoUnrealEncounter");
const { compileContent } = await load("compiler/ContentCompiler");
const { readCatalogs } = await load("engine/ContentCatalog");
const { readGlobalCatalogs } = await load("content/global/GlobalCatalogs");
const session = await load("engine/session/CombatSession");
const replay = await load("engine/Replay");
const fight = encounter(
  compileContent(
    readCatalogs({ en: text("en.toml"), ko: text("ko.toml") }),
    readGlobalCatalogs(),
    text("timeline.kdl"),
  ),
).encounter;
const cast = (sequence, elapsedMs) => ({
  sequence,
  elapsedMs,
  kind: "log",
  line: "[12:00:00.000] StartsCasting 14:40000001:Byakko:9C03:Action:E0000000::1.50:0:0:0:0",
});
const prefix = [{ sequence: 1, elapsedMs: 0, kind: "zoneSnapshot", zoneId: "4D7" }, cast(2, 1000)];
const base = replay.run(fight, prefix).current;
const count = (frame) => frame.alerts.find((a) => a.messageKey === "stackNumber")?.values.num;
assert.equal(count(base), 1);
const rows =
  base.logRuleState instanceof Map
    ? (entries) => entries
    : (await load("engine/plan/InstanceStore")).inspect;
const before = JSON.stringify([...rows(base.logRuleState)]);
const branch = [cast(3, 11000), cast(3, 21001)];
for (const [index, event] of branch.entries()) {
  const direct = session.step(base, event);
  const again = replay.run(fight, [...prefix, event]).current;
  assert.deepEqual(direct.contentFailures, []);
  assert.equal(world.actors(direct.world), world.actors(base.world));
  assert.equal(count(direct), index === 0 ? 2 : 1);
  assert.deepEqual(direct.alerts, again.alerts);
  assert.deepEqual([...rows(direct.logRuleState)], [...rows(again.logRuleState)]);
  assert.equal(JSON.stringify([...rows(base.logRuleState)]), before);
  assert.equal(count(base), 1);
}
