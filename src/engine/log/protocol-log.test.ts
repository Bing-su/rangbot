import examples from "$project/tests/fixtures/protocol-log-examples.json";
import { array, assert, constantFrom, integer, property } from "fast-check";
import { describe, expect, it, vi } from "vite-plus/test";

import { logInput } from "./log-input";
import { protocolLog as protocol } from "./protocol-log";

vi.setConfig({ testTimeout: 5000 });

const time = "2026-11-03T12:00:00+09:00",
  hash = "0123456789abcdef",
  network = (body: string) => `${body.replace("TIME", time)}|${hash}`,
  // The pinned fixture puts each display example directly after its network counterpart.
  wirePairs = examples.flatMap((example, index) => {
    const display = examples[index + 1];
    if (
      example.line.startsWith("[") ||
      display?.name !== example.name ||
      !display.line.startsWith("[")
    ) {
      return [];
    }
    return [{ display: display.line, name: example.name, network: example.line }];
  });

it("preserves generated chat text in both wire representations, including empty fields and delimiters", () => {
  // Include separators and Unicode directly, e.g. ':한|😀:', rather than hoping random ASCII reaches them.
  const text = array(constantFrom("a", "한", "😀", ":", "|", " ", "\t"), { maxLength: 40 }).map(
    (parts) => parts.join(""),
  );
  assert(
    property(text, (line) => {
      const expected = {
        kind: "event",
        event: { kind: "GameLog", fields: { code: "0038", name: "", line } },
      };
      expect(protocol.parse(network(`00|TIME|0038||${line}`))).toMatchObject(expected);
      expect(protocol.parse(`[12:00:00.000] ChatLog 00:0038::${line}`)).toMatchObject(expected);
    }),
    { numRuns: 100, examples: [[""], [":한|😀:"]] },
  );
});

it("preserves generated packet words in order and rejects a missing word terminator", () => {
  const word = integer({ min: 0, max: 0xffffffff }).map((value) =>
    value.toString(16).padStart(8, "0"),
  );
  assert(
    property(array(word, { minLength: 1, maxLength: 24 }), (words) => {
      const expected = {
        kind: "event",
        event: { kind: "PacketDump", repeating: words.map((value) => [value]) },
      };
      expect(protocol.parse(network(`252|TIME|${words.join("|")}|`))).toMatchObject(expected);
      expect(protocol.parse(`[12:00:00.000] PacketDump FC:${words.join(":")}:`)).toMatchObject(
        expected,
      );
      expect(protocol.parse(network(`252|TIME|${words.join("|")}`)).kind).toBe("invalid");
      expect(protocol.parse(`[12:00:00.000] PacketDump FC:${words.join(":")}`).kind).toBe(
        "invalid",
      );
    }),
    { numRuns: 100, examples: [[["00000000", "ffffffff", "00000000"]]] },
  );
});

it("keeps the pinned set of paired wire examples", () => {
  expect(wirePairs).toHaveLength(47);
});

it.each(["network", "parsed"] as const)(
  "maps current PlayerStats fields without the removed reserved slot (%s)",
  (format) => {
    const fields =
        "21:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:FEDCBA9876543210",
      line =
        format === "network"
          ? network(`12|TIME|${fields.replaceAll(":", "|")}`)
          : `[12:00:00.000] PlayerStats 0C:${fields}`;
    expect(protocol.parse(line)).toMatchObject({
      kind: "event",
      event: {
        kind: "PlayerStats",
        fields: {
          job: "21",
          spellSpeed: "380",
          tenacity: "1260",
          localContentId: "FEDCBA9876543210",
        },
      },
    });
    const extra = line.replace(
      format === "network" ? "|1260|" : ":1260:",
      format === "network" ? "|0|1260|" : ":0:1260:",
    );
    expect(protocol.parse(extra).kind).toBe("invalid");
  },
);

