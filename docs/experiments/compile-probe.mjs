import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";

export function compile(source, expected) {
  const cwd = mkdtempSync(path.join(tmpdir(), "rangbot-owner-"));
  try {
    writeFileSync(path.join(cwd, "rescript.json"), "{}");
    const result = spawnSync(
      process.execPath,
      [
        path.resolve("node_modules/rescript/cli/bsc.js"),
        "-bs-package-name",
        "rangbot",
        "-bs-package-output",
        "esmodule:.",
        "-I",
        path.resolve("node_modules/@rescript/runtime/lib/ocaml"),
        "-I",
        path.resolve("lib/ocaml"),
        "-e",
        source,
      ],
      { cwd, encoding: "utf8" },
    );
    assert.equal(result.status, expected ? 0 : 2, source + result.stderr);
    return result.stderr;
  } finally {
    rmSync(cwd, { recursive: true, force: true });
  }
}
