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
import { parseArgs } from "node:util";

import { zipSync } from "fflate";
import { z } from "zod";

const root = fileURLToPath(new URL("../", import.meta.url));
const actProject = "dotnet/Rangbot.ActPlugin/Rangbot.ActPlugin.csproj";
const buildProperties = z.object({
  Properties: z.object({
    PkgAdvancedCombatTracker: z.string().min(1),
    PkgMicrosoft_Web_WebView2: z.string().min(1),
  }),
});
const commitHash = z.union([z.hash("sha1"), z.hash("sha256")]);
const releaseTagPattern = /^v([0-9]{4})\.([0-9]{2})\.([0-9]{2})(?:\.([1-9][0-9]{0,4}))?$/;

type PackageIdentity = {
  revision: string;
  version?: string;
  fileVersion?: string;
};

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
    if (captureOutput && result.stdout !== "") {
      process.stderr.write(result.stdout);
    }
    throw new Error(`${command} ${args.join(" ")} failed (${result.signal ?? result.status}).`);
  }
  return captureOutput ? result.stdout.trim() : "";
}

function readPackageIdentity(tag: string | undefined): PackageIdentity {
  const revision = commitHash.parse(run("git", ["rev-parse", "HEAD"], true));
  if (tag === undefined) {
    return { revision };
  }

  const match = releaseTagPattern.exec(tag);
  if (match === null) {
    throw new Error(`Invalid release tag ${tag}: expected vYYYY.MM.DD[.N].`);
  }
  const [, year, month, day, hotfix] = match;
  if (year === "0000" || !z.iso.date().safeParse(`${year}-${month}-${day}`).success) {
    throw new Error(`Invalid release date in ${tag}.`);
  }
  if (hotfix !== undefined && Number(hotfix) > 65535) {
    throw new Error(`Release revision in ${tag} exceeds the Windows file version limit.`);
  }

  const tagRevision = run("git", ["rev-parse", "--verify", `refs/tags/${tag}^{commit}`], true);
  if (tagRevision !== revision) {
    throw new Error(`Release tag ${tag} must point to HEAD.`);
  }
  if (run("git", ["status", "--porcelain=v1", "--untracked-files=all"], true) !== "") {
    throw new Error(`Release tag ${tag} requires a clean checkout.`);
  }
  return {
    revision,
    version: tag.slice(1),
    fileVersion: `${year}.${month}.${day}.${hotfix ?? "0"}`,
  };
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
  for (const name of ["LICENSE.txt", "NOTICE.txt"]) {
    files.set(`licenses/webview2-${name}`, readFileSync(path.join(webViewPackage, name)));
  }
  return files;
}

function sha256(bytes: Uint8Array) {
  return createHash("sha256").update(bytes).digest("hex");
}

function compilePayload(staging: string, identity: PackageIdentity) {
  const web = path.join(staging, "web");
  const build = path.join(staging, "build");
  const buildArgs = [
    "build",
    actProject,
    "--output",
    build,
    // A property query alone evaluates the project without building it.
    "-target:Build",
    "-getProperty:PkgAdvancedCombatTracker,PkgMicrosoft_Web_WebView2",
    "-property:Configuration=Release",
    `-property:ArtifactsPath=${path.join(staging, "dotnet")}`,
    `-property:RangbotWebRoot=${web}`,
    `-property:InformationalVersion=${identity.version ?? `dev+${identity.revision}`}`,
    "-property:IncludeSourceRevisionInInformationalVersion=false",
  ];
  if (identity.fileVersion !== undefined) {
    buildArgs.push(`-property:FileVersion=${identity.fileVersion}`);
  }
  run(process.execPath, ["run", "build", "--outDir", web]);
  const metadata = run("dotnet", buildArgs, true);
  const { Properties: properties } = buildProperties.parse(JSON.parse(metadata));
  return {
    payload: readPayload(build, properties.PkgMicrosoft_Web_WebView2),
    // NuGet names the final directory of the package path after its resolved version.
    actReferenceVersion: path.basename(properties.PkgAdvancedCombatTracker),
  };
}

function writeArchive(staging: string, archivePath: string, identity: PackageIdentity) {
  const { revision, version } = identity;
  const { payload, actReferenceVersion } = compilePayload(staging, identity);
  const entries = [...payload];
  entries.sort(([left], [right]) => left.localeCompare(right, "en"));
  const files = entries.map(([name, bytes]) => ({ path: name, sha256: sha256(bytes) }));
  const manifest = { version, revision, actReferenceVersion, files };
  const zip = zipSync({
    ...Object.fromEntries(entries),
    "manifest.json": Buffer.from(`${JSON.stringify(manifest, null, 2)}\n`),
  });

  const checksum = `${sha256(zip)}  ${path.basename(archivePath)}`;
  mkdirSync(path.dirname(archivePath));
  writeFileSync(archivePath, zip);
  writeFileSync(`${archivePath}.sha256`, `${checksum}\n`);
  return checksum;
}

function packageWindows(tag: string | undefined) {
  const identity = readPackageIdentity(tag);
  const label = identity.version ?? identity.revision;
  const archive = `rangbot-${label}.zip`;
  const outputRoot = path.join(root, "artifacts", "windows");
  const output = path.join(outputRoot, label);
  if (existsSync(output)) {
    throw new Error(`Output already exists: ${output}`);
  }

  mkdirSync(outputRoot, { recursive: true });
  const staging = mkdtempSync(path.join(outputRoot, ".package-"));
  try {
    const result = path.join(staging, "result");
    const checksum = writeArchive(staging, path.join(result, archive), identity);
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
  const { values } = parseArgs({ options: { release: { type: "string", multiple: true } } });
  const releaseTags = values.release ?? [];
  if (releaseTags.length > 1) {
    throw new Error("Specify --release only once.");
  }
  packageWindows(releaseTags[0]);
} catch (error) {
  const message = error instanceof Error ? error.message : String(error);
  process.stderr.write(`Windows package failed: ${message}\n`);
  process.exitCode = 1;
}
