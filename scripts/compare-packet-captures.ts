/// <reference types="node" />
import { Buffer } from "node:buffer";
import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { readFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";

import { parse } from "smol-toml";
import { z } from "zod";

const headerSize = 32,
  maximumPrefixSize = 2364,
  prefixSizes = [128, 1080, maximumPrefixSize],
  maximumReplayTimestamp = 253_402_300_799_999,
  buildId = z.string().regex(/^\d{4}\.\d{2}\.\d{2}\.\d{4}\.\d{4}$/u),
  opcodeSchema = z.int().min(1).max(65_535),
  unsignedDecimal = z
    .string()
    .regex(/^[0-9]+$/u)
    .transform(Number),
  profileSchema = z
    .strictObject({
      build: buildId,
      packets: z.record(
        z.string(),
        z.strictObject({ opcode: opcodeSchema, minimum_payload_bytes: z.int().positive() }),
      ),
    })
    .refine(({ packets }) => {
      // A decoder cannot select two layouts for the same opcode in one region.
      const opcodes = Object.values(packets).map(({ opcode }) => opcode);
      return new Set(opcodes).size === opcodes.length;
    }, "Duplicate opcode in regional profile"),
  replayLocale = z.enum(["en", "fr", "de", "ja", "cn", "ko", "tc"]),
  regionSchema = z.enum(["Chinese", "Global", "Korean", "TC"]),
  captureSchema = z.strictObject({
    format_version: z.literal(1),
    kind: z.literal("packet_capture"),
    source: z.strictObject({
      region: regionSchema,
      build: buildId,
      plugin_version: z.string().regex(/^[0-9]+(?:\.[0-9]+){1,3}$/u),
      region_source: z.enum(["packet", "operator", "profile"]),
    }),
    payload_prefix_bytes: z.literal([128, 1080, 2364]),
    packets: z
      .array(
        z.strictObject({
          elapsed_ms: z.int().min(0).max(maximumReplayTimestamp),
          opcode: z.int().min(0).max(65_535),
          payload_bytes: z.int().min(0).max(2_147_483_615),
          header_hex: z.string().regex(/^[0-9A-F]{2}(?:-[0-9A-F]{2}){31}$/iu),
          payload_prefix_hex: z
            .string()
            .max(maximumPrefixSize * 3 - 1)
            .regex(/^(?:[0-9A-F]{2}(?:-[0-9A-F]{2})*)?$/iu),
        }),
      )
      .max(2048),
  });

const parseCapture = (source: string) => {
  const document = captureSchema.parse(JSON.parse(source.replace(/^\uFEFF/u, ""))),
    packets = document.packets.map((packet, index) => {
      const {
          elapsed_ms: time,
          opcode,
          payload_bytes: size,
          header_hex: header,
          payload_prefix_hex: prefix,
        } = packet,
        bytes = Buffer.from(header.replaceAll("-", ""), "hex"),
        captured = prefix.replaceAll("-", "").length / 2;
      if (
        bytes.readUInt32LE(0) !== size + headerSize ||
        bytes.readUInt16LE(18) !== opcode ||
        captured !== Math.min(size, document.payload_prefix_bytes)
      ) {
        throw new Error(`Inconsistent packet header or payload prefix at packet ${index + 1}.`);
      }
      if (time < (document.packets[index - 1]?.elapsed_ms ?? 0)) {
        // Equal-time packets retain their input order; sorting would hide invalid evidence.
        throw new Error(`Capture time regresses at packet ${index + 1}.`);
      }
      return { header, opcode, prefix, size, time };
    });
  return { source: document.source, packets, prefixSize: document.payload_prefix_bytes };
};

interface Observation {
  count: number;
  firstMs: number;
}
const readCapture = (source: string) => {
  const sample = parseCapture(source),
    hashes = prefixSizes.map((size) => ({ hash: createHash("sha256"), size })),
    observations = new Map<string, Observation>();
  for (const { header, opcode, prefix, size, time } of sample.packets) {
    for (const { hash, size: retained } of hashes) {
      hash.update(`${header.toUpperCase()}\t${prefix.slice(0, retained * 3 - 1).toUpperCase()}\n`);
    }
    const key = `${opcode}:${size}`,
      previous = observations.get(key);
    if (previous === undefined) {
      observations.set(key, { count: 1, firstMs: time });
    } else {
      previous.count += 1;
    }
  }
  return {
    source: sample.source,
    prefixSize: sample.prefixSize,
    packetCount: sample.packets.length,
    fingerprints: new Map(hashes.map(({ hash, size }) => [size, hash.digest("hex")])),
    observations,
  };
};
type Capture = ReturnType<typeof readCapture>;

const compareCaptures = (baselineSource: string, actionSources: string[]) => {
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
      ({ source }) =>
        source.build !== baseline.source.build ||
        source.region !== baseline.source.region ||
        source.plugin_version !== baseline.source.plugin_version,
    )
  ) {
    throw new Error("Capture region, game build and plugin version must match.");
  }
  const captures = [baseline, ...actions];
  if (
    captures.some((left, index) =>
      captures.slice(index + 1).some((right) => {
        // Reformatting, retiming or retaining a longer prefix does not establish independence.
        const sharedSize = Math.min(left.prefixSize, right.prefixSize);
        return left.fingerprints.get(sharedSize) === right.fingerprints.get(sharedSize);
      }),
    )
  ) {
    throw new Error("Candidate comparison requires distinct baseline and action packet captures.");
  }
  const packets = [...first.observations.keys()]
    .filter((key) => !baseline.observations.has(key))
    .flatMap((key) => {
      const evidence = actions
        .map(({ observations }) => observations.get(key))
        .filter((entry) => entry !== undefined);
      if (evidence.length !== actions.length) {
        return [];
      }
      const [opcode, payload_bytes] = key.split(":").map(Number);
      return [
        {
          opcode,
          payload_bytes,
          action_counts: evidence.map(({ count }) => count),
          first_seen_ms: evidence.map(({ firstMs }) => firstMs),
        },
      ];
    });
  return {
    format_version: 1,
    kind: "capture_comparison",
    baseline: { source: baseline.source, packet_count: baseline.packetCount },
    actions: actions.map(({ source, packetCount }) => ({ source, packet_count: packetCount })),
    packets,
  };
};

