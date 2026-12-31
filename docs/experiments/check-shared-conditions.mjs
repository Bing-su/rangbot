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
const names = new Map();
const sharedModules = ["EncounterDefinition", "CombatContext"];
const modules = await Promise.all(sharedModules.map((file) => import(root + file + ".res.js")));
for (const [i, mod] of modules.entries()) {
  const file = sharedModules[i];
  for (const [key, fn] of Object.entries(mod)) {
    names.set(fn, file + "." + key);
  }
  if (mod.EffectReminder) {
    names.set(mod.EffectReminder.isTarget, "EffectReminder.isTarget");
  }
}
const sites = new Map();
function visit(value, path) {
  if (!value || typeof value !== "object") {
    return;
  }
  for (const [key, item] of Object.entries(value)) {
    if (key === "condition" && typeof item === "function") {
      if (!sites.has(item)) {
        sites.set(item, []);
      }
      sites.get(item).push(path);
    } else {
      visit(item, [...path, key]);
    }
  }
}
const files = fs
  .readdirSync(root + "encounters", { recursive: true })
  .filter((x) => x.endsWith("Encounter.res"))
  .toSorted();
const encounters = await Promise.all(
  files.map((file) => import(root + "encounters/" + file + ".js")),
);
for (const [i, mod] of encounters.entries()) {
  const file = files[i];
  const triggers = globalThis.definitions.get(mod.encounter);
  assert.ok(triggers, file);
  for (const [index, r] of triggers.entries()) {
    visit(r, [file, index, r.id, r.eventKind ?? (r.on ? "cue" : "group")]);
  }
}
const predicates = Array.from(sites, ([fn, uses]) => ({
  name: names.get(fn) ?? fn.name,
  encounters: new Set(uses.map((site) => site[0])).size,
  body: fn.toString().replace(/\s+/g, " "),
  uses,
}));
const shared = predicates.filter((p) => p.encounters > 1);
for (const group of [predicates, shared]) {
  process.stderr.write(
    [files.length, group.length, group.reduce((n, p) => n + p.uses.length, 0)].join(" ") + "\n",
  );
}
process.stdout.write(JSON.stringify(predicates, null, 2) + "\n");
