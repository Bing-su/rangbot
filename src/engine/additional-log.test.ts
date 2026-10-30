/* oxlint-disable no-magic-numbers -- Network fields follow the documented ACT record layout. */
import { describe, expect, it } from "vite-plus/test";

import parseLine from "./parsed-log";

const timestamp = "2026-10-30T12:00:00.0000000+09:00",
  checksum = "0123456789abcdef",
  // Populate documented field offsets without embedding a real player's data.
  // oxlint-disable-next-line max-statements
  abilityLine = (type: string, index: string, count: string) => {
    const fields = Array.from({ length: 48 }, () => "0");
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
    fields[47] = checksum;
    return fields.join("|");
  };

describe("additional ACT network records", () => {
  it("parses the local player and head markers", () => {
    expect(parseLine(`00|${timestamp}|0038||testNetRegexTimeline|${checksum}`)).toEqual({
      event: { code: "0038", kind: "gameLog", text: "testNetRegexTimeline", time: timestamp },
      kind: "event",
    });
    expect(parseLine("[12:00:00.000] ChatLog 00:0038::testNetRegexTimeline")).toEqual({
      event: {
        code: "0038",
        kind: "gameLog",
        text: "testNetRegexTimeline",
        time: "[12:00:00.000]",
      },
      kind: "event",
    });
    expect(parseLine(`02|${timestamp}|10000001|Player|${checksum}`)).toEqual({
      event: { kind: "player", playerId: "10000001", time: timestamp },
      kind: "event",
    });
    expect(
      parseLine(`27|${timestamp}|10000001|Player|0000|0000|00A9|0000|0000|0000|${checksum}`),
    ).toEqual({
      event: {
        kind: "headMarker",
        markerId: "00A9",
        target: "Player",
        targetId: "10000001",
        time: timestamp,
      },
      kind: "event",
    });
  });

  it("preserves action identity and target indices for both ability types", () => {
    for (const type of ["21", "22"]) {
      expect(parseLine(abilityLine(type, "1", "8"))).toEqual({
        event: {
          ability: "Attack",
          abilityId: "3FC4",
          actionSequence: "ABCDEF01",
          kind: "ability",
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
