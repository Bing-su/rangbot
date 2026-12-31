import { gzipSync } from "node:zlib";

import { buildSync } from "esbuild";
const bundle = buildSync({
  entryPoints: ["src/engine/world/store.mjs"],
  bundle: true,
  minify: true,
  format: "esm",
  write: false,
});
process.stdout.write(gzipSync(bundle.outputFiles[0].contents).length + " bytes gzip\n");
