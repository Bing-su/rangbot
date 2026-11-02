import { describe, expect, it } from "vite-plus/test";

import hydaelyn from "../content/encounters/06-endwalker/trials/hydaelyn-ex/timeline.kdl?raw";
import parseLine from "./parsed-log";
import timelineDocument from "./timeline-document";
import timelineInput from "./timeline-input";
import runtime from "./timeline-runtime";

const read = (body: string) => timelineDocument.read(`timeline 1 "Input" {\n${body}\n}`),
  map = (line: string) => {
    const parsed = parseLine(line);
    if (parsed.kind !== "event") {
      throw new Error("Expected a parsed event");
    }
    return timelineInput.observation(parsed.event);
  };

describe("structured timeline input profile", () => {
  it("uses the existing parser for both network and display cast forms", () => {
    const network =
        "20|2026-11-02T00:00:00.000Z|40000001|Boss|a123|Cast|10000001|Player|3.0|0|0|0|0|0123456789ABCDEF",
      display =
        "[00:00:00.000] StartsCasting 14:40000001:Boss:a123:Cast:10000001:Player:3.0:0:0:0:0",
      expected = {
        fields: {
          id: "A123",
          source: "Boss",
          sourceId: "40000001",
          target: "Player",
          targetId: "10000001",
        },
        kind: "StartsUsing",
      };
    expect(map(network)).toEqual(expected);
    expect(map(display)).toEqual(expected);
  });

  it("preserves literal chat text and marker padding without translating names", () => {
    expect(map("00|2026-11-02T00:00:00.000Z|0038||예제: 시작|0123456789ABCDEF")).toEqual({
      fields: { code: "0038", line: "예제: 시작" },
      kind: "GameLog",
    });
    expect(map("27|2026-11-02T00:00:00.000Z|10000001|대상|0|0|00a9|0|0123456789ABCDEF")).toEqual({
      fields: { id: "00A9", target: "대상", targetId: "10000001" },
      kind: "HeadMarker",
    });
    expect(map("01|2026-11-02T00:00:00.000Z|353|Zone|0123456789ABCDEF")).toBeUndefined();
  });

  it("treats only the first target as a shared execution observation", () => {
    const event = {
      ability: "Hit",
      abilityId: "a123",
      actionSequence: "1",
      kind: "ability",
      source: "Boss",
      sourceId: "40000001",
      target: "Player",
      targetCount: 2,
      targetId: "10000001",
      targetIndex: 0,
      time: "[00:00:00.000]",
    } as const;
    expect(timelineInput.observation(event)?.kind).toBe("Ability");
    expect(timelineInput.observation({ ...event, targetIndex: 1 })).toBeUndefined();
  });

  it("reports every unsupported requirement, including inactive alternatives and exits", () => {
    const document = read(`start "Ability" id="START"
phase "one" { enter "Ability" id="START"
branch "order" open=0 close=1 {
option "left" { when "Ability" id="LEFT"; }
option "right" { when "Ability" id="RIGHT"
loop "loop" start=0 every=5 { until "ActorControl" command="EXIT" at=1
event "event" 1 name="Event" { sync 1 "Ability" x="10"; }
on-exit { event "exit" 1 name="Exit" { sync 1 "GainsEffect" id="123"; }; }
}
}
}
}`),
      result = timelineInput.inspect(document);
    expect(result.diagnostics).toEqual([
      { field: undefined, kind: "ActorControl", reason: "unsupported-kind" },
      { field: "x", kind: "Ability", reason: "unsupported-field" },
      { field: undefined, kind: "GainsEffect", reason: "unsupported-kind" },
    ]);
  });

  it("derives exact host chat subscriptions and rejects regex or unbounded chat requirements", () => {
    const source = `start "GameLog" code="0038" { field "line" "start" "begin"; }
wipe "GameLog" code="0038" line="start"`,
      result = timelineInput.inspect(read(source)),
      unsupported = timelineInput.inspect(
        read(`${source}\nfinish "GameLog" code="0038" { regex "line" ".*finish"; }`),
      );
    expect(result.chatRules).toEqual([
      { code: "0038", mode: "exact", text: "start" },
      { code: "0038", mode: "exact", text: "begin" },
    ]);
    expect(result.diagnostics).toEqual([]);
    expect(unsupported.chatRules).toEqual([]);
    expect(unsupported.diagnostics).toEqual([
      { field: "line", kind: "GameLog", reason: "unsupported-chat-filter" },
    ]);
  });

  it("does not claim Hydaelyn's synthetic combat and actor control inputs are available", () => {
    const result = timelineInput.inspect(timelineDocument.read(hydaelyn));
    expect(new Set(result.diagnostics.map((item) => item.kind))).toEqual(
      new Set(["InCombat", "ActorControl"]),
    );
  });

  it("feeds mapped observations through the same executor used by synthetic replay", () => {
    const document = read('start "StartsUsing" id="A123"\nevent "event" 0 name="Event"'),
      parsed = map(
        "[00:00:00.000] StartsCasting 14:40000001:Boss:a123:Cast:10000001:Player:3.0:0:0:0:0",
      ),
      frame = runtime.step(runtime.create(document), {
        atMs: 0,
        kind: "advance",
        signals: [parsed],
      });
    expect(timelineInput.inspect(document).diagnostics).toEqual([]);
    expect(frame.cues.map((cue) => cue.eventId)).toEqual(["event"]);
  });

  it("checks the shared host subscription limit and refuses a partial subscription list", () => {
    const lines = Array.from({ length: 257 }, (_value, index) =>
        JSON.stringify(`echo ${index}`),
      ).join(" "),
      result = timelineInput.inspect(
        read(`start "GameLog" code="0038" { field "line" ${lines}; }`),
      );
    expect(result.chatRules).toEqual([]);
    expect(result.diagnostics).toEqual([
      { field: undefined, kind: "GameLog", reason: "unsupported-chat-filter" },
    ]);
  });

  it("treats inherited object names as unavailable kinds and preserves unsupported field requirements", () => {
    const result = timelineInput.inspect(
      read('start "constructor"\nwipe "Ability" { field "__proto__" "value"; }'),
    );
    expect(result.diagnostics).toEqual([
      { field: undefined, kind: "constructor", reason: "unsupported-kind" },
      { field: "__proto__", kind: "Ability", reason: "unsupported-field" },
    ]);
  });
});
