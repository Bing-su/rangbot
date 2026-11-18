import type { RuleContext } from "$src/content/api";
import { registry } from "$src/content/registry";
import { session } from "$src/engine/session/session";
import { expect, expectTypeOf, it, vi } from "vite-plus/test";

import { type Settings, settings } from "./settings";
import type { State } from "./state";

vi.setConfig({ testTimeout: 5000 });

const r12s = registry.find(({ id }) => id === "dt-raid-r12s");
if (r12s === undefined) {
  throw new Error("Missing R12S registration");
}

it("derives every R12S default and typed value from the settings declaration", () => {
  const { options } = session.create(r12s.encounter).triggerContext;
  for (const option of settings.options) {
    expect(options[option.id]).toBe(option.defaultValue);
  }
  type Options = RuleContext<"StartsUsing", State, Settings>["context"]["options"];
  expectTypeOf<Options["replication2Strategy"]>().toEqualTypeOf<
    "none" | "dn" | "banana" | "nukemaru"
  >();
  expectTypeOf<Options["uptimeKnockbackStrat"]>().toEqualTypeOf<boolean>();
});

for (const option of settings.options) {
  const key = `dt-raid-r12s.${option.id}`;
  const choices =
    option.kind === "boolean" ? ["true", "false"] : option.choices.map((choice) => choice.value);
  it.each(choices)(`reads ${option.id}=%s`, (value) => {
    const { triggerContext } = session.create(r12s.encounter, {
      logLanguage: "en",
      options: { [key]: value },
    });
    expect(triggerContext.options[option.id]).toBe(
      option.kind === "boolean" ? value === "true" : value,
    );
  });
  it(`reports malformed ${option.id} instead of choosing a strategy`, () => {
    expect(() =>
      session.create(r12s.encounter, { logLanguage: "en", options: { [key]: "invalid" } }),
    ).toThrow("Invalid content option");
  });
}
