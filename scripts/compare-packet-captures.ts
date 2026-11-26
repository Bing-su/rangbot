/// <reference types="node" />
import { spawnSync } from "node:child_process";
import { readFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";

import { parse } from "smol-toml";
import { z } from "zod";

import { opcodeSchema } from "./opcode-profile";
import { abilityExtraAoeSlots, packetCaptures } from "./packet-captures";

const {
  compareCaptures,
  coverage,
  inspectAbilityExtraAoe,
  inspectActorCast,
  inspectSingleMapEffect,
} = packetCaptures;
const unsignedDecimal = z
  .string()
  .regex(/^[0-9]+$/u)
  .transform(Number);

const readProfiles = async () =>
  parse(
    await readFile(
      new URL("../dotnet/Rangbot.Host/Ffxiv/Packets/ffxiv-opcodes.toml", import.meta.url),
      "utf8",
    ),
  );
const runReplay = async (paths: string[]) => {
  const [capture, locale] = paths;
  if (paths.length !== 2 || capture === undefined || locale === undefined) {
    throw new Error("Usage: bun run captures --replay <capture.json> <game-locale>");
  }
  const project = fileURLToPath(new URL("packet-replay/PacketReplay.csproj", import.meta.url)),
    result = spawnSync(
      "dotnet",
      ["run", "--project", project, "--verbosity", "quiet", "--", locale],
      {
        input: await readFile(capture, "utf8"),
        stdio: ["pipe", "inherit", "inherit"],
      },
    );
  if (result.status !== 0) {
    throw new Error("Packet decoder replay failed.", { cause: result.error });
  }
};

const runCoverage = async (paths: string[]) => {
  if (paths.length === 0) {
    throw new Error("Usage: bun run captures --coverage <capture.json> [...]");
  }
  return coverage(
    await readProfiles(),
    await Promise.all(paths.map(async (path) => readFile(path, "utf8"))),
  );
};

const run = async (mode: string | undefined, paths: string[]) => {
  if (mode === "replay") {
    return runReplay(paths);
  }
  if (mode === "coverage") {
    return runCoverage(paths);
  }
  const [opcode, inspectionPath] = paths;
  if (mode === "ability-extra-aoe") {
    const [, slots, capturePath] = paths;
    if (
      paths.length !== 3 ||
      opcode === undefined ||
      slots === undefined ||
      capturePath === undefined
    ) {
      throw new Error(
        "Usage: bun run captures --ability-extra-aoe <decimal-opcode> <8|16|24|32> <capture.json>",
      );
    }
    return inspectAbilityExtraAoe(
      await readFile(capturePath, "utf8"),
      unsignedDecimal.pipe(opcodeSchema).parse(opcode),
      unsignedDecimal.pipe(abilityExtraAoeSlots).parse(slots),
    );
  }
  if (mode === "map-effect-single" || mode === "actor-cast") {
    if (paths.length !== 2 || opcode === undefined || inspectionPath === undefined) {
      throw new Error(`Usage: bun run captures --${mode} <decimal-opcode> <capture.json>`);
    }
    const source = await readFile(inspectionPath, "utf8"),
      selected = unsignedDecimal.pipe(opcodeSchema).parse(opcode);
    return mode === "actor-cast"
      ? inspectActorCast(source, selected)
      : inspectSingleMapEffect(source, selected);
  }
  if (paths.length < 3) {
    throw new Error("Usage: bun run captures <baseline.json> <action1.json> <action2.json> [...]");
  }
  const [baseline = "", ...actions] = await Promise.all(
    paths.map(async (path) => readFile(path, "utf8")),
  );
  return compareCaptures(baseline, actions);
};

if (import.meta.main) {
  const { positionals, tokens } = parseArgs({
    allowPositionals: true,
    options: {
      replay: { type: "boolean" },
      coverage: { type: "boolean" },
      "ability-extra-aoe": { type: "boolean" },
      "map-effect-single": { type: "boolean" },
      "actor-cast": { type: "boolean" },
    },
    tokens: true,
  });
  const modeOptions = tokens.filter((token) => token.kind === "option");
  if (modeOptions.length > 1) {
    throw new Error("Specify at most one capture mode option.");
  }
  const report = await run(modeOptions[0]?.name, positionals);
  // Replay emits the external ACT log protocol; investigation commands emit one JSON document.
  if (report !== undefined) {
    process.stdout.write(JSON.stringify(report, null, 2) + "\n");
  }
}