function readExample(name: string, line: string) {
  const { record, parsed } = logInput.read(line);
  const original = protocol.parse(line);
  if (original.kind !== "event" || record === undefined) {
    throw new Error(`Missing source record for ${name}: ${line}`);
  }
  expect(record).toEqual(original.event);
  expect(parsed.kind).toBe("event");
  expect(record.kind).toBe(name);
  expect(record.raw).toBe(line);
  expect(record.fields.timestamp).toBe(record.time);
  expect(record.rawFields.length).toBeGreaterThanOrEqual(2);
  expect(Object.isFrozen(record.fields)).toBe(true);
  return record;
}

it.each(wirePairs)("preserves the $name payload and normalized ingress in each format", (pair) => {
  const networkLog = readExample(pair.name, pair.network);
  const displayLog = readExample(pair.name, pair.display);
  expect(networkLog.rawFields.slice(2)).toEqual(pair.network.split("|").slice(2, -1));
  expect(displayLog.rawFields.slice(2).join(":")).toEqual(networkLog.rawFields.slice(2).join(":"));
  expect(displayLog.fields).toEqual({
    ...networkLog.fields,
    timestamp: displayLog.time,
    type: displayLog.rawFields[0],
  });
  expect(displayLog.repeating).toEqual(networkLog.repeating);
});

it("reads the unpaired PartyList sample", () => {
  const unpaired = examples.filter(
    (example) =>
      !wirePairs.some((pair) => pair.network === example.line || pair.display === example.line),
  );
  expect(unpaired.map((example) => example.name)).toEqual(["PartyList"]);
  for (const example of unpaired) {
    readExample(example.name, example.line);
  }
});

it.each([
  ["[12:00:00.000] 268 10C:10FF0001:0036:13:00:Player: Name", "Countdown"],
  ["[12:00:00.000] 269 10D:10FF0001:0036:Player: Name", "CountdownCancel"],
] as const)("preserves the trailing countdown name in %s", (line, kind) => {
  expect(protocol.parse(line)).toMatchObject({
    event: { fields: { name: "Player: Name" }, kind },
    kind: "event",
  });
});

