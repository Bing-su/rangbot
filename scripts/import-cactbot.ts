/// <reference types="node" />
import { execFile } from "node:child_process";
import { readFile } from "node:fs/promises";
import nodePath from "node:path";
import { parseArgs, promisify } from "node:util";

import { parse, stringify } from "smol-toml";
import { format } from "vite-plus/fmt";
import { z } from "zod";

import { containedPath, hash, writeGenerated } from "./cactbot/files";
import { extractResources, resourceCatalog } from "./cactbot/inspect";
import { inspectEncounter, renderReport } from "./cactbot/report";
import { timelineRecipeSchema } from "./cactbot/timeline-lowering";
import { convertTimeline } from "./cactbot/timeline-render";

const recipeSchema = z.strictObject({
    revision: z.string().regex(/^[a-f0-9]{40}$/),
    outputs: z.string().min(1),
    references: z.array(z.string().min(1)),
    encounters: z.record(z.string().regex(/^[a-z0-9-]+$/), z.string().min(1)),
    messages: z.record(z.string().regex(/^[a-zA-Z][a-zA-Z0-9]*$/), z.string().min(1)),
    timelines: z.record(z.string(), timelineRecipeSchema).default({}),
  }),
  { values, positionals } = parseArgs({
    allowPositionals: true,
    options: {
      source: { type: "string" },
      recipe: { type: "string" },
      out: { type: "string" },
      encounter: { type: "string" },
      check: { type: "boolean", default: false },
    },
  }),
  command = positionals[0];

if (
  (command !== "inspect" && command !== "resources" && command !== "timeline") ||
  positionals.length !== 1 ||
  values.source === undefined ||
  values.recipe === undefined ||
  values.out === undefined
) {
  throw new Error(
    "Usage: bun scripts/import-cactbot.ts <inspect|resources|timeline> --source <checkout> --recipe <recipe.toml> --out <directory> [--encounter <key>] [--check]",
  );
}

const recipeText = await readFile(values.recipe, "utf8"),
  recipe = recipeSchema.parse(parse(recipeText)),
  directory = nodePath.resolve(values.source),
  git = promisify(execFile),
  { stdout } = await git("git", ["-C", directory, "rev-parse", "HEAD"]);
if (stdout.trim() !== recipe.revision) {
  throw new Error(`Source revision differs from recipe: ${stdout.trim()}`);
}

const paths =
    command === "resources"
      ? [recipe.outputs]
      : [
          ...new Set([
            ...(command === "timeline" ? [] : [recipe.outputs]),
            ...recipe.references,
            ...Object.entries(recipe.encounters)
              .filter(([key]) => command !== "timeline" || key === values.encounter)
              .flatMap(([, path]) => [`${path}.ts`, `${path}.txt`]),
          ]),
        ],
  sources = await Promise.all(
    paths.map(async (path) => ({
      path,
      source: await readFile(containedPath(directory, path), "utf8"),
    })),
  ),
  { stdout: dirty } = await git("git", [
    "-C",
    directory,
    "status",
    "--porcelain",
    "--untracked-files=all",
    "--",
    ...paths,
  ]);
if (dirty.trim() !== "") {
  throw new Error(
    "Pinned source files have local changes; commit or select a clean source before importing",
  );
}

const readSource = (path: string) => {
  const source = sources.find((entry) => entry.path === path);
  if (source === undefined) {
    throw new Error(`Missing source: ${path}`);
  }
  return source;
};

if (command === "timeline") {
  const name = values.encounter ?? "",
    timelineRecipe = recipe.timelines[name],
    path = recipe.encounters[name];
  if (timelineRecipe === undefined || path === undefined) {
    throw new Error(
      "Timeline conversion requires --encounter and matching [timelines.<key>] decisions in the recipe",
    );
  }
  const generated = convertTimeline(
    readSource(`${path}.txt`),
    readSource(`${path}.ts`),
    timelineRecipe,
  );
  await writeGenerated(
    nodePath.resolve(values.out),
    {
      "timeline.kdl": generated.kdl,
      "en.toml": generated.english,
      "ko.toml": generated.korean,
    },
    {
      conversion: parse(generated.sourceMap),
      source: {
        revision: recipe.revision,
        recipeSha256: hash(recipeText),
        license: "Apache-2.0",
        files: sources.map(({ path: sourcePath, source }) => ({
          path: sourcePath,
          sha256: hash(source),
        })),
      },
    },
    values.check,
  );
  process.stdout.write(
    `${values.check ? "Verified" : "Generated"} timeline: ${name}; KDL and parser-profile validation passed. Trigger logic and live behavior are not verified.\n`,
  );
} else {
  const resources = extractResources(readSource(recipe.outputs), recipe.messages),
    provenance = {
      revision: recipe.revision,
      recipeSha256: hash(recipeText),
      license: "Apache-2.0",
      files: sources.map(({ path, source }) => ({ path, sha256: hash(source) })),
      messages: resources.map(({ key, upstreamKey, path, line }) => ({
        key,
        upstreamKey,
        path,
        line,
      })),
    },
    encounters =
      command === "resources"
        ? {}
        : Object.fromEntries(
            Object.entries(recipe.encounters).map(([name, path]) => [
              name,
              inspectEncounter(readSource(`${path}.ts`), readSource(`${path}.txt`)),
            ]),
          ),
    report = await format("report.md", renderReport(encounters, resources));
  if (report.errors.length > 0) {
    throw new Error(`Could not format import report: ${report.errors[0]?.message}`);
  }
  const artifacts =
    command === "resources"
      ? { "en.toml": resourceCatalog(resources, "en"), "ko.toml": resourceCatalog(resources, "ko") }
      : { "inventory.toml": stringify({ encounters }), "report.md": report.code };

  await writeGenerated(
    nodePath.resolve(values.out),
    artifacts,
    { source: provenance },
    values.check,
  );
  process.stdout.write(
    `${values.check ? "Verified" : "Generated"} ${command}: ${Object.keys(artifacts).length + 1} files; ${resources.length} global texts; ${Object.keys(encounters).length} encounter inventories. No upstream code executed.\n`,
  );
}
