import { mkdir, readFile, writeFile } from "node:fs/promises";
import path from "node:path";

const containedPath = (directory: string, name: string): string => {
  const destination = path.resolve(directory, name),
    within = path.relative(path.resolve(directory), destination);
  // Reject parent segments, not filename prefixes: "..notes.txt" is still inside the directory.
  if (
    within === "" ||
    within === ".." ||
    within.startsWith(`..${path.sep}`) ||
    path.isAbsolute(within)
  ) {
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

// Preflight the batch so, for example, an edited catalog blocks all writes unless --force is explicit.
const writeGenerated = async (
  directory: string,
  files: Record<string, string>,
  options: { check?: boolean; force?: boolean } = {},
): Promise<void> => {
  const entries = await Promise.all(
      Object.entries(files).map(async ([name, source]) => ({
        name,
        source,
        destination: containedPath(directory, name),
        existing: await readOptional(containedPath(directory, name)),
      })),
    ),
    changed = entries.filter(({ source, existing }) => source !== existing);
  for (const { name, existing } of changed) {
    if (options.check === true) {
      throw new Error(`Generated file is missing or stale: ${name}`);
    }
    if (existing !== undefined && options.force !== true) {
      throw new Error(
        `Output already exists: ${name}; use a new directory or --force to replace it`,
      );
    }
  }
  if (options.check === true) {
    return;
  }
  await mkdir(directory, { recursive: true });
  await Promise.all(
    changed.map(async ({ destination, source }) => writeFile(destination, source, "utf8")),
  );
};

export { containedPath, readOptional, writeGenerated };
