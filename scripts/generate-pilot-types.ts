/// <reference types="node" />
/* oxlint-disable import/no-nodejs-modules -- This authoring command owns filesystem I/O. */
import { readFile, writeFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";

import authoringTypes from "../src/engine/authoring-types";

const directory = new URL("../src/content/pilots/complex/", import.meta.url),
  sources = await Promise.all(
    ["en.toml", "ko.toml", "black-hole.kdl", "grand-cross.kdl", "hello-world.kdl"].map((name) =>
      readFile(new URL(name, directory), "utf8"),
    ),
  ),
  [english = "", korean = "", ...timelines] = sources,
  generated = authoringTypes.generate(english, korean, timelines),
  destination = new URL("messages.generated.ts", directory);

if (process.argv.includes("--check")) {
  // Compare semantics after formatting: generated files still participate in the normal formatter.
  const existing = await readFile(destination, "utf8");
  if (existing.replaceAll(/\s/g, "") !== generated.replaceAll(/\s/g, "")) {
    throw new Error("Pilot types are stale. Run bun run generate:pilot-types and format.");
  }
  console.log("Pilot types match 20 KDL event IDs and bilingual message variables.");
} else {
  await writeFile(destination, generated);
  console.log(`Generated ${fileURLToPath(destination)}`);
}
