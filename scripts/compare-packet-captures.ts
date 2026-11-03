/// <reference types="node" />
import { Buffer } from "node:buffer";
import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";

import { parse } from "smol-toml";
import { z } from "zod";

const columnHeader = "elapsed_ms\topcode\tpayload_bytes\theader_hex\tpayload_prefix_hex",
  packetLimit = 2048,
  headerSize = 32,
  minimumPrefixSize = 128,
  maximumPrefixSize = 2364,
  prefixSizes = [minimumPrefixSize, 1080, maximumPrefixSize],
  maximumReplayTimestamp = 253_402_300_799_999,
  opcodeOffset = 18,
  profilePacket = z.object({
    opcode: z.int().min(1).max(65_535),
    payload_bytes: z.int().positive(),
  }),
  profileSchema = z
    .strictObject({
      build: z.string().regex(/^\d{4}\.\d{2}\.\d{2}\.\d{4}\.\d{4}$/u),
      packets: z.record(z.string(), profilePacket),
    })
    // The ACT decoder requires a single mapping per opcode, even when sizes differ.
    .refine(({ packets }) => {
      const opcodes = Object.values(packets).map(({ opcode }) => opcode);
      return new Set(opcodes).size === opcodes.length;
    }, "Duplicate opcode in regional profile"),
  replayLocale = z.enum(["en", "fr", "de", "ja", "cn", "ko", "tc"]),
  profileRegions = { CN: "Chinese", Global: "Global", KR: "Korean", TC: "TC" } as const,
  captureMetadata = z.tuple([
    z.literal("# rangbot packet capture v1"),
    z.enum(["# region=CN", "# region=Global", "# region=KR", "# region=TC"]),
    z.string().regex(/^# build=[0-9]{4}\.[0-9]{2}\.[0-9]{2}\.[0-9]{4}\.[0-9]{4}$/u),
    z.string().regex(/^# plugin=[0-9]+(?:\.[0-9]+){1,3}$/u),
    z.enum([
      `# payload_prefix_bytes=${minimumPrefixSize}`,
      "# payload_prefix_bytes=1080",
      `# payload_prefix_bytes=${maximumPrefixSize}`,
    ]),
    z.literal(columnHeader),
  ]),
  regionSourceSchema = z
    .enum(["# region_source=packet", "# region_source=operator", "# region_source=profile"])
    .transform((value) => value.slice("# region_source=".length)),
  unsignedDecimal = z
    .string()
    .regex(/^[0-9]+$/u)
    .transform(Number),
  headerHex = z.string().regex(/^[0-9A-F]{2}(?:-[0-9A-F]{2}){31}$/iu),
  prefixHex = z
    .string()
    .max(maximumPrefixSize * 3 - 1)
    .regex(/^(?:[0-9A-F]{2}(?:-[0-9A-F]{2})*)?$/iu),
  captureRow = z.tuple([
    unsignedDecimal.pipe(z.int().max(maximumReplayTimestamp)),
    unsignedDecimal.pipe(z.int().max(65_535)),
    unsignedDecimal.pipe(z.int().max(2_147_483_615)),
    headerHex,
    prefixHex,
  ]);

interface Observation {
  count: number;
  firstMs: number;
}

const parseRow = (line: string, lineNumber: number, prefixSize: number) => {
  const row = captureRow.safeParse(line.split("\t"));
  if (!row.success) {
    throw new Error(`Invalid capture row at line ${lineNumber}.`);
  }
  const [time, opcode, size, header, prefix] = row.data,
    bytes = Buffer.from(header.replaceAll("-", ""), "hex"),
    captured = prefix.replaceAll("-", "").length / 2;
  if (
    bytes.readUInt32LE(0) !== size + headerSize ||
    bytes.readUInt16LE(opcodeOffset) !== opcode ||
    captured !== Math.min(size, prefixSize)
  ) {
    throw new Error(`Inconsistent packet header or payload prefix at line ${lineNumber}.`);
  }
  return { header, opcode, prefix, size, time };
};

const parseCapture = (source: string) => {
  // Strip only the final newline. A header-only packet ends with an empty TSV field.
  const lines = source
      .replace(/^\uFEFF/u, "")
      .replace(/\r?\n$/u, "")
      .split(/\r?\n/u),
    regionSource = regionSourceSchema.safeParse(lines[5]),
    metadataLines = 6 + Number(regionSource.success),
    metadata = captureMetadata.safeParse([...lines.slice(0, 5), lines[metadataLines - 1]]),
    rows = lines.slice(metadataLines);
  if (!metadata.success || rows.length > packetLimit) {
    throw new Error("Expected a rangbot v1 capture with at most 2,048 packets.");
  }
  const [, region, build, plugin, prefixLimit] = metadata.data,
    prefixSize = Number(prefixLimit.slice("# payload_prefix_bytes=".length)),
    packets = rows.map((line, index) => parseRow(line, index + metadataLines + 1, prefixSize)),
    regression = packets.findIndex(({ time }, index) => time < (packets[index - 1]?.time ?? 0));
  if (regression !== -1) {
    // Equal-time rows retain their capture order; sorting a regression would hide invalid evidence.
    throw new Error(`Capture time regresses at line ${regression + metadataLines + 1}.`);
  }
  return { build, packets, plugin, prefixSize, region, regionSource: regionSource.data };
};

const readCapture = (source: string) => {
  const { build, packets, plugin, prefixSize, region, regionSource } = parseCapture(source),
    hashes = prefixSizes.map((size) => ({ hash: createHash("sha256"), size })),
    observations = new Map<string, Observation>();
  for (const { header, opcode, prefix, size, time } of packets) {
    for (const { hash, size: retained } of hashes) {
      const sharedPrefix = prefix.slice(0, retained * 3 - 1);
      hash.update(`${header.toUpperCase()}\t${sharedPrefix.toUpperCase()}\n`);
    }
    const key = `${opcode}\t${size}`,
      previous = observations.get(key);
    if (previous === undefined) {
      observations.set(key, { count: 1, firstMs: time });
    } else {
      previous.count += 1;
    }
  }
  return {
    build,
    fingerprints: new Map(hashes.map(({ hash, size }) => [size, hash.digest("hex")])),
    observations,
    packetCount: packets.length,
    plugin,
    prefixSize,
    region,
    regionSource,
  };
};

const verifyDistinct = (baseline: Capture, actions: Capture[]) => {
  const captures = [baseline, ...actions],
    copied = captures.some((left, index) =>
      captures.slice(index + 1).some((right) => {
        // Compare the bytes available in both modes. Neither trimming nor re-timing proves independence.
        const sharedSize = Math.min(left.prefixSize, right.prefixSize);
        return left.fingerprints.get(sharedSize) === right.fingerprints.get(sharedSize);
      }),
    );
  if (copied) {
    throw new Error("Candidate comparison requires distinct baseline and action packet captures.");
  }
};

const comparisonHeader = (baseline: Capture, actions: Capture[]): string[] => {
  const metadata = [
    `${baseline.region.slice(2)} ${baseline.build.slice(2)} ${baseline.plugin.slice(2)}`,
    `Baseline packets: ${baseline.packetCount}. Action packets: ${actions.map(({ packetCount }) => packetCount).join(", ")}.`,
  ];
  if ([baseline, ...actions].some(({ regionSource }) => regionSource !== undefined)) {
    metadata.push(
      `Region source: baseline=${baseline.regionSource ?? "unrecorded"}; actions=${actions.map(({ regionSource }) => regionSource ?? "unrecorded").join(", ")}.`,
    );
  }
  metadata.push("opcode\tpayload_bytes\taction_counts\tfirst_seen_ms");
  return metadata;
};

const compareCaptures = (baselineSource: string, actionSources: string[]): string[] => {
  if (actionSources.length < 2) {
    throw new Error("Provide at least two independent action captures.");
  }
  const baseline = readCapture(baselineSource),
    actions = actionSources.map(readCapture),
    first = actions.at(0);
  if (baseline.packetCount === 0 || actions.some(({ packetCount }) => packetCount === 0)) {
    throw new Error("Candidate comparison requires nonempty baseline and action captures.");
  }
  if (
    first === undefined ||
    actions.some(
      ({ build, plugin, region }) =>
        build !== baseline.build || plugin !== baseline.plugin || region !== baseline.region,
    )
  ) {
    throw new Error("Capture region, game build and plugin version must match.");
  }
  verifyDistinct(baseline, actions);

  // Require the same opcode and payload length in every action, with no baseline observations.
  const candidates = [...first.observations.keys()]
    .filter((key) => !baseline.observations.has(key))
    .flatMap((key) => {
      const evidence = actions
        .map(({ observations }) => observations.get(key))
        .filter((entry) => entry !== undefined);
      if (evidence.length !== actions.length) {
        return [];
      }
      const counts = evidence.map(({ count }) => count).join(","),
        firstTimes = evidence.map(({ firstMs }) => firstMs).join(",");
      return [`${key}\t${counts}\t${firstTimes}`];
    });
  return [...comparisonHeader(baseline, actions), ...candidates];
};

type Capture = ReturnType<typeof readCapture>;

const packetCoverage = (samples: Capture[], opcode: number, size: number): string => {
  const key = `${opcode}\t${size}`,
    opcodePrefix = `${opcode}\t`,
    sizes = new Set(
      samples.flatMap(({ observations }) =>
        [...observations.keys()]
          .filter((observed) => observed !== key && observed.startsWith(opcodePrefix))
          .map((observed) => Number(observed.slice(opcodePrefix.length))),
      ),
    ),
    // Matching samples must not hide conflicting lengths from other captures of this build.
    // oxlint-disable-next-line unicorn/no-array-sort -- Sort the fresh copy for stable reporting.
    mismatches = [...sizes].sort((left, right) => left - right).join(", ");
  let status = "unobserved";
  if (samples.some((sample) => sample.prefixSize >= size && sample.observations.has(key))) {
    status = "complete";
  } else if (samples.some((sample) => sample.observations.has(key))) {
    status = "truncated";
  } else if (sizes.size > 0) {
    return `length-mismatch (${mismatches} B)`;
  }
  if (sizes.size > 0) {
    return `${status}; also length-mismatch (${mismatches} B)`;
  }
  return status;
};

const coverageForRegion = (region: string, profile: unknown, samples: Capture[]): string[] => {
  const checked = profileSchema.parse(profile),
    groupLabel = ({ build, plugin }: Capture) => `${build.slice(2)} ${plugin.slice(2)}`,
    groups = new Set(samples.map(groupLabel));
  return [...groups].flatMap((group) => {
    const matching = samples.filter((sample) => groupLabel(sample) === group),
      title = `region=${region} ${group} captures=${matching.length}`,
      headings = [title];
    if (matching.some(({ regionSource }) => regionSource !== undefined)) {
      const confirmed = matching.filter(({ regionSource }) => regionSource === "packet").length,
        labeled = matching.filter(({ regionSource }) => regionSource === "operator").length,
        inferred = matching.filter(({ regionSource }) => regionSource === "profile").length,
        profileSource = inferred > 0 ? `, profile=${inferred}` : "";
      headings.push(
        `Region source: packet=${confirmed}, operator=${labeled}${profileSource}, unrecorded=${matching.length - confirmed - labeled - inferred}.`,
      );
    }
    // Never use a region's current opcode assignments to interpret an unmatched build.
    if (matching[0]?.build !== `# build=${checked.build}`) {
      headings.push(`No exact profile. Configured build: ${checked.build}.`);
      return headings;
    }
    const confirmed = matching.filter(({ regionSource }) => regionSource === "packet"),
      mixed = confirmed.length > 0 && confirmed.length < matching.length,
      packets = Object.entries(checked.packets).map(([name, { opcode, payload_bytes: size }]) => {
        const columns = [name, opcode, size, packetCoverage(matching, opcode, size)];
        // A complete operator-labeled packet must not stand in for a region-confirmed packet.
        if (mixed) {
          columns.push(packetCoverage(confirmed, opcode, size));
        }
        return columns.join("\t");
      }),
      columns = ["packet", "opcode", "expected_bytes", "status"];
    if (mixed) {
      columns.push("packet-confirmed status");
    }
    headings.push(columns.join("\t"), ...packets);
    return headings;
  });
};

const coverage = (profileSource: unknown, sources: string[]): string[] => {
  const profiles = z.record(z.string(), z.unknown()).parse(profileSource),
    samples = sources.map(readCapture);
  return Object.entries(profileRegions).flatMap(([region, profile]) => {
    const matching = samples.filter((sample) => sample.region === `# region=${region}`);
    if (matching.length === 0) {
      return [];
    }
    return coverageForRegion(region, profiles[profile], matching);
  });
};

const runCoverage = async (paths: string[]) => {
  if (paths.length === 0) {
    throw new Error("Usage: bun run coverage:captures <capture.tsv> [...]");
  }
  const table = new URL("../src/Rangbot.Host/Ffxiv/Packets/ffxiv-opcodes.toml", import.meta.url),
    [profileSource, ...sources] = await Promise.all([
      readFile(table, "utf8"),
      ...paths.map(async (path) => readFile(path, "utf8")),
    ]);
  return coverage(parse(profileSource), sources);
};

const runComparison = async (paths: string[]) => {
  if (paths.length < 3) {
    throw new Error(
      "Usage: bun run compare:captures <baseline.tsv> <action1.tsv> <action2.tsv> [...]",
    );
  }
  const [baseline = "", ...actions] = await Promise.all(
    paths.map(async (path) => readFile(path, "utf8")),
  );
  return compareCaptures(baseline, actions);
};

const prepareReplay = (profileSource: unknown, source: string, locale: string) => {
  const profiles = z.record(z.string(), z.unknown()).parse(profileSource),
    sample = parseCapture(source),
    region = Object.entries(profileRegions).find(([name]) => sample.region === `# region=${name}`);
  if (region === undefined) {
    throw new Error("Capture has no recognized region.");
  }
  const profile = profileSchema.parse(profiles[region[1]]);
  if (sample.build !== `# build=${profile.build}`) {
    throw new Error(
      `No exact replay profile for ${sample.region.slice(2)} ${sample.build.slice(2)}.`,
    );
  }

  // CN and KR can share a build and opcode while using different packet layouts.
  const keys = new Set(
      Object.values(profile.packets).map(
        ({ opcode, payload_bytes }) => `${opcode}\t${payload_bytes}`,
      ),
    ),
    opcodes = new Set(Object.values(profile.packets).map(({ opcode }) => opcode)),
    skipped = { lengthMismatch: 0, truncated: 0, unknownOpcode: 0 },
    packets = sample.packets.filter(({ opcode, size }) => {
      if (!opcodes.has(opcode)) {
        skipped.unknownOpcode += 1;
      } else if (!keys.has(`${opcode}\t${size}`)) {
        skipped.lengthMismatch += 1;
      } else if (size > sample.prefixSize) {
        // Report truncation only when retaining more bytes would make the packet replayable.
        skipped.truncated += 1;
      } else {
        return true;
      }
      return false;
    }),
    request = {
      Build: profile.build,
      Locale: replayLocale.parse(locale),
      Packets: packets.map(({ header, prefix, time }) => ({
        Hex: (header + prefix).replaceAll("-", ""),
        Time: time,
      })),
      Region: region[1],
    };
  return { regionSource: sample.regionSource ?? "unrecorded", request, skipped };
};

const runReplay = async (paths: string[]) => {
  const capture = paths.at(0),
    locale = paths.at(1);
  if (paths.length !== 2 || capture === undefined || locale === undefined) {
    throw new Error("Usage: bun run replay:captures <capture.tsv> <game-locale>");
  }
  const table = new URL("../src/Rangbot.Host/Ffxiv/Packets/ffxiv-opcodes.toml", import.meta.url),
    [profile, source] = await Promise.all([readFile(table, "utf8"), readFile(capture, "utf8")]),
    { regionSource, request, skipped } = prepareReplay(parse(profile), source, locale),
    project = fileURLToPath(new URL("packet-replay/PacketReplay.csproj", import.meta.url)),
    result = spawnSync("dotnet", ["run", "--project", project, "--verbosity", "quiet"], {
      input: JSON.stringify(request),
      stdio: ["pipe", "inherit", "inherit"],
    });
  if (result.status !== 0) {
    throw new Error("Packet decoder replay failed.", { cause: result.error });
  }
  process.stderr.write(
    `Submitted ${request.Packets.length} packets; skipped ${skipped.unknownOpcode} unknown opcode, ${skipped.lengthMismatch} length mismatch, ${skipped.truncated} truncated. Region source: ${regionSource}.\n`,
  );
  return [];
};

const run = async (paths: string[]) => {
  if (paths.at(0) === "--coverage") {
    return runCoverage(paths.slice(1));
  }
  if (paths.at(0) === "--replay") {
    return runReplay(paths.slice(1));
  }
  return runComparison(paths);
};

if (import.meta.main) {
  const report = await run(process.argv.slice(2));
  if (report.length > 0) {
    process.stdout.write(report.join("\n") + "\n");
  }
}

const packetCaptures = { compareCaptures, coverage, prepareReplay };
export { packetCaptures };
