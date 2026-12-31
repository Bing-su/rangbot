import { readFileSync } from "node:fs";
import { registerHooks } from "node:module";
registerHooks({
  load(url, context, next) {
    if (url.endsWith(".json")) {
      return {
        shortCircuit: true,
        format: "module",
        source: "export default " + readFileSync(new URL(url), "utf8"),
      };
    }
    if (url.endsWith("?raw")) {
      return {
        shortCircuit: true,
        format: "module",
        source: "export default " + JSON.stringify(readFileSync(new URL(url), "utf8")),
      };
    }
    return next(url, context);
  },
});
export const load = (dir) => import(dir + "/src/engine/world/WorldState.res.js");
export const world = await load(process.cwd());
