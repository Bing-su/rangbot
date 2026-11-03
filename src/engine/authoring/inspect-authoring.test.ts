import { profile } from "$project/docs/examples/trigger-authoring/profile";
import { encounter } from "$project/docs/examples/trigger-authoring/rules";
import blackHole from "$src/content/pilots/complex/black-hole.kdl?raw";
import english from "$src/content/pilots/complex/en.toml?raw";
import grandCross from "$src/content/pilots/complex/grand-cross.kdl?raw";
import helloWorld from "$src/content/pilots/complex/hello-world.kdl?raw";
import korean from "$src/content/pilots/complex/ko.toml?raw";
import { expect, it, vi } from "vite-plus/test";

import { authoringTypes as types } from "./authoring-types";
import { inspect } from "./inspect-authoring";

vi.setConfig({ testTimeout: 5000 });

const sources = {
  catalogs: { en: english, ko: korean },
  eventIds: types.eventIds([blackHole, grandCross, helloWorld]),
  eventSchemas: profile.eventSchemas,
};

it("validates the author's inline array against its event catalog, messages and KDL", () => {
  // Include the source file in failures so authors can navigate directly from check:content.
  expect(inspect(encounter, sources), "docs/examples/trigger-authoring/rules.ts").toEqual([]);
});

it("reports duplicate IDs, wrong-family fields, unknown KDL references and message variables", () => {
  const diagnostics = inspect(
    {
      triggers: [
        {
          alert: { messageKey: "personal", values: { wrong: 1 } },
          id: "duplicate",
          on: { effectId: "D65", kind: "StartsUsing" },
        },
        {
          alert: { messageKey: "absent" },
          id: "duplicate",
          on: { eventId: "absent", kind: "timelineCue" },
        },
      ],
    },
    sources,
  );
  expect(diagnostics).toEqual(
    expect.arrayContaining([
      expect.objectContaining({
        message: "Duplicate trigger ID",
        path: "triggers[1](duplicate).id",
      }),
      expect.objectContaining({ message: "Unknown KDL event ID: absent" }),
      expect.objectContaining({ message: "Unknown message key: absent" }),
      expect.objectContaining({ message: "Unexpected or missing message variable: action" }),
      expect.objectContaining({ message: "Unexpected or missing message variable: wrong" }),
      { message: "Unknown field", path: "triggers[0](duplicate).on[0].effectId" },
    ]),
  );
  expect(diagnostics.some((entry) => entry.path.startsWith("triggers[0](duplicate).on"))).toBe(
    true,
  );
});

it("reports invalid encounter defaults before accepting declarations", () => {
  expect(inspect({ outputDefaults: { durationMs: -1 }, triggers: [] }, sources)).toEqual([
    expect.objectContaining({ path: "encounter.outputDefaults.durationMs" }),
  ]);
});

it.each([
  { kind: [] },
  [],
  { effectId: [], kind: "GainsEffect" },
  { durationMs: 1000, kind: ["GainsEffect", "LosesEffect"] },
  { kind: "unknown" },
  { kind: 1n },
])("rejects empty alternatives and invalid event-family matches: %#", (on) => {
  expect(inspect({ triggers: [{ id: "bad", on }] }, sources).length).toBeGreaterThan(0);
});

it("accepts common-field alternatives and family-specific OR clauses", () => {
  expect(
    inspect(
      {
        triggers: [
          { id: "common", on: { effectId: ["D65", "DC6"], kind: ["GainsEffect", "LosesEffect"] } },
          {
            id: "or",
            on: [
              { effectId: "D65", kind: "GainsEffect" },
              { abilityId: "A", kind: "StartsUsing" },
            ],
          },
        ],
      },
      sources,
    ),
  ).toEqual([]);
});
