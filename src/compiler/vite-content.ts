import { createHash } from "node:crypto";
import { existsSync, globSync, readFileSync } from "node:fs";
import path from "node:path";

import { sortBy } from "es-toolkit/compat";
import { normalizePath } from "vite";
import type { Plugin } from "vite";

import { readCatalogs } from "../engine/content-catalog";
import { compileContent } from "./compile-content";

// Replace only the asset loader. Both builds discover and bind the same TypeScript rules.
export function precompiledContentPlugin(): Plugin {
  let root = "";
  return {
    name: "rangbot-precompiled-content",
    apply: (_config, { command, mode }) =>
      mode !== "runtime-content" && (command === "build" || mode === "test"),
    enforce: "pre",
    configResolved(config) {
      root = config.root;
    },
    load: {
      filter: { id: /\/src\/content\/encounter-assets\.ts$/ },
      handler(id) {
        const contentRoot = path.join(root, "src/content");
        if (normalizePath(id) !== normalizePath(path.join(contentRoot, "encounter-assets.ts"))) {
          return undefined;
        }
        const read = (file: string) => {
          this.addWatchFile(file);
          return readFileSync(file, "utf8");
        };
        const sources = (dir: string) => ({
          en: read(path.join(dir, "en.toml")),
          ko: read(path.join(dir, "ko.toml")),
        });
        const globals = readCatalogs(sources(path.join(contentRoot, "global")));
        const paths = globSync("encounters/**/encounter.ts", { cwd: contentRoot }).map(
          normalizePath,
        );
        const entries = sortBy(paths).map((entry) => {
          const directory = "./" + normalizePath(path.dirname(entry));
          const folder = path.join(contentRoot, directory);
          const file = directory + "/timeline.kdl";
          const absolute = path.join(contentRoot, file);
          // Watch for a newly added timeline in build --watch. The dev server treats watched paths as module imports.
          if (this.environment.mode === "build") {
            this.addWatchFile(folder);
          }
          const catalogs = readCatalogs(sources(folder));
          const source = existsSync(absolute) ? read(absolute) : undefined;
          const { messageContract, timeline } = compileContent(catalogs, globals, source);
          const bundledTimeline =
            source === undefined || timeline === undefined
              ? undefined
              : { sha256: createHash("sha256").update(source).digest("hex"), plan: timeline.plan };
          const assets = JSON.stringify({ catalogs, messageContract, timeline: bundledTimeline });
          return [directory, assets] as const;
        });
        return `
        import { mergeCatalogs } from "$src/compiler/compile-content";
        import { CompiledTimeline } from "$src/engine/timeline/timeline-document";
        const globals = JSON.parse(${JSON.stringify(JSON.stringify(globals))});
        const encounters = ${JSON.stringify(Object.fromEntries(entries))};
        export function loadEncounterAssets(directory) {
          const { catalogs, messageContract, timeline } = JSON.parse(encounters[directory]);
          return {
            catalogs: mergeCatalogs(catalogs, globals), messageContract,
            timeline: timeline && new CompiledTimeline({ sha256: timeline.sha256 }, timeline.plan),
          };
        }
      `;
      },
    },
  };
}
