import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import {
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  readdirSync,
  renameSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { zipSync } from "fflate";
import { z } from "zod";

const root = fileURLToPath(new URL("../", import.meta.url));
const actProject = "dotnet/Rangbot.ActPlugin/Rangbot.ActPlugin.csproj";
const buildProperties = z.object({
  Properties: z.object({
    ActReferenceVersion: z.string().min(1),
    PkgMicrosoft_Web_WebView2: z.string().min(1),
  }),
});

function run(command: string, args: string[], captureOutput = false) {
  const result = spawnSync(command, args, {
    cwd: root,
    encoding: "utf8",
    stdio: ["inherit", captureOutput ? "pipe" : "inherit", "inherit"],
  });
  if (result.error) {
    throw result.error;
  }
  if (result.status !== 0) {
    throw new Error(`${command} ${args.join(" ")} failed (${result.signal ?? result.status}).`);
  }
  return captureOutput ? result.stdout.trim() : "";
}

function addDirectory(files: Map<string, Uint8Array>, directory: string, prefix: string) {
  for (const entry of readdirSync(directory, { recursive: true, withFileTypes: true })) {
    if (entry.isFile()) {
      const source = path.join(entry.parentPath, entry.name);
      const entryPath = path.relative(directory, source).split(path.sep).join("/");
      files.set(`${prefix}/${entryPath}`, readFileSync(source));
    }
  }
}

function readPayload(build: string, webViewPackage: string) {
  // ACT's plugin picker needs a single root DLL. WebView2 resolves native loaders beside Core.
  const files = new Map<string, Uint8Array>([
    ["Rangbot.ActPlugin.dll", readFileSync(path.join(build, "Rangbot.ActPlugin.dll"))],
    ["LICENSE.md", readFileSync(path.join(root, "LICENSE.md"))],
  ]);
  const webViewFiles = [
    "Microsoft.Web.WebView2.Core.dll",
    "Microsoft.Web.WebView2.WinForms.dll",
    "runtimes/win-x64/native/WebView2Loader.dll",
    "runtimes/win-x86/native/WebView2Loader.dll",
    "runtimes/win-arm64/native/WebView2Loader.dll",
  ];
  for (const file of webViewFiles) {
    files.set(`webview2/${file}`, readFileSync(path.join(build, file)));
  }

  addDirectory(files, path.join(build, "web"), "web");
  if (!files.has("web/index.html")) {
    throw new Error("Missing web application.");
  }
  addDirectory(files, path.join(root, "docs", "licenses"), "licenses");
  files.set(
    "licenses/webview2-LICENSE.txt",
    readFileSync(path.join(webViewPackage, "LICENSE.txt")),
  );
  files.set("licenses/webview2-NOTICE.txt", readFileSync(path.join(webViewPackage, "NOTICE.txt")));
  return files;
}

function sha256(bytes: Uint8Array) {
  return createHash("sha256").update(bytes).digest("hex");
}

function compilePayload(staging: string) {
  const web = path.join(staging, "web");
  const build = path.join(staging, "build");
  const msbuildArgs = [
    "-property:Configuration=Release",
    `-property:ArtifactsPath=${path.join(staging, "dotnet")}`,
    `-property:RangbotWebRoot=${web}`,
  ];
  run(process.execPath, ["run", "build", "--outDir", web]);
  run("dotnet", ["build", actProject, "--output", build, ...msbuildArgs]);
  const metadata = run(
    "dotnet",
    [
      "msbuild",
      actProject,
      "-getProperty:ActReferenceVersion,PkgMicrosoft_Web_WebView2",
      ...msbuildArgs,
    ],
    true,
  );
  const { Properties: properties } = buildProperties.parse(JSON.parse(metadata));
  return {
    payload: readPayload(build, properties.PkgMicrosoft_Web_WebView2),
    actReferenceVersion: properties.ActReferenceVersion,
  };
}

function writeArchive(staging: string, revision: string) {
  const { payload, actReferenceVersion } = compilePayload(staging);
  const entries = [...payload];
  entries.sort(([left], [right]) => left.localeCompare(right, "en"));
  const files = entries.map(([name, bytes]) => ({ path: name, sha256: sha256(bytes) }));
  const manifest = { revision, actReferenceVersion, files };
  const zip = zipSync({
    ...Object.fromEntries(entries),
    "manifest.json": Buffer.from(`${JSON.stringify(manifest, null, 2)}\n`),
  });

  const result = path.join(staging, "result");
  mkdirSync(result);
  const archive = `rangbot-${revision}.zip`;
  const checksum = `${sha256(zip)}  ${archive}`;
  writeFileSync(path.join(result, archive), zip);
  writeFileSync(path.join(result, `${archive}.sha256`), `${checksum}\n`);
  return { result, archive, checksum };
}

function packageWindows() {
  const revision = z
    .union([z.hash("sha1"), z.hash("sha256")])
    .parse(run("git", ["rev-parse", "HEAD"], true));
  const outputRoot = path.join(root, "artifacts", "windows");
  const output = path.join(outputRoot, revision);
  if (existsSync(output)) {
    throw new Error(`Output already exists: ${output}`);
  }

  mkdirSync(outputRoot, { recursive: true });
  const staging = mkdtempSync(path.join(outputRoot, ".package-"));
  try {
    const { result, archive, checksum } = writeArchive(staging, revision);
    renameSync(result, output);
    process.stdout.write(`${checksum}\n${path.join(output, archive)}\n`);
  } finally {
    try {
      rmSync(staging, { recursive: true });
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      process.stderr.write(`Could not remove package staging at ${staging}: ${message}\n`);
    }
  }
}

try {
  packageWindows();
} catch (error) {
  const message = error instanceof Error ? error.message : String(error);
  process.stderr.write(`Windows package failed: ${message}\n`);
  process.exitCode = 1;
}
