import assert from "node:assert/strict";
// Run with Bun after a ReScript build. Capture definitions before event expansion.
import fs from "node:fs";
const root = process.cwd() + "/src/content/";
globalThis.definitions = new WeakMap();
Bun.plugin({
  name: "capture-definitions",
  setup(build) {
    build.onLoad({ filter: /EncounterCompiler\.res\.js$/ }, ({ path }) => {
      const code = fs.readFileSync(path, "utf8");
      const hook = "factories.add(prepare);";
      assert.ok(code.includes(hook));
      return {
        loader: "js",
        contents: code.replace(
          hook,
          "globalThis.definitions.set(prepare,definition.triggers??[]);" + hook,
        ),
      };
    });
  },
});

// A gain and loss sharing an ID can still belong to different phases or targets.
const files = fs
  .readdirSync(root + "encounters", { recursive: true })
  .filter((x) => x.endsWith("Encounter.res"))
  .toSorted();
const rows = [];
let losses = 0;
const modules = await Promise.all(files.map((file) => import(root + "encounters/" + file + ".js")));
function inspectTrigger(trigger, inspect) {
  if (!trigger.events) {
    inspect(trigger.eventKind, trigger, trigger);
    return;
  }
  for (const [kind, inner] of Object.entries(trigger.events)) {
    for (const rule of [inner].flat()) {
      inspect(kind, rule, trigger);
    }
  }
}
for (const [index, { encounter }] of modules.entries()) {
  const file = files[index];
  const triggers = globalThis.definitions.get(encounter);
  assert.ok(triggers, file);
  const gains = [],
    removed = new Set();
  function inspect(kind, rule, parent) {
    if (kind !== "GainsEffect" && kind !== "LosesEffect") {
      return;
    }
    const ids = [rule.match?.effectId ?? []].flat();
    if (kind === "LosesEffect") {
      losses += 1;
      for (const id of ids) {
        removed.add(id);
      }
    } else {
      gains.push({
        file,
        rule: rule.policyId ?? parent.id,
        ids,
        callbacks: Object.keys(rule).filter((k) => rule[k] !== undefined),
      });
    }
  }
  for (const trigger of triggers) {
    inspectTrigger(trigger, inspect);
  }
  for (const gain of gains) {
    const overlap = gain.ids.filter((id) => removed.has(id));
    let coverage = "partial";
    if (!gain.ids.length) {
      coverage = "predicate";
    } else if (!overlap.length) {
      coverage = "none";
    } else if (overlap.length === gain.ids.length) {
      coverage = "all";
    }
    rows.push({ ...gain, coverage, overlap });
  }
}
process.stderr.write(JSON.stringify({ files: files.length, gains: rows.length, losses }) + "\n");
process.stdout.write(JSON.stringify(rows, null, 2) + "\n");
