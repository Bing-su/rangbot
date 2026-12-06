import { parseLine } from "$project/tests/helpers/parsed-log";
import { actionExecutionKey } from "$src/engine/log/action-execution";
import { describe, expect, it, vi } from "vite-plus/test";

import { timelineDocument } from "./timeline-document";
import { timelineInput } from "./timeline-input";
import { timelineRuntime as runtime } from "./timeline-runtime";

vi.setConfig({ testTimeout: 5000 });

const read = (body: string) =>
    timelineDocument.read(`timeline 2 "Input" {
${body}
}`),
  map = (line: string) => {
    const parsed = parseLine(line);
    if (parsed.kind !== "event") {
      throw new Error("Expected a parsed event");
    }
    return timelineInput.observation(parsed.event);
  };

it("tracks execution identities for every supported width in an ability regex", () => {
  const document = read('start Ability { regex id "(?:A123|0000B123)"; }');
  const { abilityExecutionFilter } = timelineInput.inspect(document);
  expect(timelineInput.tracksAbilityExecution(abilityExecutionFilter, "40000001", "A123")).toBe(
    true,
  );
  expect(timelineInput.tracksAbilityExecution(abilityExecutionFilter, "40000001", "B123")).toBe(
    true,
  );
  expect(timelineInput.tracksAbilityExecution(abilityExecutionFilter, "40000001", "C123")).toBe(
    false,
  );
});

it("uses the spawn's tether and parent fields in both producer forms", () => {
  const document = read(`phase black-hole {
  step staging {
      enter SpawnNpcExtra tetherId="0054" parentId="400000CD" resume-at=5
      event tethered 5 name="Black hole tether"
  }
}
`);
  expect(timelineInput.inspect(document).diagnostics).toEqual([]);
  const initial = runtime.create(document);
  const wrongParent = map("[00:00:01.000] 272 110:400000ab:400000ce:0054:1a");
  expect(
    runtime.step(initial, { atMs: 1000, kind: "advance", signals: [wrongParent] }).running,
  ).toBe(false);
  for (const line of [
    "[00:00:01.000] 272 110:400000ab:400000cd:0054:1a",
    "272|2026-11-02T00:00:01.000Z|400000ab|400000cd|0054|1a|0123456789ABCDEF",
  ]) {
    const signal = map(line);
    expect(signal).toEqual({
      kind: "SpawnNpcExtra",
      fields: { id: "400000AB", parentId: "400000CD", tetherId: "0054", animationState: "1A" },
    });
    const next = runtime.step(initial, { atMs: 1000, kind: "advance", signals: [signal] });
    expect(next.phaseId).toBe("black-hole/staging");
    expect(next.cues.map(({ eventId }) => eventId)).toEqual(["black-hole/staging/tethered"]);
  }
});

it("compares literal marker IDs by value and lets regexes inspect their spelling", () => {
  const literal = runtime.create(read('start HeadMarker id="a9"')),
    regex = runtime.create(read('start HeadMarker { regex id "00A9"; }'));
  for (const [id, regexMatches] of [
    ["00a9", true],
    ["a9", false],
  ] as const) {
    const signal = map(`27|2026-11-02T00:00:00.000Z|10000001|Player|0|0|${id}|0|0123456789ABCDEF`),
      input = { atMs: 0, kind: "advance" as const, signals: [signal] };
    expect(runtime.step(literal, input).running).toBe(true);
    expect(runtime.step(regex, input).running).toBe(regexMatches);
  }
});