const packetCoverage = (samples: Capture[], opcode: number, minimum: number) => {
  const opcodePrefix = `${opcode}:`,
    sizes = new Set(
      samples.flatMap(({ observations }) =>
        [...observations.keys()]
          .filter((observed) => observed.startsWith(opcodePrefix))
          .map((observed) => Number(observed.slice(opcodePrefix.length))),
      ),
    );
  let status = "unobserved";
  if (
    samples.some(
      (sample) =>
        sample.prefixSize >= minimum &&
        [...sample.observations.keys()].some(
          (key) =>
            key.startsWith(opcodePrefix) && Number(key.slice(opcodePrefix.length)) >= minimum,
        ),
    )
  ) {
    status = "complete";
  } else if ([...sizes].some((size) => size >= minimum)) {
    status = "truncated";
  } else if (sizes.size > 0) {
    status = "length_mismatch";
  }
  // Extra trailing bytes are readable; retain only lengths below the required prefix as mismatches.
  const mismatched_bytes = [...sizes].filter((size) => size < minimum);
  mismatched_bytes.sort((left, right) => left - right);
  return { status, mismatched_bytes };
};

const coverage = (profileSource: unknown, sources: string[]) => {
  const profiles = z.record(z.string(), z.unknown()).parse(profileSource),
    samples = sources.map(readCapture),
    groups = regionSchema.options.flatMap((region) => {
      const regional = samples.filter((sample) => sample.source.region === region);
      if (regional.length === 0) {
        return [];
      }
      const profile = profileSchema.parse(profiles[region]),
        keys = new Set(regional.map(({ source }) => `${source.build}:${source.plugin_version}`));
      return [...keys].map((key) => {
        const matching = regional.filter(
            ({ source }) => `${source.build}:${source.plugin_version}` === key,
          ),
          sample = matching[0];
        if (sample === undefined) {
          throw new Error("Missing capture group.");
        }
        const confirmed = matching.filter(({ source }) => source.region_source === "packet"),
          profileMatched = sample.source.build === profile.build;
        return {
          region,
          build: sample.source.build,
          plugin_version: sample.source.plugin_version,
          capture_count: matching.length,
          configured_build: profile.build,
          profile_matched: profileMatched,
          region_sources: {
            packet: confirmed.length,
            operator: matching.filter(({ source }) => source.region_source === "operator").length,
            profile: matching.filter(({ source }) => source.region_source === "profile").length,
          },
          packets: profileMatched
            ? Object.entries(profile.packets).map(([name, { opcode, minimum_payload_bytes }]) => ({
                name,
                opcode,
                minimum_bytes: minimum_payload_bytes,
                coverage: packetCoverage(matching, opcode, minimum_payload_bytes),
                packet_confirmed_coverage:
                  confirmed.length === 0
                    ? null
                    : packetCoverage(confirmed, opcode, minimum_payload_bytes),
              }))
            : [],
        };
      });
    });
  return { format_version: 1, kind: "capture_coverage", groups };
};

