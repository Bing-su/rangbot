import { profile as sdk } from "$project/docs/examples/trigger-authoring/profile";
import { describe, expect, it, vi } from "vite-plus/test";

import { parseLine } from "./parsed-log";

vi.setConfig({ testTimeout: 5000 });

const time = "2026-11-03T12:00:00+09:00",
  words = ["3E", "0", "750003", "565D0000", ...Array<string>(10).fill("0"), "", ""],
  fields = [
    ...words,
    ...Array<string>(20).fill("0"),
    "ABCDEF",
    "0",
    "1",
    "00",
    "",
    "01",
    "ABCD",
    "ABCD",
    "0.600",
    "8D5A",
  ],
  network = (tail = fields, type = "21", target = "10000001") =>
    [
      type,
      time,
      "40000001",
      "Boss",
      "ABCD",
      "Attack: Variant",
      target,
      "",
      ...tail,
      "0123456789abcdef",
    ].join("|"),
  display = (tail = fields, type = "ActionEffect 15", target = "10000001") =>
    `[12:00:00.000] ${type}:40000001:Boss:ABCD:Attack: Variant:${target}::${tail.join(":")}`;

describe("action-effect evidence", () => {
  it("does not type an original Ability as a different record definition", () => {
    const { rule } = sdk.mechanic(() => ({}));
    const invalid = rule({
      id: "wrong-record",
      // @ts-expect-error Ability is line 21; line 22 belongs to NetworkAOEAbility.
      on: { kind: "Ability", lineType: "22" },
    });
    expect(invalid.id).toBe("wrong-record");
  });

  it.each([network(), display()])(
    "preserves shifted and unavailable slots in their original order",
    (line) => {
      expect(parseLine(line)).toMatchObject({
        event: {
          ability: "Attack: Variant",
          actionSequence: "ABCDEF",
          effects: [
            { flags: "3E", value: "0" },
            { flags: "750003", value: "565D0000" },
            ...Array.from({ length: 5 }, () => ({ flags: "0", value: "0" })),
            { flags: "", value: "" },
          ],
          kind: "Ability",
          lineType: "21",
          messageType: "ActionEffect",
        },
        kind: "event",
      });
    },
  );

  it("preserves the original NetworkAOEAbility identity and lets authors inspect effect words", () => {
    const { rule } = sdk.mechanic(() => ({})),
      ability = rule({
        condition: ({ event }) => event.effects[1]?.value === "565D0000",
        id: "effect-evidence",
        on: { kind: "NetworkAOEAbility", lineType: "22" },
      });
    for (const line of [network(fields, "22"), display(fields, "AOEActionEffect 16")]) {
      const parsed = parseLine(line);
      if (parsed.kind !== "event" || parsed.event.kind !== "NetworkAOEAbility") {
        throw new Error("Expected action-effect evidence");
      }
      expect(parsed.event.lineType).toBe("22");
      expect(parsed.event.messageType).toBe("AOEActionEffect");
      expect(
        ability.condition?.({
          event: parsed.event,
          identity: { instanceId: "mechanic", invocationId: "action", sourceId: "test" },
          nowMs: 0,
          state: {},
        }),
      ).toBe(true);
    }
  });

  it.each([network(fields, "21", ""), display(fields, "ActionEffect 15", "")])(
    "retains a blank target instead of inventing an actor",
    (line) => {
      expect(parseLine(line)).toMatchObject({ event: { target: "", targetId: "" }, kind: "event" });
    },
  );

  it.each([
    network(["not-hex", ...fields.slice(1)]),
    display([...fields.slice(0, 15), "123456789", ...fields.slice(16)]),
    network(fields.slice(0, -1)),
    display(fields.slice(0, -1)),
    network().replace(time, "[12:00:00.000]"),
    display().replace("[12:00:00.000]", "[25:00:00.000]"),
  ])("rejects malformed recognized action records", (line) => {
    expect(parseLine(line)).toEqual({ kind: "invalid" });
  });

  it("prevents a consumer from changing effect evidence seen by other consumers", () => {
    const parsed = parseLine(network());
    if (parsed.kind !== "event" || parsed.event.kind !== "Ability") {
      throw new Error("Expected action-effect evidence");
    }
    expect(Reflect.set(parsed.event.effects, "0", { flags: "0", value: "0" })).toBe(false);
    const [first] = parsed.event.effects;
    if (first === undefined) {
      throw new Error("Expected the first action effect");
    }
    expect(Reflect.set(first, "flags", "0")).toBe(false);
    expect(first.flags).toBe("3E");
  });
});