describe("complete numbered-log syntax catalog", () => {
  it("distinguishes real formats from the None matcher wildcard", () => {
    expect(protocol.definitions).toHaveLength(56);
    expect(new Set(protocol.definitions.map((definition) => definition.type)).size).toBe(56);
    expect(
      protocol.definitions.filter((definition) => definition.source === "OverlayPlugin"),
    ).toHaveLength(19);
    expect(protocol.parse(network("999|TIME|unknown"))).toEqual({ kind: "ignored" });
    expect(protocol.parse("[12:00:00.000] None 3E7:unknown")).toEqual({ kind: "ignored" });
  });

  it("preserves every OverlayPlugin-generated format in both source representations", () => {
    const represented = new Set(examples.map((example) => example.name));
    for (const definition of protocol.definitions.filter(
      (entry) => entry.source === "OverlayPlugin",
    )) {
      expect(represented.has(definition.name)).toBe(true);
      expect(
        examples.some(
          (example) => example.name === definition.name && example.line.startsWith("["),
        ),
      ).toBe(true);
      expect(
        examples.some(
          (example) => example.name === definition.name && !example.line.startsWith("["),
        ),
      ).toBe(true);
    }
  });

  it("retains independent combat flags as raw values rather than substituting ACT state", () => {
    expect(protocol.parse(network("260|TIME|1|0|1|0"))).toMatchObject({
      event: {
        fields: { inACTCombat: "1", inGameCombat: "0", isACTChanged: "1", isGameChanged: "0" },
        kind: "InCombat",
      },
      kind: "event",
    });
  });

  it("preserves delimiters inside trailing chat, zone and RSV text", () => {
    expect(protocol.parse(network("00|TIME|0038||A|B||C"))).toMatchObject({
      event: { fields: { line: "A|B||C" } },
    });
    expect(protocol.parse("[12:00:00.000] Territory 01:123:Area: Subarea")).toMatchObject({
      event: { fields: { name: "Area: Subarea" } },
    });
    expect(protocol.parse(network("262|TIME|en|00000009|_rsv_key|A|B|C"))).toMatchObject({
      event: { fields: { key: "_rsv_key", value: "A|B|C" } },
    });
    expect(
      protocol.parse("262|2026-10-16T12:00:00.0000000+09:00||00000005|_rsv:key|A|B:C|0"),
    ).toMatchObject({
      event: { fields: { key: "_rsv:key", locale: "", value: "A|B:C" } },
    });
    expect(protocol.parse("[12:00:00.000] 262 106:en:00000009:_rsv_key:A:B: C")).toMatchObject({
      event: { fields: { value: "A:B: C" } },
    });
  });

  it("does not merge a leading-space field with the preceding field", () => {
    expect(protocol.parse("[12:00:00.000] ChatLog 00:0038: Player:message")).toMatchObject({
      event: { fields: { code: "0038", line: "message", name: " Player" } },
      kind: "event",
    });
  });

  it.each([
    [
      "251|2019-05-21T19:11:02.0268703-07:00|ProcessTCPInfo: New connection detected for Process [2644]: 192.168.1.70:49413=>204.2.229.85:55021|909171c500bed915f8d79fc04d3589fa",
      "Debug",
    ],
    [
      "253|2019-05-21T19:11:02.0268703-07:00|FFXIV PLUGIN VERSION: 1.7.2.12, CLIENT MODE: FFXIV_64|845e2929259656c833460402c9263d5c",
      "Version",
    ],
  ])("preserves the pinned LogGuide diagnostic payload for %s", (line, kind) => {
    // The producer's diagnostic text includes colons but defines no structured fields.
    expect(protocol.parse(line)).toMatchObject({
      event: { format: "network", kind, raw: line, rawFields: line.split("|").slice(0, -1) },
      kind: "event",
    });
  });

  it.each([
    ["249", "Settings", "ParserInfo", "Selected Process ID: 0, Dump All Network Data: False"],
    ["250", "Process", "ProcessInfo", "Detected Process ID: 10776, Client Mode: FFXIV_64"],
    ["251", "Debug", "Debug", "Network trace"],
    ["253", "Version", "Version", "FFXIV_ACT_Plugin Version: 3.0.3.3 (50BCD605C50A749F)"],
    ["254", "Error", "Error", "Packet decode error"],
  ])(
    "exposes %s diagnostics as one field while keeping original separators",
    (type, label, kind, message) => {
      const code = Number(type).toString(16).toUpperCase();
      expect(protocol.parse(network(`${type}|TIME|${message}|detail`))).toMatchObject({
        event: { fields: { text: `${message}|detail` }, kind },
        kind: "event",
      });
      expect(protocol.parse(`[12:00:00.000] ${label} ${code}:${message}:detail`)).toMatchObject({
        event: { fields: { text: `${message}:detail` }, kind },
        kind: "event",
      });
    },
  );

  it("retains opaque NetworkWorld payload without inventing field names", () => {
    const result = protocol.parse(network("32|TIME|opaque||data"));
    expect(result).toMatchObject({
      event: { kind: "NetworkWorld", rawFields: ["32", time, "opaque", "", "data"] },
      kind: "event",
    });
    if (result.kind !== "event") {
      throw new Error("Expected opaque protocol evidence");
    }
    expect(result.event.fields).toEqual({ timestamp: time, type: "32" });
    expect(protocol.parse("[12:00:00.000] World 20:opaque::data")).toMatchObject({
      event: { kind: "NetworkWorld", lineType: "32" },
      kind: "event",
    });
  });

  it("preserves packet dump words without mistaking the final separator for another word", () => {
    expect(protocol.parse(network("252|TIME|11223344|AABBCCDD|"))).toMatchObject({
      event: {
        kind: "PacketDump",
        rawFields: ["252", time, "11223344", "AABBCCDD", ""],
        repeating: [["11223344"], ["AABBCCDD"]],
      },
      kind: "event",
    });
    expect(protocol.parse(network("252|TIME|"))).toMatchObject({
      event: { repeating: [] },
      kind: "event",
    });
    expect(protocol.parse("[12:00:00.000] PacketDump FC:11223344:")).toMatchObject({
      event: { repeating: [["11223344"]] },
      kind: "event",
    });
    expect(protocol.parse(network("252|TIME|11223344"))).toMatchObject({ kind: "invalid" });
    expect(protocol.parse(network("252|TIME|112233|"))).toMatchObject({ kind: "invalid" });
  });

  it("keeps repeating combatant changes ordered, including duplicate and unknown keys", () => {
    const result = protocol.parse(
      network(
        "261|TIME|Change|40000001|Name|Boss: Phase 2|WeaponId|03|WeaponId|04|FutureField|opaque",
      ),
    );
    expect(result).toMatchObject({
      event: {
        fields: { change: "Change", id: "40000001" },
        repeating: [
          ["Name", "Boss: Phase 2"],
          ["WeaponId", "03"],
          ["WeaponId", "04"],
          ["FutureField", "opaque"],
        ],
      },
      kind: "event",
    });
    expect(protocol.parse(network("261|TIME|Remove|40000001"))).toMatchObject({
      event: { repeating: [] },
      kind: "event",
    });
    expect(protocol.parse(network("261|TIME|Change|40000001|Name"))).toMatchObject({
      kind: "invalid",
    });
  });

  it("omits absent optional fields while preserving blank fields and unnamed positions", () => {
    const short = protocol.parse(
        "[12:00:00.000] TargetIcon 1B:10000001:Player:unknownA:unknownB:00A9",
      ),
      blank = protocol.parse(
        "[12:00:00.000] TargetIcon 1B:10000001:Player:unknownA:unknownB:00A9:",
      );
    expect(short).toMatchObject({
      event: {
        fields: { id: "00A9" },
        rawFields: ["1B", "[12:00:00.000]", "10000001", "Player", "unknownA", "unknownB", "00A9"],
      },
      kind: "event",
    });
    if (short.kind !== "event") {
      throw new Error("Expected a short protocol record");
    }
    expect(short.event.fields).not.toHaveProperty("data0");
    expect(blank).toMatchObject({ event: { fields: { data0: "" } }, kind: "event" });
  });

  it("retains the original action definitions instead of the combined matcher name", () => {
    const example = examples.find(
      (entry) => entry.name === "Ability" && entry.line.startsWith("["),
    );
    if (example === undefined) {
      throw new Error("Missing pinned action example");
    }
    expect(
      protocol.parse(example.line.replace("ActionEffect 15:", "AOEActionEffect 16:")),
    ).toMatchObject({
      event: { fields: { type: "16" }, kind: "NetworkAOEAbility", lineType: "22" },
      kind: "event",
    });
  });

  it.each(["257|TIME|00000001|00020001", "261|TIME|Change", "11|TIME|2|10000001", "11|TIME|bad"])(
    "rejects truncated or inconsistent known fields: %s",
    (body) => {
      expect(protocol.parse(network(body))).toMatchObject({ kind: "invalid" });
    },
  );

  it("rejects malformed known envelopes and display name/code mismatches", () => {
    expect(protocol.parse("[12:00:00.000] 260 104")).toMatchObject({ kind: "invalid" });
    expect(protocol.parse("[25:00:00.000] 260 104:1:0:1:0")).toMatchObject({ kind: "invalid" });
    expect(protocol.parse("[12:00:00.000] 257 104:1:0:1:0")).toMatchObject({ kind: "invalid" });
    expect(protocol.parse("260|bad|1|0|1|0|0123456789abcdef")).toMatchObject({ kind: "invalid" });
    expect(protocol.parse("260|2026-11-03T12:00:00Z|1|0|1|0|bad")).toMatchObject({
      kind: "invalid",
    });
  });

  it("accepts the ACT hash-unavailable marker and rejects a missing checksum", () => {
    expect(protocol.parse(`253|${time}|version message|0`)).toMatchObject({
      event: { kind: "Version", rawFields: ["253", time, "version message"] },
      kind: "event",
    });
    expect(protocol.parse(`253|${time}|version message|`)).toMatchObject({ kind: "invalid" });
  });
});