const inspection = (
  source: ReturnType<typeof parseCapture>["source"],
  kind: string,
  opcode: number,
) => ({ format_version: 1, kind, source, opcode });
const inspectSingleMapEffect = (text: string, opcode: number) => {
  const { source, packets } = parseCapture(text);
  return {
    ...inspection(source, "map_effect_inspection", opcode),
    minimum_bytes: 9,
    packets: packets
      .filter((packet) => packet.opcode === opcode)
      .map(({ prefix, size, time }) => {
        const bytes = Buffer.from(prefix.replaceAll("-", ""), "hex");
        return {
          elapsed_ms: time,
          payload_bytes: size,
          instance: bytes.length >= 9 && bytes.readUInt32LE(0) !== 0 ? bytes.readUInt32LE(0) : null,
          flags: bytes.length >= 9 ? bytes.readUInt32LE(4) : null,
          location: bytes.length >= 9 ? bytes.readUInt8(8) : null,
        };
      }),
  };
};

// Match the packed world coordinate conversion for lines 263 and 264.
const packedCoordinate = (word: number) =>
  Number(Math.fround(word * 3.0518043 * 0.0099999998 - 1000).toFixed(3));
const inspectActorCast = (text: string, opcode: number) => {
  const { source, packets } = parseCapture(text);
  return {
    ...inspection(source, "actor_cast_inspection", opcode),
    minimum_bytes: 30,
    packets: packets
      .filter((packet) => packet.opcode === opcode)
      .map(({ prefix, size, time }) => {
        let fields = null;
        if (Math.min(size, (prefix.length + 1) / 3) >= 30) {
          const bytes = Buffer.from(prefix.replaceAll("-", ""), "hex"),
            float = bytes.readFloatLE(16);
          fields = {
            action: bytes.readUInt16LE(0),
            heading_hex: bytes.subarray(16, 20).toString("hex").toUpperCase(),
            packed_rad: Number(
              (bytes.readUInt16LE(16) * 0.009587526 * 0.0099999998 - Math.PI).toFixed(6),
            ),
            float_rad: Number.isFinite(float) ? float : null,
            x: packedCoordinate(bytes.readUInt16LE(24)),
            y: packedCoordinate(bytes.readUInt16LE(28)),
            z: packedCoordinate(bytes.readUInt16LE(26)),
          };
        }
        return { elapsed_ms: time, payload_bytes: size, fields };
      }),
  };
};

const abilityExtraAoeSlots = z.literal([8, 16, 24, 32]);
const inspectAbilityExtraAoe = (
  text: string,
  opcode: number,
  slots: z.infer<typeof abilityExtraAoeSlots>,
) => {
  const { source, packets } = parseCapture(text),
    windowOffset = 48 + 72 * slots;
  return {
    ...inspection(source, "ability_extra_aoe_inspection", opcode),
    slots,
    payload_offset: windowOffset,
    reader_minimum_bytes: windowOffset + 6,
    producer_bytes: windowOffset + 12,
    packets: packets
      .filter((packet) => packet.opcode === opcode)
      .map(({ prefix, size, time }) => {
        const bytes = Buffer.from(prefix.replaceAll("-", ""), "hex"),
          available = bytes.length >= windowOffset + 6;
        return {
          elapsed_ms: time,
          payload_bytes: size,
          captured_bytes: bytes.length,
          window_hex: available
            ? bytes
                .subarray(windowOffset, windowOffset + 6)
                .toString("hex")
                .toUpperCase()
            : null,
          x_candidate: available ? packedCoordinate(bytes.readUInt16LE(windowOffset)) : null,
          y_candidate: available ? packedCoordinate(bytes.readUInt16LE(windowOffset + 4)) : null,
          z_candidate: available ? packedCoordinate(bytes.readUInt16LE(windowOffset + 2)) : null,
        };
      }),
  };
};

