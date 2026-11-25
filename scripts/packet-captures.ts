/// <reference types="node" />
import { Buffer } from "node:buffer";
import { createHash } from "node:crypto";

import { z } from "zod";

import { buildId, localProfile } from "./opcode-profile";

// Analyze validated capture documents without file access or spawning the replay host.
const headerSize = 32,
  maximumInt32 = 2_147_483_647,
  maximumPrefixSize = 2364,
  prefixSizes = [128, 1080, maximumPrefixSize],
  maximumReplayTimestamp = 253_402_300_799_999,
  regionSchema = z.enum(["Chinese", "Global", "Korean", "TC"]),
  captureSchema = z.strictObject({
    format_version: z.literal(1),
    kind: z.literal("packet_capture"),
    source: z.strictObject({
      region: regionSchema,
      build: buildId,
      plugin_version: z
        .string()
        .regex(/^[0-9]+(?:\.[0-9]+){1,3}$/u)
        .refine((version) =>
          version.split(".").every((component) => Number(component) <= maximumInt32),
        ),
      region_source: z.enum(["packet", "operator", "profile"]),
    }),
    payload_prefix_bytes: z.literal([128, 1080, 2364]),
    packets: z
      .array(
        z.strictObject({
          elapsed_ms: z.int().min(0).max(maximumReplayTimestamp),
          opcode: z.int().min(0).max(65_535),
          payload_bytes: z
            .int()
            .min(0)
            .max(maximumInt32 - headerSize),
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
    observations = new Map<number, Map<number, Observation>>(),
    firstSeen: { opcode: number; size: number }[] = [];
  for (const { header, opcode, prefix, size, time } of sample.packets) {
    for (const { hash, size: retained } of hashes) {
      hash.update(`${header.toUpperCase()}\t${prefix.slice(0, retained * 3 - 1).toUpperCase()}\n`);
    }
    const sizes = observations.get(opcode) ?? new Map<number, Observation>(),
      previous = sizes.get(size);
    if (previous === undefined) {
      sizes.set(size, { count: 1, firstMs: time });
      observations.set(opcode, sizes);
      firstSeen.push({ opcode, size });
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
    firstSeen,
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
  const packets = first.firstSeen
    .filter(({ opcode, size }) => baseline.observations.get(opcode)?.has(size) !== true)
    .flatMap(({ opcode, size }) => {
      const evidence = actions
        .map(({ observations }) => observations.get(opcode)?.get(size))
        .filter((entry) => entry !== undefined);
      if (evidence.length !== actions.length) {
        return [];
      }
      return [
        {
          opcode,
          payload_bytes: size,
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
  const mismatches = new Set<number>();
  let readable = false;
  let complete = false;
  for (const sample of samples) {
    for (const size of sample.observations.get(opcode)?.keys() ?? []) {
      if (size < minimum) {
        mismatches.add(size);
      } else {
        readable = true;
        complete ||= sample.prefixSize >= minimum;
      }
    }
  }
  let status = "unobserved";
  if (complete) {
    status = "complete";
  } else if (readable) {
    status = "truncated";
  } else if (mismatches.size > 0) {
    status = "length_mismatch";
  }
  // Extra trailing bytes are readable; retain only lengths below the required prefix as mismatches.
  const mismatched_bytes = [...mismatches];
  mismatched_bytes.sort((left, right) => left - right);
  return { status, mismatched_bytes };
};

const profileTable = z.record(z.string(), z.unknown());
const coverage = (profileSource: z.output<typeof profileTable>, sources: string[]) => {
  const profiles = profileTable.parse(profileSource),
    samples = sources.map(readCapture),
    groups = regionSchema.options.flatMap((region) => {
      const regional = samples.filter((sample) => sample.source.region === region);
      if (regional.length === 0) {
        return [];
      }
      const profile = localProfile.parse(profiles[region]),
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

export const packetCaptures = {
  compareCaptures,
  coverage,
  inspectAbilityExtraAoe,
  inspectActorCast,
  inspectSingleMapEffect,
};

export { abilityExtraAoeSlots };
