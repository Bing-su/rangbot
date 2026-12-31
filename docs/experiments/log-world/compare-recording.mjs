import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import path from "node:path";
import { isDeepStrictEqual } from "node:util";

const { LOG, OUT, LOG_LANGUAGE = "unknown" } = process.env;
async function load(name) {
  const api = await import(path.join(OUT, name + "-engine/engine.mjs"));
  let state = api.router.create(api.routes(api.registry), "sample", { logLanguage: LOG_LANGUAGE });
  return {
    prepare: api.prepare,
    step(input) {
      const result = api.router.step(state, input);
      state = result.state;
      return state;
    },
  };
}
const reference = await load("reference");
const candidate = await load("candidate");
const lines = readFileSync(LOG, "utf8").trimEnd().split(/\r?\n/);
const time = (line) => Date.parse(line.split("|", 2)[1]);
const start = time(lines[0]);
const totals = {},
  routes = {},
  rejected = {},
  groups = new Map();
function count(table, key, n = 1) {
  table[key] = (table[key] ?? 0) + n;
}
function compare(a, b, row, field) {
  assert.ok(isDeepStrictEqual(a, b), `row ${row} field ${field}`);
}
function observe(frame, event, route) {
  if (event?.kind !== "Ability" && event?.kind !== "NetworkAOEAbility") {
    return;
  }
  count(totals, event.kind);
  if (!route) {
    return;
  }
  const key = [
    route,
    frame.mechanicOwner,
    event.sourceId,
    event.abilityId,
    event.actionSequence,
  ].join(":");
  if (!groups.has(key)) {
    groups.set(key, { executions: 0, targets: new Set(), rows: 0, traces: 0 });
  }
  const g = groups.get(key);
  g.targets.add(event.targetId);
  g.rows += 1;
  if (frame.actionObservation?.execution) {
    g.executions += 1;
  }
  g.traces += frame.ruleTrace.length;
}
const outputs = ["alerts", "alertChanges", "positionRequests", "contentFailures", "ruleTrace"];
let elapsedMs = 0,
  accepted = 0;
for (const [i, line] of lines.entries()) {
  const row = i + 1;
  const ms = time(line) - start;
  assert.ok(Number.isFinite(ms), `timestamp at row ${row}`);
  if (ms < elapsedMs) {
    count(totals, "clamps");
  }
  elapsedMs = Math.max(ms, elapsedMs);
  const input = {
    kind: "log",
    sourceId: "sample",
    sequence: accepted + 1,
    elapsedMs,
    imported: false,
    line: line.endsWith("|") ? line + "0000000000000000" : line,
  };
  const { parsed } = reference.prepare(input);
  compare(parsed, candidate.prepare(input).parsed, row, "parser");
  if (parsed.kind === "invalid") {
    count(rejected, line.split("|", 1)[0]);
    continue;
  }
  accepted += 1;
  const a = reference.step({ ...input });
  const b = candidate.step({ ...input });
  compare(a.selectedId, b.selectedId, row, "route");
  count(routes, a.selectedId ?? "unrouted");
  count(totals, parsed.kind);
  for (const field of [
    "elapsedMs",
    "sequence",
    "mechanicOwner",
    "actionObservation",
    "sharedState",
    "outputOwners",
    ...outputs,
  ]) {
    compare(a.session[field], b.session[field], row, field);
  }
  for (const field of outputs) {
    count(totals, field, a.session[field].length);
  }
  observe(a.session, parsed.event, a.selectedId);
}
// An execution is only materialized for subscribed abilities. Report silent groups separately.
const multi = {};
for (const group of groups.values()) {
  if (group.targets.size < 2) {
    continue;
  }
  count(multi, "rows", group.rows);
  count(multi, "executions" + group.executions);
  if (group.traces) {
    count(multi, "groupsWithTraceRows");
  }
}
process.stdout.write(
  JSON.stringify({ rows: lines.length, accepted, rejected, routes, totals, multi }) + "\n",
);
