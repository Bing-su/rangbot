import { execFile } from "node:child_process";
import { mkdtemp, readFile, readdir, rm, writeFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { promisify } from "node:util";

import { parse } from "smol-toml";
import { expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 10_000 });

const command = ["run", "import:cactbot"],
  run = promisify(execFile);

// Exported or edited sources need neither Git nor a central selection/recipe file.
it("extracts all shared messages from an ordinary source directory", async () => {
  const directory = await mkdtemp(path.join(os.tmpdir(), "rangbot-cactbot-cli-")),
    source = path.join(directory, "outputs.ts"),
    output = path.join(directory, "output"),
    args = [
      ...command,
      "resources",
      "--source",
      directory,
      "--outputs",
      "outputs.ts",
      "--out",
      output,
    ];
  try {
    await writeFile(
      source,
      'export default { aoe: { en: "AoE", ko: "전체 공격" }, move: { en: "Move" }, dynamic: mustNotExecute() };',
    );
    await run("bun", args);
    expect(parse(await readFile(path.join(output, "en.toml"), "utf8"))).toEqual({
      messages: { aoe: "AoE", move: "Move" },
    });
    expect(parse(await readFile(path.join(output, "messages.toml"), "utf8"))).toMatchObject({
      diagnostics: [{ key: "move" }, { key: "dynamic" }],
    });
    await writeFile(source, 'export default { aoe: { en: "Updated", ko: "갱신" } };');
    await expect(run("bun", [...args, "--check"])).rejects.toThrow("missing or stale");
    await run("bun", [...args, "--force"]);
    expect(parse(await readFile(path.join(output, "en.toml"), "utf8"))).toEqual({
      messages: { aoe: "Updated" },
    });
  } finally {
    await rm(directory, { recursive: true });
  }
});

it("uses encounter paths and infers explicit lifecycle without reading shared resources", async () => {
  const directory = await mkdtemp(path.join(os.tmpdir(), "rangbot-cactbot-cli-")),
    output = path.join(directory, "output"),
    args = ["--source", directory, "--encounter", "fight.ts", "--out", output];
  try {
    await writeFile(
      path.join(directory, "fight.ts"),
      "const t = { id: 'ExampleFight', triggers: [{ id: 'Warning', outputStrings: { text: { en: '${dir}', ko: '${dir} 방향' } } }] };",
    );
    await writeFile(
      path.join(directory, "fight.txt"),
      `hideall "--Reset--"
hideall "--sync--"
0 "--Reset--" ActorControl { command: "4000000F" } window 0,100000 jump 0
0 "--sync--" InCombat { inGameCombat: "1" } window 0,1
2 "Hit"
`,
    );
    await run("bun", [...command, "timeline", ...args]);
    expect(new Set(await readdir(output))).toEqual(
      new Set(["conversion.toml", "en.toml", "ko.toml", "messages.toml", "timeline.kdl"]),
    );
    const kdl = await readFile(path.join(output, "timeline.kdl"), "utf8");
    expect(kdl).toContain('timeline 2 "ExampleFight" {');
    expect(kdl).toContain('wipe "ActorControl"');
    expect(parse(await readFile(path.join(output, "messages.toml"), "utf8"))).toMatchObject({
      messages: [{ key: "Warning.text", variables: ["dir"] }],
    });
    const invalidPathEntry = path.join(directory, "fight.ts");
    await run("bun", ["--bun", ...command, "inspect", ...args], {
      env: {
        ...process.env,
        PATH: [invalidPathEntry, process.env["PATH"], invalidPathEntry].join(path.delimiter),
      },
    });
    expect(await readFile(path.join(output, "report.md"), "utf8")).toContain("## fight");
  } finally {
    await rm(directory, { recursive: true });
  }
});

it("saves diagnostics for unsupported flow without generating a playable partial timeline", async () => {
  const directory = await mkdtemp(path.join(os.tmpdir(), "rangbot-cactbot-cli-")),
    output = path.join(directory, "output"),
    args = ["--source", directory, "--encounter", "fight", "--out", output];
  try {
    await writeFile(path.join(directory, "fight.ts"), "const t = { triggers: [] };");
    await writeFile(
      path.join(directory, "fight.txt"),
      'hideall "Start"\n0 "Start" Ability { id: "START" } window 0,1\n2 "Hit"\n',
    );
    await expect(run("bun", [...command, "timeline", ...args])).rejects.toThrow("manual authoring");
    expect(new Set(await readdir(output))).toEqual(new Set(["conversion.toml", "messages.toml"]));
    const report = await readFile(path.join(output, "conversion.toml"), "utf8");
    expect(report).toContain("--start");
    expect(parse(report)).toMatchObject({
      diagnostics: [{ path: "fight.txt", line: 1 }],
      events: [{ id: "start-0" }, { id: "hit-20" }],
    });
    await run("bun", [
      ...command,
      "timeline",
      ...args,
      "--title",
      "Authored title",
      "--start",
      "start-0",
      "--force",
    ]);
    expect(await readFile(path.join(output, "timeline.kdl"), "utf8")).toContain(
      'timeline 2 "Authored title" {',
    );
  } finally {
    await rm(directory, { recursive: true });
  }
});

it("inspects trigger-only content without inventing a sibling timeline", async () => {
  const directory = await mkdtemp(path.join(os.tmpdir(), "rangbot-cactbot-cli-")),
    output = path.join(directory, "output");
  try {
    await writeFile(path.join(directory, "hunt.ts"), "const t = { triggers: [] };");
    await run("bun", [
      ...command,
      "inspect",
      "--source",
      directory,
      "--encounter",
      "hunt",
      "--out",
      output,
    ]);
    expect(parse(await readFile(path.join(output, "inventory.toml"), "utf8"))).toMatchObject({
      timelineAvailable: false,
    });
    await expect(
      run("bun", [
        ...command,
        "inspect",
        "--source",
        directory,
        "--encounter",
        "../outside",
        "--out",
        output,
      ]),
    ).rejects.toThrow("must stay within");
  } finally {
    await rm(directory, { recursive: true });
  }
});
