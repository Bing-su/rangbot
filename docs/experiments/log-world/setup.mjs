import { readFileSync } from "node:fs";

export { world } from "./load.mjs";
const root = process.cwd() + "/src/";
const load = (name) => import(root + name + ".res.js");
const dir = "content/encounters/06-ew/trials/zeromus-ex/";
const text = (name) => readFileSync(root + dir + name, "utf8");
const { encounter } = await load(dir + "ZeromusExtremeEncounter");
const { compileContent } = await load("compiler/ContentCompiler");
const { readCatalogs } = await load("engine/ContentCatalog");
const { readGlobalCatalogs } = await load("content/global/GlobalCatalogs");
export const adapter = await load("engine/input/InputAdapter");
export const fight = encounter(
  compileContent(
    readCatalogs({ en: text("en.toml"), ko: text("ko.toml") }),
    readGlobalCatalogs(),
    text("timeline.kdl"),
  ),
).encounter;
export const lines = readFileSync(process.env.LOG, "utf8").trimEnd().split(/\r?\n/);
let at = 0;
export const clock = { clamped: 0 };
const start = Date.parse(lines[0].split("|")[1]);
export function prepare(line, sequence) {
  const raw = Date.parse(line.split("|", 2)[1]) - start;
  if (raw < at) {
    clock.clamped += 1;
  }
  at = Math.max(at, raw);
  return {
    kind: "log",
    imported: false,
    sourceId: "sample",
    line: line.endsWith("|") ? line + "0000000000000000" : line,
    elapsedMs: at,
    sequence,
  };
}
