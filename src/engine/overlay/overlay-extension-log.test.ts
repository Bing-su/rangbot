import examples from "$project/tests/fixtures/protocol-log-examples.json";
import { example as encounter } from "$project/tests/fixtures/synthetic-example/encounter";
import { logEvent } from "$src/engine/log/log-event";
import { logInput as input } from "$src/engine/log/log-input";
import { replay } from "$src/engine/replay";
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const network = (code: string, body: string) =>
    `${code}|2026-11-03T12:00:00+09:00|${body}|0123456789abcdef`,
  bothForms = (code: string, fields: readonly string[]) => [
    network(code, fields.join("|")),
    `[12:00:00.000] ${code} ${Number(code).toString(16).toUpperCase()}:${fields.join(":")}`,
  ];

it.each(
  bothForms("264", ["40000001", "12345678", "00000001", "1", "0", "-2.5", "3", "0", "00000000"]),
)("preserves zero and signed coordinates when AbilityExtra carries position data: %s", (line) => {
  expect(input.read(line).parsed).toMatchObject({
    event: { dataFlag: 1, id: "12345678", x: 0, y: -2.5, z: 3 },
    kind: "event",
  });
});

it.each([
  ...bothForms("264", ["40000001", "1234", "00000001", "1", "", "2", "3", "0", "00000000"]),
  ...bothForms("264", ["40000001", "1234", "00000001", "0", "0", "", "", "0", "00000000"]),
  ...bothForms("268", ["10000001", "0036", "65536", "00", "Player"]),
  ...bothForms("265", ["86", "Zone", "True", "256", "0", "0", "0", "0"]),
])("rejects inconsistent or out-of-range producer fields: %s", (line) => {
  expect(input.read(line).parsed).toEqual({ kind: "invalid" });
});

it("preserves a colon in the ContentFinderSettings territory and reads all following fields", () => {
  const line = "265|2026-11-03T12:00:00.0000000+09:00|0086|Zone: Subarea|True|1|2|4|5|3|0";
  expect(input.read(line).parsed).toMatchObject({
    kind: "event",
    event: {
      kind: "ContentFinderSettings",
      zoneName: "Zone: Subarea",
      inContentFinderContent: true,
      unrestrictedParty: 1,
      minimalItemLevel: 2,
      silenceEcho: 4,
      explorerMode: 5,
      levelSync: 3,
    },
  });
});

