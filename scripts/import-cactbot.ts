/// <reference types="node" />
import { spawnSync } from "node:child_process";
import { statSync } from "node:fs";
import { readFile } from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";

import { stringify } from "smol-toml";
import { format } from "vite-plus/fmt";
import { z } from "zod";

import { containedPath, readOptional, writeGenerated } from "./cactbot/files";
import { extractResources, inspectTriggers } from "./cactbot/inspect";
import { inspectEncounter, renderReport } from "./cactbot/report";
import { parseSource } from "./cactbot/static-source";
import { timelineDraft } from "./cactbot/timeline-draft";
import type { TimelineOptions } from "./cactbot/timeline-lowering";
import { extractTriggerMessages, resourceCatalog } from "./cactbot/trigger-messages";

declare const Bun: { which: (executable: string, options: { PATH: string }) => string | null };

if (process.versions["bun"] !== undefined) {
  // Bun's --bun flag puts a link named node on PATH. The compiler's sync transport needs Node.js.
  const bun = statSync(process.execPath, { bigint: true });
  const executable = process.platform === "win32" ? "node.exe" : "node";
  const directories = (process.env["PATH"] ?? "").split(path.delimiter);
  const searchPath: string[] = [];
  for (const [index, directory] of directories.entries()) {
    const node = Bun.which(executable, { PATH: directory || "." });
    const candidate =
      node === null ? undefined : statSync(node, { bigint: true, throwIfNoEntry: false });
    if (candidate?.dev === bun.dev && candidate.ino === bun.ino) {
      continue;
    }
    searchPath.push(directory);
    if (node === null || candidate === undefined) {
      continue;
    }

    const childPath = searchPath.concat(directories.slice(index + 1)).join(path.delimiter);
    const result = spawnSync(
      node,
      ["--import", "vite-plus/register", fileURLToPath(import.meta.url), ...process.argv.slice(2)],
      { env: { ...process.env, PATH: childPath }, stdio: "inherit" },
    );
    if (result.error !== undefined) {
      throw new Error("Could not run the cactbot importer with Node.js", { cause: result.error });
    }
    // oxlint-disable-next-line unicorn/no-process-exit -- Return the child CLI's status before this launcher reaches the importer.
    process.exit(result.status ?? 1);
  }
  throw new Error("The cactbot importer requires a Node.js executable on PATH");
}

const { values, positionals } = parseArgs({
    allowPositionals: true,
    options: {
      source: { type: "string" },
      out: { type: "string" },
      encounter: { type: "string" },
      outputs: { type: "string" },
      title: { type: "string" },
      start: { type: "string" },
      wipe: { type: "string" },
      check: { type: "boolean", default: false },
      force: { type: "boolean", default: false },
    },
  }),
  text = z.string().trim().min(1),
  command = z.enum(["inspect", "resources", "timeline"]).parse(positionals[0]),
  options = z
    .object({
      source: text,
      out: text,
      encounter: text.optional(),
      outputs: text.default("resources/outputs.ts"),
      title: text.optional(),
      start: text.optional(),
      wipe: text.optional(),
      check: z.boolean(),
      force: z.boolean(),
    })
    .parse(values);

if (positionals.length !== 1 || (command !== "resources" && options.encounter === undefined)) {
  throw new Error(
    "Usage: bun run import:cactbot <inspect|timeline> --source <directory> --encounter <relative-path> --out <directory> [--title <name>] [--start <event-id>] [--wipe <event-id>] [--check] [--force]; resources uses [--outputs <relative-file>] instead of --encounter",
  );
}

const directory = path.resolve(options.source),
  writeOptions = { check: options.check, force: options.force },
  readSource = async (name: string) => ({
    path: name,
    source: await readFile(containedPath(directory, name), "utf8"),
  });

if (command === "resources") {
  const extracted = extractResources(await readSource(options.outputs));
  await writeGenerated(
    options.out,
    {
      "en.toml": resourceCatalog(extracted.messages, "en"),
      "ko.toml": resourceCatalog(extracted.messages, "ko"),
      "messages.toml": stringify(extracted),
    },
    writeOptions,
  );
  process.stdout.write(
    `${extracted.messages.length} message drafts; ${extracted.diagnostics.length} review items. No upstream code executed.\n`,
  );
} else {
  const selected = options.encounter ?? "",
    extension = path.extname(selected),
    base =
      extension === ".ts" || extension === ".txt" ? selected.slice(0, -extension.length) : selected,
    triggerSource = await readSource(`${base}.ts`),
    timelinePath = `${base}.txt`,
    timelineText =
      command === "timeline"
        ? (await readSource(timelinePath)).source
        : await readOptional(containedPath(directory, timelinePath)),
    timeline = { path: timelinePath, source: timelineText ?? "" },
    triggerFile = parseSource(triggerSource),
    extracted = extractTriggerMessages(triggerFile);
  const artifacts = new Map([["messages.toml", stringify(extracted)]]);
  if (command === "inspect") {
    const encounter = inspectEncounter(triggerFile, timeline),
      encounters = { [base]: encounter },
      report = await format("report.md", renderReport(encounters, extracted.messages));
    if (report.errors.length > 0) {
      throw new Error(`Could not format import report: ${report.errors[0]?.message}`);
    }
    artifacts.set(
      "inventory.toml",
      stringify({ encounters, timelineAvailable: timelineText !== undefined }),
    );
    artifacts.set("report.md", report.code);
  } else {
    const { fields } = inspectTriggers(triggerFile),
      identity = fields.find(({ name }) => name === "id"),
      sourceTitle =
        identity?.kind === "literal" ? z.string().safeParse(identity.value).data : undefined;
    const timelineOptions: TimelineOptions = {
      title: options.title ?? sourceTitle ?? path.basename(base),
    };
    if (options.start !== undefined) {
      timelineOptions.start = options.start;
    }
    if (options.wipe !== undefined) {
      timelineOptions.wipe = options.wipe;
    }
    const draft = timelineDraft(timeline, fields, timelineOptions);
    for (const [name, source] of Object.entries(draft.files)) {
      artifacts.set(name, source);
    }
    if (!draft.complete) {
      process.stderr.write(
        "Timeline needs manual authoring; see conversion.toml. No new KDL was written; any existing KDL is unchanged.\n",
      );
      process.exitCode = 1;
    }
  }
  await writeGenerated(options.out, Object.fromEntries(artifacts), writeOptions);
  process.stdout.write(
    `${options.check ? "Checked" : "Wrote"} drafts for ${base}; ${extracted.diagnostics.length} message review items.\n`,
  );
}
