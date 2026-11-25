/// <reference types="node" />
import { readFile } from "node:fs/promises";
import path from "node:path";
import { parseArgs } from "node:util";

import { stringify } from "smol-toml";
import { format } from "vite-plus/fmt";
import { z } from "zod";

import { containedPath, readOptional, writeGenerated } from "./cactbot/files";
import { extractResources, inspectTriggers } from "./cactbot/inspect";
import { inspectEncounter, renderReport } from "./cactbot/report";
import { timelineDraft } from "./cactbot/timeline-draft";
import type { TimelineOptions } from "./cactbot/timeline-lowering";
import { extractTriggerMessages, resourceCatalog } from "./cactbot/trigger-messages";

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
    triggers = await readSource(`${base}.ts`),
    timelinePath = `${base}.txt`,
    timelineText =
      command === "timeline"
        ? (await readSource(timelinePath)).source
        : await readOptional(containedPath(directory, timelinePath)),
    timeline = { path: timelinePath, source: timelineText ?? "" },
    extracted = extractTriggerMessages(triggers);
  const artifacts = new Map([["messages.toml", stringify(extracted)]]);
  if (command === "inspect") {
    const encounter = inspectEncounter(triggers, timeline),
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
    const identity = inspectTriggers(triggers).fields.find(({ name }) => name === "id"),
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
    const draft = timelineDraft(timeline, triggers, timelineOptions);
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
