import { createHash } from "node:crypto";
import { existsSync, readFileSync, readdirSync } from "node:fs";
import path from "node:path";

import type { Plugin } from "vite";

const rootInputs = [
  "package.json",
  "bun.lock",
  "vite.config.ts",
  "svelte.config.js",
  "tsconfig.json",
  "index.html",
  "scripts/build-revision.ts",
];
const virtualId = "virtual:rangbot-build";
const resolvedId = `\0${virtualId}`;

function sourceFiles(directory: string): string[] {
  return readdirSync(directory, { withFileTypes: true }).flatMap((entry) => {
    const filePath = path.join(directory, entry.name);
    if (entry.name === "__snapshots__" || entry.name.endsWith(".test.ts")) {
      return [];
    }
    return entry.isDirectory() ? sourceFiles(filePath) : [filePath];
  });
}

export function sourceRevision(root: string): string {
  const paths = [
    ...rootInputs.map((name) => path.join(root, name)),
    ...sourceFiles(path.join(root, "src")),
  ];
  if (existsSync(path.join(root, "public"))) {
    paths.push(...sourceFiles(path.join(root, "public")));
  }
  const names = paths.map((filePath) => path.relative(root, filePath).split(path.sep).join("/"));
  names.sort();
  const hash = createHash("sha256");
  for (const name of names) {
    const bytes = readFileSync(path.join(root, name));
    hash.update(JSON.stringify([name, bytes.byteLength]));
    hash.update(bytes);
  }
  return `source-sha256:${hash.digest("hex")}`;
}

export function buildRevisionPlugin(root: string): Plugin {
  return {
    name: "rangbot-build-revision",
    resolveId: (id) => (id === virtualId ? resolvedId : undefined),
    load: (id) =>
      id === resolvedId
        ? `export const buildRevision = ${JSON.stringify(sourceRevision(root))};`
        : undefined,
    handleHotUpdate: ({ file, server }) => {
      const name = path.relative(root, file).split(path.sep).join("/");
      if (name.endsWith(".test.ts") || name.includes("/__snapshots__/")) {
        return undefined;
      }
      if (name.startsWith("src/") || name.startsWith("public/") || rootInputs.includes(name)) {
        // A mixed old/new module graph is not the source revision recorded when collection began.
        server.moduleGraph.invalidateAll();
        server.ws.send({ type: "full-reload" });
        return [];
      }
      return undefined;
    },
  };
}