describe("structured timeline input profile", () => {
  it("starts and resets a timeline from numbered system messages", () => {
    const document = read(`start SystemLogMessage id="7DC" param1="141E"
wipe SystemLogMessage id="7DE"
phase prishe {
    step opening {
        enter SystemLogMessage id="7DC" param1="141E"
    }
}
`);
    const initial = runtime.create(document);
    const unrelated = map("41|2026-11-02T00:00:01.000Z|80000001|7dc|0|141f|0|0123456789ABCDEF");
    const opening = map("41|2026-11-02T00:00:02.000Z|80000001|7dc|0|141e|0|0123456789ABCDEF");
    const reset = map("41|2026-11-02T00:00:03.000Z|80000001|7de|0|0|0|0123456789ABCDEF");

    expect(timelineInput.inspect(document).diagnostics).toEqual([]);
    expect(
      runtime.step(initial, { atMs: 1000, kind: "advance", signals: [unrelated] }).running,
    ).toBe(false);
    const running = runtime.step(initial, { atMs: 2000, kind: "advance", signals: [opening] });
    expect(running.phaseId).toBe("prishe/opening");
    expect(runtime.step(running, { atMs: 3000, kind: "advance", signals: [reset] }).running).toBe(
      false,
    );
  });

  it("enters a phase from either combatant-add representation with exact producer identifiers", () => {
    const display =
      "[00:00:01.000] AddCombatant 03:400000ab:Understudy:1a:46:000000cd:28:Jenova:123:19200:1:1:0:0:0:0:100:100:0:0";
    const network =
      "03|2026-11-02T00:00:01.000Z|400000ab|Understudy|1a|46|000000cd|28|Jenova|123|19200|1|1|0|0|0|0|100|100|0|0|0123456789ABCDEF";
    const expected = {
      kind: "AddedCombatant",
      fields: {
        id: "400000AB",
        name: "Understudy",
        npcBaseId: "19200",
        npcNameId: "123",
        job: "1A",
        level: "46",
        ownerId: "000000CD",
        worldId: "28",
      },
    };
    expect(map(display)).toEqual(expected);
    expect(map(network)).toEqual(expected);
    const document = read(
      `start "StartsUsing" id="A123"
phase first {
    step main {
        enter "StartsUsing" id="A123"
    }
}
phase staging {
    step main {
        enter "AddedCombatant" name="Understudy" npcBaseId="19200" npcNameId="123" job="1A" level="46" ownerId="000000CD" worldId="28" from="first/main"
        event clones 0 name="Clones"
    }
}
`,
    );
    const active = runtime.step(runtime.create(document), {
      atMs: 0,
      kind: "advance",
      signals: [{ kind: "StartsUsing", fields: { id: "A123" } }],
    });
    expect(timelineInput.inspect(document).diagnostics).toEqual([]);
    for (const line of [display, network]) {
      const next = runtime.step(active, { atMs: 1000, kind: "advance", signals: [map(line)] });
      expect(next.cues.map((cue) => cue.eventId)).toEqual(["staging/main/clones"]);
    }
  });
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

  it("enters a survivor phase from either numbered death record form", () => {
    const document = read(
        `start "StartsUsing" id="A123"
phase duo {
    step main {
        enter "StartsUsing" id="A123"
    }
}
phase solo {
    step main {
        enter "WasDefeated" target="Fallen" targetId="400000AB" from="duo/main"
        event survivor 0 name="Survivor"
    }
}
`,
      ),
      start = map(
        "[00:00:00.000] StartsCasting 14:40000001:Boss:a123:Cast:10000001:Player:3.0:0:0:0:0",
      ),
      active = runtime.step(runtime.create(document), {
        atMs: 0,
        kind: "advance",
        signals: [start],
      });
    expect(timelineInput.inspect(document).diagnostics).toEqual([]);
    for (const line of [
      "25|2026-11-02T00:00:01.000Z|400000ab|Fallen|100000cd|Player|0123456789ABCDEF",
      "[00:00:01.000] Death 19:400000ab:Fallen:100000cd:Player",
    ]) {
      const signal = map(line),
        next = runtime.step(active, { atMs: 1000, kind: "advance", signals: [signal] });
      expect(signal?.fields).toEqual({
        source: "Player",
        sourceId: "100000CD",
        target: "Fallen",
        targetId: "400000AB",
      });
      expect(next.cues.map((cue) => cue.eventId)).toEqual(["solo/main/survivor"]);
    }
  });

  it("starts a timeline from the NPC dialogue ID in either log representation", () => {
    const document = read('start "NpcYell" npcNameId="02D2" npcYellId="07AF"');
    expect(timelineInput.inspect(document).diagnostics).toEqual([]);
    for (const line of [
      "266|2026-11-02T00:00:00.000Z|4001f001|02d2|07af|0123456789ABCDEF",
      "[00:00:00.000] 266 10A:4001f001:02d2:07af",
    ]) {
      const signal = map(line),
        frame = runtime.step(runtime.create(document), {
          atMs: 0,
          kind: "advance",
          signals: [signal],
        });
      expect(signal?.fields).toEqual({ npcId: "4001F001", npcNameId: "02D2", npcYellId: "07AF" });
      expect(frame.running).toBe(true);
    }
  });

  it("starts a timeline from battle dialogue while preserving milliseconds and IDs", () => {
    const document = read('start "BattleTalk2" instanceContentTextId="840C" displayMs="5000"');
    expect(timelineInput.inspect(document).diagnostics).toEqual([]);
    for (const line of [
      "267|2026-11-02T00:00:00.000Z|40000001|80034e2b|02ce|840c|5000|0|2|0|0|0123456789ABCDEF",
      "[00:00:00.000] 267 10B:40000001:80034e2b:02ce:840c:5000:0:2:0:0",
    ]) {
      const signal = map(line),
        frame = runtime.step(runtime.create(document), {
          atMs: 0,
          kind: "advance",
          signals: [signal],
        });
      expect(signal?.fields).toEqual({
        displayMs: "5000",
        instance: "80034E2B",
        instanceContentTextId: "840C",
        npcId: "40000001",
        npcNameId: "02CE",
      });
      expect(frame.running).toBe(true);
    }
  });

  it("lets countdown cancellation close an authored preparation schedule", () => {
    const document = read(`start "Countdown" result="00" countdownTime="13"
finish "CountdownCancel" id="10FF0001"
event "ready" 13 name="Ready"
`),
      start = map("[00:00:00.000] 268 10C:10ff0001:0036:13:00:Player"),
      cancel = map("269|2026-11-02T00:00:01.000Z|10ff0001|0036|Player|0123456789ABCDEF"),
      active = runtime.step(runtime.create(document), {
        atMs: 0,
        kind: "advance",
        signals: [start],
      }),
      stopped = runtime.step(active, { atMs: 1000, kind: "advance", signals: [cancel] });
    expect(timelineInput.inspect(document).diagnostics).toEqual([]);
    expect(runtime.upcoming(active, 1)).toMatchObject([{ eventId: "ready", remainingMs: 13_000 }]);
    expect(stopped.running).toBe(false);
    expect(runtime.upcoming(stopped, 1)).toEqual([]);
  });

  it("keeps actor control categories, parameters and packet families distinct", () => {
    const document = read('start "ActorControlExtra" category="0197" param1="1E44"'),
      extra = map("[00:00:00.000] 273 111:40000001:0197:1e44:0:0:0"),
      self = map("274|2026-11-02T00:00:00.000Z|40000001|0197|1e44|0|0|0|00a|b|0123456789ABCDEF"),
      starts = (signal: ReturnType<typeof map>) =>
        runtime.step(runtime.create(document), { atMs: 0, kind: "advance", signals: [signal] })
          .running;
    expect(timelineInput.inspect(document).diagnostics).toEqual([]);
    expect(extra?.fields).toMatchObject({ category: "0197", id: "40000001", param1: "1E44" });
    expect(self?.fields).toMatchObject({ param5: "00A", param6: "B" });
    expect(starts(extra)).toBe(true);
    expect(starts(self)).toBe(false);
  });

  it("cancels an authored cast schedule only for the matching source and cast", () => {
    const document = read(`start "StartsUsing" id="408D"
finish "NetworkCancelAbility" id="408D" sourceId="40000001" reason="Cancelled"
event "impact" 2 name="Impact"
`),
      cast = map(
        "[00:00:00.000] StartsCasting 14:40000001:Boss:408D:Cast:10000001:Player:2.0:0:0:0:0",
      ),
      cancel = map("[00:00:01.000] CancelAction 17:40000001:Boss:408d:Cast:Cancelled"),
      other = map("[00:00:01.000] CancelAction 17:40000002:Other:408d:Cast:Cancelled"),
      started = runtime.step(runtime.create(document), {
        atMs: 0,
        kind: "advance",
        signals: [cast],
      }),
      unrelated = runtime.step(started, { atMs: 1000, kind: "advance", signals: [other] }),
      stopped = runtime.step(unrelated, { atMs: 1000, kind: "advance", signals: [cancel] });
    expect(timelineInput.inspect(document).diagnostics).toEqual([]);
    expect(runtime.upcoming(unrelated, 1)).toMatchObject([{ eventId: "impact" }]);
    expect(runtime.upcoming(stopped, 1)).toEqual([]);
  });

  it("matches batched MapEffect flags without inventing an instance", () => {
    const parsed = map("[00:00:00.000] 257 101::0002abcd:ff::"),
      document = read('start "MapEffect" flags="0002ABCD" location="FF"'),
      constrained = read('start "MapEffect" flags="0002ABCD" location="FF" instance="0"'),
      input = { atMs: 0, kind: "advance", signals: [parsed] };
    expect(timelineInput.inspect(document).diagnostics).toEqual([]);
    expect(parsed).toEqual({
      fields: { flags: "0002ABCD", location: "FF" },
      kind: "MapEffect",
    });
    expect(runtime.step(runtime.create(document), input).running).toBe(true);
    expect(runtime.step(runtime.create(constrained), input).running).toBe(false);
  });

  it("matches the numbered tether ID and preserves actor direction", () => {
    const document = read('start "Tether" id="000A" source="Boss" target="Player"');
    expect(timelineInput.inspect(document).diagnostics).toEqual([]);
    for (const line of [
      "35|2026-11-02T00:00:00.000Z|40003202|Boss|10ff0001|Player|0000|0000|000a|10029769|000F|0000|0123456789ABCDEF",
      "[00:00:00.000] Tether 23:40003202:Boss:10ff0001:Player:0000:0000:000a:10029769:000F:0000",
    ]) {
      const signal = map(line),
        frame = runtime.step(runtime.create(document), {
          atMs: 0,
          kind: "advance",
          signals: [signal],
        });
      expect(signal?.fields).toMatchObject({
        id: "000A",
        sourceId: "40003202",
        targetId: "10FF0001",
      });
      expect(frame.running).toBe(true);
    }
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
    expect(map("01|2026-11-02T00:00:00.000Z|35a|Zone|0123456789ABCDEF")).toEqual({
      fields: { id: "35A", name: "Zone" },
      kind: "ChangeZone",
    });
  });

  it("projects either effect family and keeps the later row's target", () => {
    const snapshot = {
      currentHp: "",
      currentMp: "",
      heading: "",
      maxHp: "",
      maxMp: "",
      x: "",
      y: "",
      z: "",
    } as const;
    const event = {
      ability: "Hit",
      abilityId: "a123",
      actionSequence: "1",
      effects: Array.from({ length: 8 }, () => ({ flags: "0", value: "0" })),
      kind: "Ability",
      lineType: "21",
      messageType: "ActionEffect",
      metadata: {
        actionAnimationId: "a123",
        actionId: "a123",
        animationLockTime: "0.600",
        effectDisplayType: "01",
        ownerId: "00",
        ownerName: "",
        rotationHex: "8D5A",
      },
      source: "Boss",
      sourceId: "40000001",
      sourceSnapshot: snapshot,
      target: "Player",
      targetCount: 2,
      targetId: "10000001",
      targetIndex: 0,
      targetSnapshot: snapshot,
      time: "[00:00:00.000]",
    } as const;
    const laterRow = {
      ...event,
      kind: "NetworkAOEAbility",
      lineType: "22",
      messageType: "AOEActionEffect",
      actionSequence: "00000001",
      abilityId: "0000A123",
      sourceId: "000040000001",
      targetIndex: 1,
      targetId: "10000002",
    } as const;
    expect(timelineInput.observation(event)?.kind).toBe("Ability");
    expect(timelineInput.observation(laterRow)).toMatchObject({
      kind: "Ability",
      fields: { targetId: "10000002" },
    });
    expect(actionExecutionKey(laterRow)).toBe(actionExecutionKey(event));
  });

  it("reports every unsupported requirement, including inactive alternatives and exits", () => {
    const document = read(
        `start "Ability" id="START"
phase one {
    step main {
        enter "Ability" id="START"
        branch order open=0 close=1 {
            option left {
                when "Ability" id="LEFT"
            }
            option right {
                when "Ability" id="RIGHT"
                loop loop start=0 every=5 {
                    until "RSVData" key="EXIT" at=1
                    event event 1 name="Event" {
                        sync 1 "Ability" x="10"
                    }
                }
            }
        }
    }
}
phase next {
    step main {
        enter "Ability" id="NEXT" from="one/main"
        event exit 1 name="Exit" {
            sync 1 "GainsEffect" id="123"
        }
    }
}
`,
      ),
      result = timelineInput.inspect(document);
    expect(result.diagnostics).toEqual([
      { field: undefined, kind: "RSVData", reason: "unsupported-kind" },
      { field: "x", kind: "Ability", reason: "unsupported-field" },
      { field: "id", kind: "GainsEffect", reason: "unsupported-field" },
    ]);
  });

  it("passes GameLog patterns unchanged to the host filter", () => {
    const source = `start "GameLog" code="0038" {
    field "line" "start" "begin"
}
wipe "GameLog" code="0038" line="start"
finish "GameLog" code="001D" {
    regex "line" ".*finished\\\\." ".*finish[.!]"
}
`,
      result = timelineInput.inspect(read(source)),
      unsupported = timelineInput.inspect(read(`${source}\nfinish "GameLog" code="0038"`));
    expect(result.chatRules).toEqual([
      { code: "0038", mode: "exact", text: "start" },
      { code: "0038", mode: "exact", text: "begin" },
      { code: "001D", mode: "regex", text: ".*finished\\." },
      { code: "001D", mode: "regex", text: ".*finish[.!]" },
    ]);
    expect(result.diagnostics).toEqual([]);
    expect(unsupported.chatRules).toEqual([]);
    expect(unsupported.diagnostics).toEqual([
      { field: "line", kind: "GameLog", reason: "unsupported-chat-filter" },
    ]);
  });

  it("passes backreferences through to the ACT host", () => {
    const result = timelineInput.inspect(
      read(String.raw`start "GameLog" code="001D" { regex "line" "(?:(a)|(b))+\\1"; }`),
    );
    expect(result.diagnostics).toEqual([]);
    expect(result.chatRules).toEqual([{ code: "001D", mode: "regex", text: "(?:(a)|(b))+\\1" }]);
  });

  it("maps a Director wipe from either numbered record form", () => {
    const document = read(
        `start "InCombat" inGameCombat="1"
wipe "ActorControl" command="4000000F"
phase opening {
    step main {
        enter "InCombat" inGameCombat="1"
    }
}
`,
      ),
      running = runtime.step(runtime.create(document), {
        atMs: 0,
        kind: "advance",
        signals: [map("[00:00:00.000] 260 104:0:1:0:1")],
      });
    expect(timelineInput.inspect(document).diagnostics).toEqual([]);
    expect(running.phaseId).toBe("opening/main");
    for (const line of [
      "33|2026-11-02T00:00:01.000Z|80034e6c|4000000f|b5d|00|00|00|0123456789ABCDEF",
      "[00:00:01.000] Director 21:80034e6c:4000000f:b5d:00:00:00",
    ]) {
      const signal = map(line),
        stopped = runtime.step(running, { atMs: 1000, kind: "advance", signals: [signal] });
      expect(signal?.fields).toMatchObject({
        command: "4000000F",
        data0: "B5D",
        instance: "80034E6C",
      });
      expect(stopped.running).toBe(false);
      expect(stopped.occurrences).toEqual([]);
    }
  });

  it("feeds mapped observations through the same executor used by synthetic replay", () => {
    const document = read(`start "StartsUsing" id="A123"
event "event" 0 name="Event"
`),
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
      read(`start "constructor"
wipe "Ability" {
    field "__proto__" "value"
}
`),
    );
    expect(result.diagnostics).toEqual([
      { field: undefined, kind: "constructor", reason: "unsupported-kind" },
      { field: "__proto__", kind: "Ability", reason: "unsupported-field" },
    ]);
  });
});
