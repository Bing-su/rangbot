import { readFileSync, readdirSync } from "node:fs";
import { createServer } from "node:http";
import path from "node:path";
import { parseArgs } from "node:util";
import { gzipSync } from "node:zlib";

import { chromium } from "@playwright/test";
import { median } from "es-toolkit";
import { sortBy } from "es-toolkit/compat";

const mime = new Map<string, string>([
  [".html", "text/html; charset=utf-8"],
  [".js", "text/javascript; charset=utf-8"],
  [".css", "text/css; charset=utf-8"],
  [".svg", "image/svg+xml"],
  [".woff2", "font/woff2"],
  [".webm", "video/webm"],
]);

function readBuild(directory: string) {
  const assets = new Map<string, Buffer>();
  let bytes = 0;
  let gzipBytes = 0;
  let jsBytes = 0;
  let jsGzipBytes = 0;
  for (const entry of readdirSync(directory, { recursive: true, withFileTypes: true })) {
    if (!entry.isFile()) {
      continue;
    }
    const file = path.join(entry.parentPath, entry.name);
    const body = readFileSync(file);
    const compressed = gzipSync(body).length;
    bytes += body.length;
    gzipBytes += compressed;
    if (entry.name.endsWith(".js")) {
      jsBytes += body.length;
      jsGzipBytes += compressed;
    }
    assets.set("/" + path.relative(directory, file).split(path.sep).join("/"), body);
  }
  if (!assets.has("/index.html")) {
    throw new Error("Missing index.html in " + directory);
  }
  return { assets, bytes, gzipBytes, jsBytes, jsGzipBytes };
}

async function serveBuild(directory: string) {
  const { assets, ...sizes } = readBuild(directory);
  const server = createServer((request, response) => {
    const url = new URL(request.url ?? "/", "http://localhost");
    const name = url.pathname === "/" ? "/index.html" : url.pathname;
    const body = assets.get(name);
    response.writeHead(body === undefined ? 404 : 200, {
      "Content-Type": mime.get(path.extname(name)) ?? "application/octet-stream",
      "Cache-Control": "no-store",
    });
    response.end(body);
  });
  await new Promise<void>((resolve, reject) => {
    server.once("error", reject);
    server.listen(0, "127.0.0.1", resolve);
  });
  const address = server.address();
  if (!(address instanceof Object)) {
    throw new Error("Missing local port");
  }
  return {
    url: `http://127.0.0.1:${address.port}`,
    server,
    sizes,
  };
}

async function measure(url: string) {
  const browser = await chromium.launch();
  try {
    const page = await browser.newPage({ locale: "en-US" });
    await page.addInitScript(() => {
      const observer = new MutationObserver(() => {
        const tab = document.querySelector('[role="tab"][aria-selected="true"]');
        if (tab?.textContent.trim() !== "Encounter" || tab.getBoundingClientRect().width === 0) {
          return;
        }
        observer.disconnect();
        performance.mark("encounter-tab-ready");
      });
      observer.observe(document, { subtree: true, childList: true, attributes: true });
    });
    const errors: string[] = [];
    page.on("pageerror", (error) => errors.push(error.message));
    await page.goto(url);
    await page.waitForFunction(
      () => performance.getEntriesByName("encounter-tab-ready").length > 0,
    );
    if (errors.length > 0) {
      throw new Error(errors.join("\n"));
    }
    const ms = await page.evaluate(
      () => performance.getEntriesByName("encounter-tab-ready")[0]?.startTime,
    );
    if (ms === undefined) {
      throw new Error("Missing startup measurement");
    }
    return { ms, chromium: browser.version() };
  } finally {
    await browser.close();
  }
}

type Build = Awaited<ReturnType<typeof serveBuild>>;

async function runSamples(variants: { baseline: Build; precompiled: Build }) {
  const baseline: number[] = [];
  const precompiled: number[] = [];
  const samples = { baseline, precompiled };
  let version = "";
  // Warm the server/OS once per side. Each navigation still starts a fresh Chromium process.
  for (let pair = 0; pair <= 20; pair += 1) {
    const order =
      pair % 2 === 0
        ? (["baseline", "precompiled"] as const)
        : (["precompiled", "baseline"] as const);
    for (const name of order) {
      // oxlint-disable-next-line no-await-in-loop -- Concurrent browsers would contend for the same CPU.
      const sample = await measure(variants[name].url);
      version = sample.chromium;
      if (pair > 0) {
        samples[name].push(sample.ms);
      }
    }
  }
  const results = Object.entries(variants).map(([name, build]) => {
    const timings = name === "baseline" ? samples.baseline : samples.precompiled;
    const sorted = sortBy(timings);
    return {
      name,
      sizes: build.sizes,
      medianMs: median(sorted),
      p90Ms: sorted[Math.ceil(sorted.length * 0.9) - 1],
      samplesMs: timings,
    };
  });
  process.stdout.write(JSON.stringify({ chromium: version, results }, null, 2) + "\n");
}

async function compare(first: string, second: string) {
  const baseline = await serveBuild(first);
  try {
    const precompiled = await serveBuild(second);
    try {
      await runSamples({ baseline, precompiled });
    } finally {
      precompiled.server.close();
    }
  } finally {
    baseline.server.close();
  }
}

const { positionals } = parseArgs({ allowPositionals: true });
const [baseline, precompiled] = positionals;
if (baseline === undefined || precompiled === undefined || positionals.length !== 2) {
  throw new Error(
    "Usage: bun scripts/compare-content-startup.ts <baseline-dist> <precompiled-dist>",
  );
}
await compare(baseline, precompiled);
