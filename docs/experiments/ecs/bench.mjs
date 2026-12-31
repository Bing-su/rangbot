import assert from "node:assert/strict";
import { readFileSync, writeFileSync } from "node:fs";
import { gzipSync } from "node:zlib";

import { build } from "esbuild";
const ids = Array.from({ length: 8 }, (_, i) => String(i));
const clones = ids.map((playerId) => ({ cloneId: "c" + playerId, playerId }));
const positions = ids.map((id) => [id, { id }]);
const direct = {
  playerClone: (c, id) => c.clones.find((x) => x.playerId === id),
  lookup: (m, id) => m.get(id),
};
function measure(fn) {
  const times = [];
  for (let i = 0; i < 7; i += 1) {
    const start = performance.now();
    for (let j = 0; j < 100; j += 1) {
      fn();
    }
    times.push(performance.now() - start);
  }
  return times.toSorted((a, b) => a - b)[3].toFixed(2);
}
// Each build reads the same backend.mjs and timing runs must not overlap.
/* eslint-disable no-await-in-loop */
for (const name of ["direct", "player", "map", "mini", "bit", "relations"]) {
  let api = direct,
    bytes = 0;
  if (name === "direct") {
    api = direct;
  } else {
    const entry = ["relations", "player"].includes(name) ? name + ".mjs" : "index.mjs";
    if (entry === "index.mjs") {
      writeFileSync("backend.mjs", readFileSync(name + ".mjs"));
    }
    const {
      outputFiles: [bundle],
    } = await build({
      entryPoints: [entry],
      bundle: true,
      minify: true,
      format: "esm",
      write: false,
    });
    bytes = gzipSync(bundle.contents).length;
    api = await import(
      "data:text/javascript;base64," + Buffer.from(bundle.contents).toString("base64")
    );
  }
  const fresh = () => ({ clones, locks: [], abilities: [] });
  const snapshot = fresh();
  const check = (c) => {
    for (const id of ids) {
      assert.equal(api.playerClone(c, id), clones[+id]);
    }
  };
  const prior = { ...fresh(), clones: clones.slice(0, 4) };
  check(snapshot);
  assert.equal(api.playerClone(prior, "7"), undefined);
  assert.equal(api.playerClone(snapshot, "7"), clones[7]);
  if (api.lookup) {
    const old = new Map(positions),
      next = new Map(old);
    next.delete("3");
    assert.equal(api.lookup(old, "3"), positions[3][1]);
    assert.equal(api.lookup(next, "3"), undefined);
    assert.equal(api.lookup(old, "3"), positions[3][1]);
  }
  process.stdout.write(
    [
      name,
      bytes,
      measure(() => check(fresh())),
      measure(() => check(snapshot)),
      api.lookup
        ? measure(() => assert.equal(api.lookup(new Map(positions), "3"), positions[3][1]))
        : "-",
    ].join(" ") + "\n",
  );
}