describe("typed numbered log fixtures", () => {
  it.each([
    {
      code: "37",
      fields: { currentHp: 117_941, currentShield: 0, sequenceId: "0000003A" },
      kind: "NetworkEffectResult",
      messageType: "EffectResult",
    },
    {
      code: "39",
      fields: { currentHp: 178_669, maxHp: 191_948, x: -648.3234 },
      kind: "NetworkUpdateHP",
      messageType: "UpdateHp",
    },
    {
      code: "38",
      fields: {
        currentShield: 24,
        data0: "1500",
        hp: 75_407,
        statusWords: ["0A016D", "41F00000", "E0000000", "1E016C", "41F00000", "E0000000"],
      },
      kind: "StatusEffect",
      messageType: "StatusList",
    },
    {
      code: "42",
      fields: {
        statusWords: [
          "0A0168",
          "41F00000",
          "E0000000",
          "14016A",
          "41F00000",
          "E0000000",
          "29310030",
          "44835452",
          "10FF0001",
        ],
      },
      kind: "StatusList3",
      messageType: "StatusList3",
    },
    {
      code: "43",
      fields: {
        currentHp: 107_111,
        statusWords: [
          "131082",
          "0",
          "E0000000",
          "1083",
          "0",
          "E0000000",
          "130214D3",
          "0",
          "10FF0001",
        ],
      },
      kind: "StatusEffectListForay3",
      messageType: "StatusEffectListForay3",
    },
    {
      code: "24",
      fields: { currentHp: 32_134, damage: "9920", sourceCurrentHp: 7_328_307, which: "DoT" },
      kind: "NetworkDoT",
      messageType: "DoTHoT",
    },
    {
      code: "31",
      fields: { data0: "FA753019", data3: "7F47" },
      kind: "NetworkGauge",
      messageType: "Gauge",
    },
    {
      code: "36",
      fields: { bars: 3, valueHex: "6A90" },
      kind: "LimitBreak",
      messageType: "LimitBreak",
    },
    {
      code: "33",
      fields: { command: "4000000F", data0: "B5D", instance: "80034E6C" },
      kind: "ActorControl",
      messageType: "Director",
    },
    {
      code: "03",
      fields: { currentHp: 30_460, job: "24", worldId: "28", x: -0.76 },
      kind: "AddedCombatant",
      messageType: "AddCombatant",
    },
    {
      code: "04",
      fields: { currentHp: 816, owner: "0000", y: -292.0904 },
      kind: "RemovedCombatant",
      messageType: "RemoveCombatant",
    },
    {
      code: "23",
      fields: { id: "408D", name: "Veraero II", reason: "Cancelled" },
      kind: "NetworkCancelAbility",
      messageType: "CancelAction",
    },
    {
      code: "25",
      fields: { sourceId: "4000016E", targetId: "10FF0002" },
      kind: "WasDefeated",
      messageType: "Death",
    },
    {
      code: "28",
      fields: { operation: "Delete", waymark: "7", x: 0 },
      kind: "NetworkRaidMarker",
      messageType: "WaymarkMarker",
    },
    {
      code: "29",
      fields: { operation: "Delete", targetId: "4000641D", targetName: "" },
      kind: "NetworkTargetMarker",
      messageType: "SignMarker",
    },
    {
      code: "34",
      fields: { targetId: "4001C51C", toggle: "00" },
      kind: "NameToggle",
      messageType: "NameToggle",
    },
    {
      code: "35",
      fields: { id: "0001", targetId: "10FF0001" },
      kind: "Tether",
      messageType: "Tether",
    },
    {
      code: "40",
      fields: { id: "578", placeNameSub: "Upper Stratum" },
      kind: "Map",
      messageType: "ChangeMap",
    },
    {
      code: "41",
      fields: { id: "901", param0: "619A9200" },
      kind: "SystemLogMessage",
      messageType: "SystemLogMessage",
    },
    {
      code: "258",
      fields: { category: "Add", fateId: "000000DE", progress: "00000000" },
      kind: "FateDirector",
    },
    {
      code: "259",
      fields: { ceKey: "07", popTime: "632912D5", timeRemaining: "0000" },
      kind: "CEDirector",
    },
    { code: "261", fields: { change: "Add", id: "40008953" }, kind: "CombatantMemory" },
    {
      code: "263",
      fields: { heading: 1.524, id: "0005", x: -98.697, y: -102.359, z: 10.01 },
      kind: "StartsUsingExtra",
    },
    {
      code: "264",
      fields: { animationTargetId: "1234ABCD", dataFlag: 0, x: "", y: "", z: "" },
      kind: "AbilityExtra",
    },
    {
      code: "265",
      fields: { inContentFinderContent: false, unrestrictedParty: 0, zoneId: "86" },
      kind: "ContentFinderSettings",
    },
    {
      code: "266",
      fields: { npcId: "4001F001", npcNameId: "02D2", npcYellId: "07AF" },
      kind: "NpcYell",
    },
    {
      code: "267",
      fields: { displayMs: 5000, instanceContentTextId: "840C" },
      kind: "BattleTalk2",
    },
    {
      code: "268",
      fields: { countdownTime: 13, result: "00", worldId: "0036" },
      kind: "Countdown",
    },
    {
      code: "269",
      fields: { id: "10FF0001", name: "Tini Poutini", worldId: "0036" },
      kind: "CountdownCancel",
    },
    {
      code: "256",
      fields: { id: 257, name: "MapEffect", source: "OverlayPlugin", version: 1 },
      kind: "LineRegistration",
    },
    {
      code: "257",
      fields: { flags: "00020001", instance: "800375A9", location: "09" },
      kind: "MapEffect",
    },
    {
      code: "260",
      fields: { inACTCombat: false, inGameCombat: false, isACTChanged: true, isGameChanged: true },
      kind: "InCombat",
    },
    {
      code: "262",
      fields: {
        key: "_rsv_32789_-1_1_0_1_SE2DC5B04_EE2DC5B04",
        locale: "en",
        value: "Run: ****mi* (Omega Version)",
      },
      kind: "RSVData",
    },
  ])(
    "interprets $kind from both source forms without changing its original identity",
    ({ code, fields, kind, messageType }) => {
      const sources = examples.filter((example) => example.name === kind);
      expect(sources).toHaveLength(2);
      for (const source of sources) {
        const result = input.read(source.line);
        if (result.parsed.kind !== "event") {
          throw new Error("Missing environment observation");
        }
        expect(result.parsed.event).toMatchObject({
          ...fields,
          kind,
          lineType: code,
          messageType: messageType ?? code,
        });
        expect(logEvent.schema.parse(result.parsed.event)).toEqual(result.parsed.event);
        expect(result.record?.raw).toBe(source.line);
      }
    },
  );

  it.each(bothForms("257", ["", "0002aBcD", "FF", "", ""]))(
    "preserves the current batched MapEffect form with an unavailable instance and blank padding: %s",
    (line) => {
      const result = input.read(line);
      expect(result.parsed).toMatchObject({
        event: { flags: "0002aBcD", instance: "", kind: "MapEffect", location: "FF" },
        kind: "event",
      });
      expect(result.record?.rawFields.slice(2)).toEqual(["", "0002aBcD", "FF", "", ""]);
    },
  );

  it.each([
    {
      bits: ["0", "1", "0", "1"],
      fields: { inACTCombat: false, inGameCombat: true, isACTChanged: false, isGameChanged: true },
    },
    {
      bits: ["1", "0", "1", "0"],
      fields: { inACTCombat: true, inGameCombat: false, isACTChanged: true, isGameChanged: false },
    },
    {
      bits: ["1", "1", "0", "1"],
      fields: { inACTCombat: true, inGameCombat: true, isACTChanged: false, isGameChanged: true },
    },
  ])("keeps combat and change flags independent for $bits", ({ bits, fields }) => {
    for (const line of bothForms("260", bits)) {
      expect(input.read(line).parsed).toMatchObject({
        event: { ...fields, kind: "InCombat" },
        kind: "event",
      });
    }
  });

  it.each(bothForms("256", ["4294967295", "OverlayPlugin", "Extension", "4294967295"]))(
    "reads the entire UInt32 range for registration numbers: %s",
    (line) => {
      expect(input.read(line).parsed).toMatchObject({
        event: { id: 4_294_967_295, version: 4_294_967_295 },
        kind: "event",
      });
    },
  );

  it.each([String.raw`  한국어|: text\nnext\r  `, ""])(
    "preserves RSV text literally: %j",
    (value) => {
      for (const line of bothForms("262", ["ko", "0000001C", "_rsv_key", value])) {
        const result = input.read(line);
        expect(result.parsed).toMatchObject({
          event: { key: "_rsv_key", locale: "ko", value },
          kind: "event",
        });
        expect(result.record?.rawFields[3]).toBe("0000001C");
        expect(result.record?.fields.value).toBe(value);
      }
    },
  );

  it.each([
    { code: "256", fields: ["-1", "OverlayPlugin", "MapEffect", "2"] },
    { code: "256", fields: ["4294967296", "OverlayPlugin", "MapEffect", "2"] },
    { code: "256", fields: ["0x101", "OverlayPlugin", "MapEffect", "2"] },
    { code: "256", fields: ["257", "OverlayPlugin", "MapEffect", "1.5"] },
    { code: "256", fields: ["257", "OverlayPlugin", "MapEffect", "4294967296"] },
    { code: "256", fields: ["257", "OverlayPlugin", "MapEffect", ""] },
    { code: "257", fields: ["800375A", "00020001", "09", "", ""] },
    { code: "257", fields: ["", "00020001G", "09", "", ""] },
    { code: "257", fields: ["", "00020001", "100", "", ""] },
    { code: "260", fields: ["true", "0", "1", "1"] },
    { code: "260", fields: ["1", "2", "1", "1"] },
    { code: "260", fields: ["1", "0", "01", "1"] },
    { code: "260", fields: ["1", "0", "1", ""] },
  ])(
    "rejects invalid $code fields $fields while retaining the source record",
    ({ code, fields }) => {
      for (const line of bothForms(code, fields)) {
        const result = input.read(line);
        expect(result.parsed).toEqual({ kind: "invalid" });
        expect(result.record?.raw).toBe(line);
      }
    },
  );
});

it("does not cancel pending alerts or change log language from combat/RSV observations", () => {
  const lines = [
      network("01", "123|Synthetic"),
      network("20", "40000001|Boss|ABCD|Attack|10000001|Player|1.50|0|0|0|0"),
      network("260", "0|0|1|1"),
      network("262", "ko|00000005|_rsv_key|hello"),
    ],
    events = lines.map((line, index) => ({
      elapsedMs: index * 100,
      kind: "log",
      line,
      sequence: index + 1,
    })),
    result = replay.run(encounter, [...events, { elapsedMs: 1100, kind: "tick", sequence: 5 }]);
  expect(result.frames[2]?.record?.kind).toBe("InCombat");
  expect(result.frames[3]?.context.logLanguage).toBe("unknown");
  expect(result.current.alerts).toMatchObject([{ dueMs: 1100, messageKey: "move" }]);
});
