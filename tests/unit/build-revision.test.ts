import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";

import { buildRevisionPlugin, sourceRevision } from "$project/scripts/build-revision";
import { createServer } from "vite";
import { afterEach, expect, it, vi } from "vite-plus/test";

const roots: string[] = [];
vi.setConfig({ testTimeout: 5000 });
function fixture() {
  const root = mkdtempSync(path.join(tmpdir(), "rangbot-revision-"));
  roots.push(root);
  mkdirSync(path.join(root, "src"));
  mkdirSync(path.join(root, "scripts"));
  for (const name of [
    "package.json",
    "bun.lock",
    "vite.config.ts",
    "svelte.config.js",
    "tsconfig.json",
    "index.html",
    "scripts/build-revision.ts",
  ]) {
    writeFileSync(path.join(root, name), name.endsWith(".json") ? "{}" : "fixture");
  }
  writeFileSync(path.join(root, "src/main.ts"), "export const value = 1;");
  return root;
}
afterEach(() => {
  for (const root of roots.splice(0)) {
    rmSync(root, { recursive: true, force: true });
  }
});

it("identifies source contents independently of checkout location and Git metadata", () => {
  const first = fixture();
  const second = fixture();
  expect(sourceRevision(first)).toMatch(/^source-sha256:[0-9a-f]{64}$/);
  expect(sourceRevision(first)).toBe(sourceRevision(second));
  mkdirSync(path.join(second, ".git"));
  writeFileSync(path.join(second, ".git/HEAD"), "different commit");
  expect(sourceRevision(first)).toBe(sourceRevision(second));
});

it.each(["src/main.ts", "bun.lock", "vite.config.ts", "scripts/build-revision.ts"])(
  "distinguishes uncommitted changes to %s",
  (name) => {
    const root = fixture();
    const before = sourceRevision(root);
    writeFileSync(path.join(root, name), "changed");
    expect(sourceRevision(root)).not.toBe(before);
  },
);

it("includes newly added source and public assets but excludes tests and snapshots", () => {
  const root = fixture();
  const original = sourceRevision(root);
  writeFileSync(path.join(root, "src/example.test.ts"), "test");
  mkdirSync(path.join(root, "src/__snapshots__"));
  writeFileSync(path.join(root, "src/__snapshots__/example.snap"), "snapshot");
  expect(sourceRevision(root)).toBe(original);
  writeFileSync(path.join(root, "src/new.ts"), "new module");
  expect(sourceRevision(root)).not.toBe(original);
  rmSync(path.join(root, "src/new.ts"));
  expect(sourceRevision(root)).toBe(original);
  mkdirSync(path.join(root, "public"));
  writeFileSync(path.join(root, "public/icon.svg"), "icon");
  expect(sourceRevision(root)).not.toBe(original);
});

it("reloads the dev session and regenerates its identity after a source edit", async () => {
  const root = fixture();
  const server = await createServer({
    root,
    configFile: false,
    server: { middlewareMode: true },
    plugins: [buildRevisionPlugin(root)],
  });
  try {
    const send = vi.spyOn(server.ws, "send");
    const before = await server.transformRequest("virtual:rangbot-build");
    await server.transformRequest("/src/main.ts");
    writeFileSync(path.join(root, "src/main.ts"), "export const value = 2;");
    await expect.poll(() => send).toHaveBeenCalledWith({ type: "full-reload" });
    const after = await server.transformRequest("virtual:rangbot-build");
    expect(after?.code).not.toBe(before?.code);
    expect(after?.code).toContain(sourceRevision(root));
  } finally {
    await server.close();
  }
});
