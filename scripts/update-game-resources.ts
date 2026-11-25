/// <reference types="node" />
import { execFile } from "node:child_process";
import { mkdir, mkdtemp, rename, rm, writeFile } from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";

import { z } from "zod";

const providers = [
  { edition: "global", api: "https://v2.xivapi.com/api", languages: ["en", "ja", "de", "fr"] },
  { edition: "cn", api: "https://boilmaster-chs.augenfrosch.dev/api", languages: ["chs"] },
  { edition: "kr", api: "https://boilmaster-ko.augenfrosch.dev/api", languages: ["ko"] },
  {
    edition: "tw",
    api: "https://boilmaster-tc.augenfrosch.dev/api",
    languages: ["tc"],
    // Taiwan's client layout differs from the default provider schema.
    schema: "exdschema@2:rev:cc92abc",
  },
] as const;

const versionList = z.object({
  versions: z.array(z.object({ key: z.string().min(1), names: z.array(z.string()) })),
});
const rowId = z.number().int().nonnegative();
const jobFields = z.object({ Name: z.string(), Role: z.number().int().nonnegative() });
const zoneFields = z.object({
  PlaceName: z.object({ fields: z.object({ Name: z.string() }) }),
});

const readJson = async <Schema extends z.ZodType>(
  url: URL,
  schema: Schema,
): Promise<z.output<Schema>> => {
  const response = await fetch(url, { signal: AbortSignal.timeout(45_000) });
  if (!response.ok) {
    throw new Error(`${url}: HTTP ${response.status} ${await response.text()}`);
  }
  return schema.parse(await response.json());
};

type SheetRequest = {
  api: string;
  language: string;
  version: string;
  schema?: string;
};

const sheetUrl = (request: SheetRequest, sheet: string, fields: string) => {
  const url = new URL(`${request.api}/sheet/${sheet}`);
  url.search = new URLSearchParams({
    language: request.language,
    version: request.version,
    fields,
    limit: "500",
  }).toString();
  if (request.schema !== undefined) {
    url.searchParams.set("schema", request.schema);
  }
  return url;
};

const readSheet = async <Fields>(
  request: SheetRequest,
  sheet: string,
  fields: string,
  fieldSchema: z.ZodType<Fields>,
) => {
  const pageSchema = z.object({
    schema: z.string().min(1),
    version: z.string().min(1),
    rows: z.array(z.object({ row_id: rowId, fields: fieldSchema })),
  });
  const url = sheetUrl(request, sheet, fields),
    rows: [id: number, fields: Fields][] = [];
  let previousId = -1;
  let resolvedSchema: string | undefined;
  // Continue through an empty page because providers can cap page size.
  for (;;) {
    // eslint-disable-next-line no-await-in-loop -- The next cursor comes from this response.
    const page = await readJson(url, pageSchema);
    resolvedSchema ??= page.schema;
    if (page.version !== request.version || page.schema !== resolvedSchema) {
      throw new Error(`Source version or schema changed while reading ${url}`);
    }
    for (const row of page.rows) {
      if (row.row_id <= previousId) {
        throw new Error(`Unexpected row order at ${row.row_id} in ${url}`);
      }
      rows.push([row.row_id, row.fields]);
      previousId = row.row_id;
    }
    if (page.rows.length === 0) {
      break;
    }
    url.searchParams.set("after", String(previousId));
  }

  if (rows.length === 0) {
    throw new Error(`Empty resource sheet: ${url}`);
  }
  return { schema: resolvedSchema, rows };
};

const snapshots = await Promise.all(
  providers.map(async ({ api, edition, languages, ...options }) => {
    const { versions } = await readJson(new URL(`${api}/version`), versionList);
    const latest = versions.find(({ names }) => names.includes("latest"));
    if (latest === undefined) {
      throw new Error(`No latest version at ${api}`);
    }

    const locales = await Promise.all(
      languages.map(async (language) => {
        const request = { api, language, version: latest.key, ...options };
        const [jobs, zones] = await Promise.all([
          readSheet(request, "ClassJob", "Name,Role", jobFields),
          readSheet(request, "TerritoryType", "PlaceName.Name", zoneFields),
        ]);
        return {
          language,
          jobs: {
            schema: jobs.schema,
            rows: jobs.rows.map(([id, row]) => ({ id, name: row.Name, role: row.Role })),
          },
          zones: {
            schema: zones.schema,
            rows: zones.rows.map(([id, row]) => ({ id, name: row.PlaceName.fields.Name })),
          },
        };
      }),
    );
    return { edition, api, version: latest.key, locales };
  }),
);

const destination = fileURLToPath(new URL("../src/resources/ffxiv/game-data", import.meta.url));
const temporary = await mkdtemp(`${destination}-`);
try {
  const files = snapshots.flatMap(({ locales, ...source }) =>
    locales.flatMap(({ jobs, zones, ...locale }) => {
      const name = `${source.edition}-${locale.language}.json`;
      return [
        { name: path.join("jobs", name), data: { ...source, ...locale, ...jobs } },
        { name: path.join("zones", name), data: { ...source, ...locale, ...zones } },
      ];
    }),
  );
  await mkdir(path.join(temporary, "jobs"));
  await mkdir(path.join(temporary, "zones"));
  for (const { name, data } of files) {
    // eslint-disable-next-line no-await-in-loop -- Finish each staged write before cleanup can run.
    await writeFile(path.join(temporary, name), `${JSON.stringify(data, null, 2)}\n`);
  }
  // Stage and format every locale before replacing any existing file.
  await promisify(execFile)("vp", ["fmt", ...files.map(({ name }) => path.join(temporary, name))]);
  await mkdir(path.join(destination, "jobs"), { recursive: true });
  await mkdir(path.join(destination, "zones"), { recursive: true });
  for (const { name } of files) {
    // eslint-disable-next-line no-await-in-loop -- Publish files in a predictable order.
    await rename(path.join(temporary, name), path.join(destination, name));
  }
} finally {
  await rm(temporary, { recursive: true, force: true });
}

for (const { edition, version, locales } of snapshots) {
  for (const { language, jobs, zones } of locales) {
    process.stdout.write(
      `${edition}/${language} ${version}: ${jobs.rows.length} jobs, ${zones.rows.length} zones\n`,
    );
  }
}
