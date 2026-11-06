import { createHash } from "node:crypto";
import { mkdir, readFile, writeFile } from "node:fs/promises";
import path from "node:path";
import { isDeepStrictEqual } from "node:util";

import { parse, stringify } from "smol-toml";
import { z } from "zod";

const hash = (source: string): string => createHash("sha256").update(source).digest("hex"),
  manifestSchema = z.strictObject({
    metadata: z.record(z.string(), z.unknown()),
    files: z.record(z.string(), z.string().regex(/^[a-f0-9]{64}$/)),
    checksum: z.string().regex(/^[a-f0-9]{64}$/),
  });

// Hash the payload, not the manifest itself, so metadata edits remain detectable in one file.
const generatedManifest = (
  files: Record<string, string>,
  metadata: Record<string, unknown>,
): string => {
  const payload = {
    metadata,
    files: Object.fromEntries(Object.entries(files).map(([name, source]) => [name, hash(source)])),
  };
  return stringify({ ...payload, checksum: hash(stringify(payload)) });
};

const readManifest = (source: string): z.infer<typeof manifestSchema> => {
  const manifest = manifestSchema.parse(parse(source));
  if (
    manifest.checksum !== hash(stringify({ metadata: manifest.metadata, files: manifest.files }))
  ) {
    throw new Error("Generation manifest metadata or hashes were edited");
  }
  return manifest;
};

const containedPath = (directory: string, name: string): string => {
  const destination = path.resolve(directory, name),
    within = path.relative(path.resolve(directory), destination);
  if (within === "" || within.startsWith("..") || path.isAbsolute(within)) {
    throw new Error(`Path must stay within ${directory}: ${name}`);
  }
  return destination;
};

const readOptional = async (file: string): Promise<string | undefined> => {
  try {
    return await readFile(file, "utf8");
  } catch (error) {
    if (error instanceof Error && "code" in error && error.code === "ENOENT") {
      return undefined;
    }
    throw error;
  }
};

// Preflight every destination before writes, so an edited report cannot cause a partial overwrite.
const writeGenerated = async (
  directory: string,
  files: Record<string, string>,
  metadata: Record<string, unknown>,
  check: boolean,
): Promise<void> => {
  const manifestPath = containedPath(directory, "import.toml"),
    oldManifest = await readOptional(manifestPath),
    previous = oldManifest === undefined ? {} : readManifest(oldManifest).files;
  if (Object.hasOwn(files, "import.toml")) {
    throw new Error("import.toml is reserved for generation metadata");
  }
  const entries = await Promise.all(
    Object.entries(files).map(async ([name, source]) => ({
      name,
      source,
      existing: await readOptional(containedPath(directory, name)),
    })),
  );
  for (const { name, source, existing } of entries) {
    if (existing === source) {
      continue;
    }
    if (check) {
      throw new Error(`Generated file is missing or stale: ${name}`);
    }
    if (existing !== undefined && previous[name] !== hash(existing)) {
      throw new Error(`Refusing to overwrite an edited or unmanaged file: ${name}`);
    }
  }
  const manifest = generatedManifest(files, metadata);
  if (check) {
    // TOML formatters may change array spacing without changing provenance or ownership.
    if (oldManifest === undefined || !isDeepStrictEqual(parse(oldManifest), parse(manifest))) {
      throw new Error("Generation manifest is stale");
    }
    return;
  }
  await mkdir(directory, { recursive: true });
  await Promise.all(
    Object.entries(files).map(async ([name, source]) =>
      writeFile(containedPath(directory, name), source, "utf8"),
    ),
  );
  await writeFile(manifestPath, manifest, "utf8");
};

export { containedPath, generatedManifest, hash, writeGenerated };
