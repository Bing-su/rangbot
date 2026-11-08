/// <reference types="node" />
import { readFile } from "node:fs/promises";

import { parse } from "smol-toml";
import { z } from "zod";

declare const Bun: { JSONC: { parse: (source: string) => unknown } };

const buildId = z.string().regex(/^\d{4}\.\d{2}\.\d{2}\.\d{4}\.\d{4}$/),
  opcode = z.int().min(1).max(65_535),
  localPacket = z.object({ opcode, minimum_payload_bytes: z.int().positive() }),
  upstreamPacket = z.object({ opcode, size: z.int().nonnegative() }),
  localProfile = z.object({ build: buildId, packets: z.record(z.string(), localPacket) }),
  upstreamProfile = z.record(buildId, z.record(z.string(), upstreamPacket)),
  sourceTable = z.record(z.string(), z.unknown()),
  regions = {
    Chinese: "Chinese",
    Global: "Global",
    Korean: "Korean",
    TC: "TraditionalChinese",
  } as const;

const comparePacket = (
  name: string,
  current: z.infer<typeof localPacket>,
  next: z.infer<typeof upstreamPacket> | undefined,
): string[] => {
  if (next === undefined) {
    return [`  ${name}: missing upstream`];
  }
  const changes: string[] = [];
  if (next.opcode !== current.opcode) {
    changes.push(`  ${name}: opcode ${current.opcode} → ${next.opcode}`);
  }
  // Zero leaves the size unspecified. Consult the producer struct.
  if (next.size !== 0 && next.size < current.minimum_payload_bytes) {
    changes.push(
      `  ${name}: decoder minimum ${current.minimum_payload_bytes} B exceeds upstream table ${next.size} B`,
    );
  }
  return changes;
};

const compareRegion = (region: string, local: unknown, upstream: unknown): string[] => {
  const profile = localProfile.parse(local),
    candidates = Object.entries(upstreamProfile.parse(upstream)),
    exact = candidates.find(([build]) => build === profile.build);
  let candidate = exact;
  if (candidates.length === 1) {
    candidate = candidates.at(0);
  }
  if (candidate === undefined) {
    const builds = candidates.map(([build]) => build).join(", ");
    throw new Error(
      `No unambiguous upstream build for ${region} (local ${profile.build}). Candidates: ${builds || "none"}.`,
    );
  }

  const [build, packets] = candidate,
    upstreamPackets = new Map(Object.entries(packets)),
    changes = Object.entries(profile.packets).flatMap(([name, packet]) =>
      comparePacket(name, packet, upstreamPackets.get(name)),
    ),
    additions = Object.entries(packets).flatMap(([name, { opcode: candidateOpcode, size }]) => {
      if (Object.hasOwn(profile.packets, name)) {
        return [];
      }
      // Show the capture candidate without turning a table claim into an active decoder layout.
      if (size === 0) {
        return [`  ${name}: upstream only (opcode ${candidateOpcode}, size unspecified)`];
      }
      return [`  ${name}: upstream only (opcode ${candidateOpcode}, table size ${size} B)`];
    });
  return [`${region}: ${profile.build} → ${build}`, ...changes, ...additions];
};

const compareOpcodes = (localSource: unknown, upstreamSource: unknown): string[] => {
  const local = sourceTable.parse(localSource),
    upstream = sourceTable.parse(upstreamSource);
  return Object.entries(regions).flatMap(([region, upstreamRegion]) =>
    compareRegion(region, local[region], upstream[upstreamRegion]),
  );
};

if (import.meta.main) {
  const path = process.argv.at(2);
  if (path === undefined || process.argv.length !== 3) {
    throw new Error("Usage: bun run compare:opcodes <path-to-upstream-opcodes.jsonc>");
  }

  const localPath = new URL(
      "../dotnet/Rangbot.Host/Ffxiv/Packets/ffxiv-opcodes.toml",
      import.meta.url,
    ),
    [local, upstream] = await Promise.all([readFile(localPath, "utf8"), readFile(path, "utf8")]),
    report = compareOpcodes(parse(local), Bun.JSONC.parse(upstream));
  process.stdout.write(report.join("\n") + "\n");
}

export { compareOpcodes };
