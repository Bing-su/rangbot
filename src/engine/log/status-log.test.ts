import { parseLine } from "$project/tests/helpers/parsed-log";
import { describe, expect, it, vi } from "vite-plus/test";

import { logEvent } from "./log-event";

vi.setConfig({ testTimeout: 5000 });

const checksum = "0123456789abcdef",
  timestamp = "2026-11-03T12:00:01+09:00",
  gain = `26|${timestamp}|D71|Effect: Variant|12.50|40000001||10000001|Player|0A|50000|60000|${checksum}`,
  loss = `30|${timestamp}|D71|Effect: Variant|opaque|40000001||10000001|Player|0A|0|0||${checksum}`,
  displayGain =
    "[12:00:01.000] StatusAdd 1A:D71:Effect: Variant:12.50:40000001::10000001:Player:0A:50000:60000",
  displayLoss =
    "[12:00:01.000] StatusRemove 1E:D71:Effect: Variant:opaque:40000001::10000001:Player:0A:0:0:";

describe("status-effect observations", () => {
  it.each([gain, displayGain])("preserves every defined gain field in either wire form", (line) => {
    const parsed = parseLine(line);
    expect(parsed).toMatchObject({
      event: {
        count: "0A",
        durationMs: 12_500,
        effect: "Effect: Variant",
        effectId: "D71",
        kind: "GainsEffect",
        source: "",
        sourceId: "40000001",
        sourceMaxHp: 60_000,
        target: "Player",
        targetId: "10000001",
        targetMaxHp: 50_000,
      },
      kind: "event",
    });
    if (parsed.kind !== "event") {
      throw new Error("Expected a parsed status event");
    }
    expect(logEvent.schema.parse(parsed.event)).toEqual(parsed.event);
  });

  it.each([loss, displayLoss])("does not invent duration or HP semantics for removal", (line) => {
    const result = parseLine(line);
    expect(result).toMatchObject({
      event: { count: "0A", effect: "Effect: Variant", effectId: "D71", kind: "LosesEffect" },
      kind: "event",
    });
    if (result.kind !== "event") {
      throw new Error("Expected a parsed removal");
    }
    expect(result.event).not.toHaveProperty("durationMs");
    expect(result.event).not.toHaveProperty("sourceMaxHp");
  });

  it.each([
    "26|2020-04-24T10:00:03.1370000-08:00|8D1|Lightsteeped|39.95|E0000000||10FF0001|Tini Poutini|01|103650|||ba7a8b1ffce9f0f57974de250e9da307",
    "[10:00:03.137] StatusAdd 1A:8D1:Lightsteeped:39.95:E0000000::10FF0001:Tini Poutini:01:103650::",
  ])("accepts blank source HP for the unknown actor in the pinned StatusAdd example", (line) => {
    expect(parseLine(line)).toMatchObject({
      event: { kind: "GainsEffect", sourceMaxHp: null, targetMaxHp: 103_650 },
      kind: "event",
    });
    // A failed combatant lookup leaves HP blank even when the source ID is known.
    expect(parseLine(line.replace("E0000000", "40000001"))).toMatchObject({
      event: { kind: "GainsEffect", sourceId: "40000001", sourceMaxHp: null },
      kind: "event",
    });
  });

  it("preserves an explicitly reported zero source HP", () => {
    expect(parseLine(gain.replace("|60000|", "|0|"))).toMatchObject({
      event: { sourceMaxHp: 0 },
      kind: "event",
    });
  });

  it("preserves source timestamps and permits zero duration", () => {
    expect(parseLine(gain.replace("|12.50|", "|0|"))).toMatchObject({
      event: { durationMs: 0, time: timestamp },
    });
    expect(parseLine(displayGain)).toMatchObject({ event: { time: "[12:00:01.000]" } });
  });

  it.each([
    gain.replace(checksum, "bad"),
    gain.replace(timestamp, "[12:00:01.000]"),
    gain.replace("|12.50|", "|-1|"),
    gain.replace("|12.50|", "|Infinity|"),
    gain.replace("|50000|", "||"),
    gain.replace("|50000|", "|unknown|"),
    gain.replace("|50000|", "|9007199254740992|"),
    gain.replace("|0A|", "|not-hex|"),
    displayGain.replace("[12:00:01.000]", "[25:00:00.000]"),
    "[12:00:01.000] StatusAdd 1A:truncated",
    "[12:00:01.000] StatusRemove 1E:truncated",
    `26|${timestamp}|D71|Effect|${checksum}`,
    `30|${timestamp}|D71|Effect|${checksum}`,
  ])("rejects malformed recognized records", (line) => {
    expect(parseLine(line)).toEqual({ kind: "invalid" });
  });

  it("ignores status-looking text outside the record prefix", () => {
    expect(parseLine(`[12:00:01.000] Unrelated: ${displayGain}`)).toEqual({ kind: "ignored" });
  });
});
