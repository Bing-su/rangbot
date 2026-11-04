import { profile as sdk } from "$project/docs/examples/trigger-authoring/profile";
import { describe, expect, it, vi } from "vite-plus/test";

import { parseLine } from "./parsed-log";

vi.setConfig({ testTimeout: 5000 });

const time = "2026-11-03T12:00:00+09:00",
  words = ["3E", "0", "750003", "565D0000", ...Array<string>(10).fill("0"), "", ""],
  fields = [
    ...words,
    // Target lookup was unavailable for HP and X; the reported MP zero is a real value.
    "",
    "",
    "0",
    "10000",
    "",
    "",
    "",
    "-1.25",
    "5",
    "-2",
    "123",
    "456",
    "789",
    "1000",
    "",
    "",
    "-1.2E-4",
    "20",
    "30",
    "0.5",
    "ABCDEF",
    "0",
    "1",
    "00",
    "",
    "01",
    "5678",
    "1234",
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
          metadata: {
            actionAnimationId: "1234",
            actionId: "5678",
            animationLockTime: "0.600",
            effectDisplayType: "01",
            ownerId: "00",
            ownerName: "",
            rotationHex: "8D5A",
          },
          sourceSnapshot: {
            currentHp: 123,
            currentMp: 789,
            heading: 0.5,
            maxHp: 456,
            maxMp: 1000,
            x: -0.00012,
            y: 20,
            z: 30,
          },
          targetSnapshot: {
            currentHp: "",
            currentMp: 0,
            heading: -2,
            maxHp: "",
            maxMp: 10000,
            x: "",
            y: -1.25,
            z: 5,
          },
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
    // The owner name is field 48, with the first eight fields already in the line prefix.
    const ownedFields = [...fields];
    ownedFields[40] = "Owning Player";
    for (const line of [network(ownedFields, "22"), display(ownedFields, "AOEActionEffect 16")]) {
      const parsed = parseLine(line);
      if (parsed.kind !== "event" || parsed.event.kind !== "NetworkAOEAbility") {
        throw new Error("Expected action-effect evidence");
      }
      expect(parsed.event.lineType).toBe("22");
      expect(parsed.event.messageType).toBe("AOEActionEffect");
      expect(parsed.event.metadata).toMatchObject({
        actionAnimationId: "1234",
        ownerName: "Owning Player",
      });
      expect(parsed.event.sourceSnapshot.x).toBe(-0.00012);
      expect(parsed.event.targetSnapshot.currentMp).toBe(0);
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
    network().replace("|123|456|", "|-1|456|"),
    display().replace(":-1.2E-4:", ":1E999:"),
    network().replace(time, "[12:00:00.000]"),
    display().replace("[12:00:00.000]", "[25:00:00.000]"),
  ])("rejects malformed recognized action records", (line) => {
    expect(parseLine(line)).toEqual({ kind: "invalid" });
  });

  it("prevents a consumer from changing action evidence seen by other consumers", () => {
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
    expect(Reflect.set(parsed.event.metadata, "ownerName", "Changed")).toBe(false);
    expect(Reflect.set(parsed.event.sourceSnapshot, "x", 0)).toBe(false);
    expect(Reflect.set(parsed.event.targetSnapshot, "currentHp", 0)).toBe(false);
  });
});