const prepareReplay = (profileSource: unknown, source: string, locale: string) => {
  const profiles = z.record(z.string(), z.unknown()).parse(profileSource),
    sample = parseCapture(source),
    profile = profileSchema.parse(profiles[sample.source.region]);
  if (sample.source.build !== profile.build) {
    throw new Error(`No exact replay profile for ${sample.source.region} ${sample.source.build}.`);
  }
  const minimums = new Map(
      Object.values(profile.packets).map(({ opcode, minimum_payload_bytes }) => [
        opcode,
        minimum_payload_bytes,
      ]),
    ),
    skipped = { lengthMismatch: 0, truncated: 0, unknownOpcode: 0 },
    packets = sample.packets.filter(({ opcode, size }) => {
      const minimum = minimums.get(opcode);
      if (minimum === undefined) {
        skipped.unknownOpcode += 1;
      } else if (size < minimum) {
        skipped.lengthMismatch += 1;
      } else if (minimum > sample.prefixSize) {
        skipped.truncated += 1;
      } else {
        return true;
      }
      return false;
    });
  return {
    regionSource: sample.source.region_source,
    skipped,
    request: {
      Build: profile.build,
      Locale: replayLocale.parse(locale),
      Region: sample.source.region,
      Packets: packets.map(({ header, prefix, time }) => ({
        Hex: (header + prefix).replaceAll("-", ""),
        Time: time,
      })),
    },
  };
};

const readProfiles = async () =>
  parse(
    await readFile(
      new URL("../src/Rangbot.Host/Ffxiv/Packets/ffxiv-opcodes.toml", import.meta.url),
      "utf8",
    ),
  );
const runReplay = async (paths: string[]) => {
  const [capture, locale] = paths;
  if (paths.length !== 2 || capture === undefined || locale === undefined) {
    throw new Error("Usage: bun run replay:captures <capture.json> <game-locale>");
  }
  const { regionSource, request, skipped } = prepareReplay(
      await readProfiles(),
      await readFile(capture, "utf8"),
      locale,
    ),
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
};

const runCoverage = async (paths: string[]) => {
  if (paths.length === 0) {
    throw new Error("Usage: bun run coverage:captures <capture.json> [...]");
  }
  return coverage(
    await readProfiles(),
    await Promise.all(paths.map(async (path) => readFile(path, "utf8"))),
  );
};

const run = async (paths: string[]) => {
  if (paths[0] === "--replay") {
    return runReplay(paths.slice(1));
  }
  if (paths[0] === "--coverage") {
    return runCoverage(paths.slice(1));
  }
  const [mode, opcode, inspectionPath] = paths;
  if (mode === "--ability-extra-aoe") {
    const [, , slots, capturePath] = paths;
    if (
      paths.length !== 4 ||
      opcode === undefined ||
      slots === undefined ||
      capturePath === undefined
    ) {
      throw new Error(
        "Usage: bun run compare:captures --ability-extra-aoe <decimal-opcode> <8|16|24|32> <capture.json>",
      );
    }
    return inspectAbilityExtraAoe(
      await readFile(capturePath, "utf8"),
      unsignedDecimal.pipe(opcodeSchema).parse(opcode),
      unsignedDecimal.pipe(abilityExtraAoeSlots).parse(slots),
    );
  }
  if (mode === "--map-effect-single" || mode === "--actor-cast") {
    if (paths.length !== 3 || opcode === undefined || inspectionPath === undefined) {
      throw new Error(`Usage: bun run compare:captures ${mode} <decimal-opcode> <capture.json>`);
    }
    const source = await readFile(inspectionPath, "utf8"),
      selected = unsignedDecimal.pipe(opcodeSchema).parse(opcode);
    return mode === "--actor-cast"
      ? inspectActorCast(source, selected)
      : inspectSingleMapEffect(source, selected);
  }
  if (paths.length < 3) {
    throw new Error(
      "Usage: bun run compare:captures <baseline.json> <action1.json> <action2.json> [...]",
    );
  }
  const [baseline = "", ...actions] = await Promise.all(
    paths.map(async (path) => readFile(path, "utf8")),
  );
  return compareCaptures(baseline, actions);
};

if (import.meta.main) {
  const report = await run(process.argv.slice(2));
  // Replay emits the external ACT log protocol; investigation commands emit one JSON document.
  if (report !== undefined) {
    process.stdout.write(JSON.stringify(report, null, 2) + "\n");
  }
}
export const packetCaptures = {
  compareCaptures,
  coverage,
  inspectAbilityExtraAoe,
  inspectActorCast,
  inspectSingleMapEffect,
  prepareReplay,
};
