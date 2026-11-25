import { parseLine } from "$project/tests/helpers/parsed-log";
// Network fields follow the documented ACT record layout.
import { describe, expect, it, vi } from "vite-plus/test";

vi.setConfig({ testTimeout: 5000 });

const timestamp = "2026-10-30T12:00:00.0000000+09:00",
  checksum = "0123456789abcdef",
  // Populate documented field offsets without embedding a real player's data.
  abilityLine = (type: string, index: string, count: string) => {
    const fields = Array.from({ length: 55 }, () => "0");
    fields[0] = type;
    fields[1] = timestamp;
    fields[2] = "40000001";
    fields[3] = "Boss";
    fields[4] = "3FC4";
    fields[5] = "Attack";
    fields[6] = "10000001";
    fields[7] = "Player";
    fields[44] = "ABCDEF01";
    fields[45] = index;
    fields[46] = count;
    fields[54] = checksum;
    return fields.join("|");
  };

describe("additional ACT network records", () => {
  it.each([
    "39|2021-04-26T14:13:21.6370000-04:00|10592642|Senor Esteban|54792|54792|10000|10000|0|0|100.268|114.22|-1.837917E-09|3.141593|883da0db11a9c950eefdbcbc50e86eca",
    "[14:13:21.637] UpdateHp 27:10592642:Senor Esteban:54792:54792:10000:10000:0:0:100.268:114.22:-1.837917E-09:3.141593",
  ])("normalizes exponent notation in the pinned UpdateHp example", (line) => {
    expect(parseLine(line)).toMatchObject({
      event: { kind: "NetworkUpdateHP", z: -1.837917e-9 },
      kind: "event",
    });
    expect(parseLine(line.replace("-1.837917E-09", "1E999"))).toEqual({ kind: "invalid" });
  });

  it("extracts only the job from documented player-stat records", () => {
    const fields = "21:5456:326:6259:135:186:340:5456:380:3863:135:186:2628:1530:380:1260:DEADBEEF",
      network = `12|${timestamp}|${fields.replaceAll(":", "|")}|${checksum}`,
      parsed = `[12:00:00.000] PlayerStats 0C:${fields}`;
    expect(parseLine(network)).toEqual({
      event: { job: 21, kind: "playerStats", time: timestamp },
      kind: "event",
    });
    expect(parseLine(parsed)).toEqual({
      event: { job: 21, kind: "playerStats", time: "[12:00:00.000]" },
      kind: "event",
    });
    expect(parseLine(network.replace("|21|", "|bad|"))).toEqual({ kind: "invalid" });
    expect(parseLine("[12:00:00.000] PlayerStats 0C:21:incomplete")).toEqual({ kind: "invalid" });
  });
  it("parses an anonymized action-effect record shaped like the observed Korean ACT display log", () => {
    const line =
      "[23:52:29.585] ActionEffect 15:10000001:Player:406F:Action:40000001:Dummy:722003:858E0000:1B:406F8000:0:0:0:0:0:0:0:0:0:0:0:0:44:44:0:10000:::253.56:-214.08:105.98:-2.43:206712:206712:10000:10000:::245.39:-238.26:111.49:0.42:002118CF:0:1:00::01:406F:406F:0.600:8D5A";
    expect(parseLine(line)).toMatchObject({
      event: {
        ability: "Action",
        abilityId: "406F",
        actionSequence: "002118CF",
        effects: [
          { flags: "722003", value: "858E0000" },
          { flags: "1B", value: "406F8000" },
          ...Array.from({ length: 6 }, () => ({ flags: "0", value: "0" })),
        ],
        kind: "Ability",
        lineType: "21",
        messageType: "ActionEffect",
        source: "Player",
        sourceId: "10000001",
        target: "Dummy",
        targetCount: 1,
        targetId: "40000001",
        targetIndex: 0,
        time: "[23:52:29.585]",
      },
      kind: "event",
    });
    expect(parseLine(line.replace("ActionEffect 15", "AOEActionEffect 16"))).toMatchObject({
      event: { kind: "NetworkAOEAbility", lineType: "22", messageType: "AOEActionEffect" },
    });
    expect(parseLine(line.replace(":Action:", ":Action: Variant:"))).toMatchObject({
      event: { ability: "Action: Variant" },
      kind: "event",
    });
    expect(parseLine("[23:52:29.585] ActionEffect 15:truncated")).toEqual({ kind: "invalid" });
    expect(parseLine(line.replace("002118CF:0:1", "bad!:0:1"))).toEqual({ kind: "invalid" });
  });
  it("parses the local player and head markers", () => {
    expect(parseLine(`00|${timestamp}|0038||rangbot start|${checksum}`)).toEqual({
      event: { code: "0038", kind: "gameLog", text: "rangbot start", time: timestamp },
      kind: "event",
    });
    expect(parseLine("[12:00:00.000] ChatLog 00:0038::rangbot start")).toEqual({
      event: {
        code: "0038",
        kind: "gameLog",
        text: "rangbot start",
        time: "[12:00:00.000]",
      },
      kind: "event",
    });
    expect(parseLine(`02|${timestamp}|10000001|Player|${checksum}`)).toEqual({
      event: { kind: "player", name: "Player", playerId: "10000001", time: timestamp },
      kind: "event",
    });
    expect(parseLine("[12:00:00.000] ChangePrimaryPlayer 02:10000001:Player")).toEqual({
      event: { kind: "player", name: "Player", playerId: "10000001", time: "[12:00:00.000]" },
      kind: "event",
    });
    expect(
      parseLine(`27|${timestamp}|10000001|Player|0000|0000|00A9|0000|0000|0000|${checksum}`),
    ).toEqual({
      event: {
        kind: "headMarker",
        data0: "0000",
        markerId: "00A9",
        target: "Player",
        targetId: "10000001",
        time: timestamp,
      },
      kind: "event",
    });
    expect(
      parseLine("[12:00:00.000] TargetIcon 1B:10000001:Player:0000:0000:00A9:0000:0000:0000"),
    ).toEqual({
      event: {
        kind: "headMarker",
        data0: "0000",
        markerId: "00A9",
        target: "Player",
        targetId: "10000001",
        time: "[12:00:00.000]",
      },
      kind: "event",
    });
  });

  it("distinguishes absent and blank head marker payloads", () => {
    const marker = "[12:00:00.000] TargetIcon 1B:10000001:Player:0000:0000:00A9";
    const short = parseLine(marker);
    expect(short).toMatchObject({ event: { kind: "headMarker", markerId: "00A9" } });
    expect(short).not.toHaveProperty("event.data0");
    expect(parseLine(marker + ":")).toMatchObject({ event: { data0: "" } });
  });

  it("preserves action identity and target indices for both ability types", () => {
    for (const [type, kind, messageType] of [
      ["21", "Ability", "ActionEffect"],
      ["22", "NetworkAOEAbility", "AOEActionEffect"],
    ] as const) {
      expect(parseLine(abilityLine(type, "1", "8"))).toMatchObject({
        event: {
          ability: "Attack",
          abilityId: "3FC4",
          actionSequence: "ABCDEF01",
          effects: Array.from({ length: 8 }, () => ({ flags: "0", value: "0" })),
          kind,
          lineType: type,
          messageType,
          source: "Boss",
          sourceId: "40000001",
          target: "Player",
          targetCount: 8,
          targetId: "10000001",
          targetIndex: 1,
          time: timestamp,
        },
        kind: "event",
      });
      expect(parseLine(abilityLine(type, "0", "0")).kind).toBe("event");
    }
  });

  it("rejects truncated and invalid supported messages", () => {
    expect(parseLine(`02|${timestamp}|missing`)).toEqual({ kind: "invalid" });
    expect(parseLine(`27|${timestamp}|10000001|Player|0000|0000|not-hex|${checksum}`)).toEqual({
      kind: "invalid",
    });
    expect(parseLine(abilityLine("21", "bad", "1"))).toEqual({ kind: "invalid" });
  });
});
