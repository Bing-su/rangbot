import { createHash } from "node:crypto";

import { loadEncounterAssets } from "$src/content/encounter-assets";
import { readGlobalCatalogs } from "$src/content/global/messages";
import { readCatalogs } from "$src/engine/content-catalog";
import { expect, it } from "vite-plus/test";

import { compileContent } from "./compile-content";

const sources = import.meta.glob<string>(
  "../content/encounters/**/{en.toml,ko.toml,timeline.kdl}",
  {
    eager: true,
    query: "?raw",
    import: "default",
  },
);
const directories = Object.keys(import.meta.glob("../content/encounters/**/encounter.ts")).map(
  (file) => file.slice(0, file.lastIndexOf("/")),
);

it.skipIf(import.meta.env.MODE !== "test").each(directories)(
  "loads the same catalogs, parameters and timeline plan with a source hash for %s",
  (path) => {
    const directory = path.replace("../content/", "./");
    const en = sources[path + "/en.toml"],
      ko = sources[path + "/ko.toml"];
    if (en === undefined || ko === undefined) {
      throw new Error("Missing catalogs in " + path);
    }
    const source = sources[path + "/timeline.kdl"];
    const expected = compileContent(readCatalogs({ en, ko }), readGlobalCatalogs(), source);
    const actual = loadEncounterAssets(directory);
    expect(actual.catalogs).toEqual(expected.catalogs);
    expect(actual.messageContract).toEqual(expected.messageContract);
    expect(actual.timeline?.plan).toEqual(expected.timeline?.plan);
    expect(actual.timeline?.source).toEqual(
      source === undefined
        ? undefined
        : { sha256: createHash("sha256").update(source).digest("hex") },
    );
  },
  5000,
);
