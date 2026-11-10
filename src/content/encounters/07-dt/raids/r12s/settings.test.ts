import { expect, expectTypeOf, it, vi } from "vite-plus/test";

import { r12sSettings, readR12sOptions } from "./settings";

vi.setConfig({ testTimeout: 5000 });

it("derives every R12S default and typed value from the settings declaration", () => {
  const values = readR12sOptions({});
  for (const option of r12sSettings.options) {
    expect(values[option.id]).toBe(option.defaultValue);
  }
  expectTypeOf(values.replication2Strategy).toEqualTypeOf<"none" | "dn" | "banana" | "nukemaru">();
  expectTypeOf(values.uptimeKnockbackStrat).toEqualTypeOf<boolean>();
});

for (const option of r12sSettings.options) {
  const key = `dt-raid-r12s.${option.id}`;
  const choices =
    option.kind === "boolean" ? ["true", "false"] : option.choices.map((choice) => choice.value);
  it.each(choices)(`reads ${option.id}=%s`, (value) => {
    expect(readR12sOptions({ [key]: value })[option.id]).toBe(
      option.kind === "boolean" ? value === "true" : value,
    );
  });
  it(`reports malformed ${option.id} instead of choosing a strategy`, () => {
    expect(() => readR12sOptions({ [key]: "invalid" })).toThrow("Invalid content option");
  });
}
