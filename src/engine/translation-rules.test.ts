import { expect, it, vi } from "vite-plus/test";

import { translationRules } from "./translation-rules";

vi.setConfig({ testTimeout: 5000 });

it("composes independent replacements globally without repeatedly consuming its own output", () => {
  const rules = translationRules.prepare(
    [
      ["Meteor", "메테오"],
      ["\\(cast\\)", "(시전)"],
    ],
    "timeline",
  );
  for (let count = 0; count < 3; count += 1) {
    expect(translationRules.replace("Meteor / METEOR (cast)", rules)).toEqual({
      matched: true,
      text: "메테오 / 메테오 (시전)",
    });
  }
  expect(translationRules.inspect(["Meteor / METEOR (cast)"], rules)).toEqual([]);
  expect(
    translationRules.replace("A", translationRules.prepare([["A", "AA"]], "timeline")).text,
  ).toBe("AA");
});

it("checks original and translated overlap using the runtime global replacement semantics", () => {
  const overlap = translationRules.prepare(
      [
        ["Brûlée", "Wärmeentladung"],
        ["Crowd Brûlée", "Hitzeentladung"],
      ],
      "timeline",
    ),
    guarded = translationRules.prepare(
      [
        ["(?<!Crowd )Brûlée", "Wärmeentladung"],
        ["Crowd Brûlée", "Hitzeentladung"],
      ],
      "timeline",
    );
  expect(translationRules.inspect(["Brûlée/Crowd Brûlée"], overlap)).not.toEqual([]);
  expect(translationRules.inspect(["Brûlée/Crowd Brûlée"], guarded)).toEqual([]);
  expect(translationRules.replace("Brûlée/Crowd Brûlée", guarded).text).toBe(
    "Wärmeentladung/Hitzeentladung",
  );
  const cascade = translationRules.prepare(
    [
      ["Arch Inferno", "Erzinferno"],
      ["Inferno", "Fire"],
    ],
    "timeline",
  );
  expect(translationRules.inspect(["Arch Inferno"], cascade)).not.toEqual([]);
});

it("preserves scoped regex alternatives, captures and full-field boundaries", () => {
  const rules = translationRules.prepare([["Charge (\\d+)", ["돌진 $1", "충전 $1"]]], "names"),
    translated = translationRules.replace("Big Charge 2", rules),
    pattern = translationRules.wholePattern(translated.text);
  expect(pattern.test("BIG 돌진 2")).toBe(true);
  expect(pattern.test("Big 충전 2")).toBe(true);
  expect(pattern.test("충전 2")).toBe(false);
  expect(pattern.test("Big 돌진 2\n")).toBe(false);
  expect(pattern.flags).toBe("i");
});

it("keeps identity matches distinct from missing rules and validates every replacement alternative", () => {
  expect(
    translationRules.replace("Boss", translationRules.prepare([["Boss", "Boss"]], "names")),
  ).toEqual({ matched: true, text: "Boss" });
  expect(
    translationRules.replace("Other", translationRules.prepare([["Boss", "Boss"]], "names")),
  ).toEqual({ matched: false, text: "Other" });
  expect(() => translationRules.prepare([["Wave (\\d+)", ["$1", "$2"]]], "timeline")).toThrow(
    "Unknown replacement capture $2",
  );
  const rules = translationRules.prepare([["(?<wave>\\d+)", "$<wave> $$1"]], "timeline");
  expect(translationRules.replace("12", rules).text).toBe("12 $1");
  expect(() => translationRules.prepare([["[", "bad"]], "timeline")).toThrow(/regular expression/i);
});

it("checks collisions against the actual combined alias pattern", () => {
  const rules = translationRules.prepare(
    [
      ["A", ["x", "y"]],
      ["\\(\\?:", "broken"],
    ],
    "names",
  );
  expect(translationRules.inspect(["A"], rules)).not.toEqual([]);
});
