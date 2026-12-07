import {
  array,
  assert,
  boolean,
  constant,
  constantFrom,
  integer,
  oneof,
  option,
  property,
  record,
} from "fast-check";
import { expect, it, vi } from "vite-plus/test";

import { alertPresentation } from "./alert-presentation";

vi.setConfig({ testTimeout: 5000 });

const outputId = constantFrom("left", "right", "boss"),
  changes = array(
    oneof(
      record({ kind: constant("retract" as const), id: outputId }),
      record({
        kind: constant("upsert" as const),
        operation: constantFrom("emitted", "updated", "restored"),
        id: outputId,
        alert: record({
          dueMs: integer({ min: 0, max: 10_000 }),
          instruction: constant(undefined),
          messageKey: constantFrom("left", "right", "warning"),
          display: option(boolean(), { nil: undefined }),
          speechKey: option(constantFrom("warning", "custom"), { nil: undefined }),
          sound: option(constant("powerUp" as const), { nil: undefined }),
        }),
      }),
    ),
    { maxLength: 32 },
  ),
  activeAlerts = [
    { dueMs: 0, instruction: undefined, messageKey: "unowned" },
    { dueMs: 0, instruction: undefined, messageKey: "previous", outputId: "left" },
  ];

it("keeps only each owner's final visible write and drops retracted announcements without mutating inputs", () => {
  assert(
    property(changes, (batch) => {
      const before = structuredClone({ active: activeAlerts, batch }),
        result = alertPresentation.apply(activeAlerts, batch),
        untouched = activeAlerts.filter(
          (alert) => !batch.some((change) => change.id === alert.outputId),
        ),
        // Look ahead for final writes instead of repeating the production reducer's forward updates.
        finalWrites = batch.filter(
          (change, index) => !batch.slice(index + 1).some((later) => later.id === change.id),
        ),
        expected = finalWrites.flatMap((change) => {
          if (change.kind === "retract" || change.alert.display === false) {
            return [];
          }
          return [{ ...change.alert, outputId: change.id }];
        }),
        announcedIds = finalWrites
          .filter((change) => {
            if (change.kind === "retract") {
              return false;
            }
            const history = batch.filter((candidate) => candidate.id === change.id),
              retraction = history.map((candidate) => candidate.kind).lastIndexOf("retract");
            return history
              .slice(retraction + 1)
              .some(
                (candidate) =>
                  candidate.kind === "upsert" &&
                  (candidate.alert.speechKey !== undefined ||
                    candidate.alert.sound !== undefined ||
                    (candidate.operation === "emitted" && candidate.alert.display !== false)),
              );
          })
          .map((change) => change.id);
      expect(result.visible).toEqual(untouched.concat(expected));
      expect(new Set(result.announce.map((alert) => alert.outputId))).toEqual(
        new Set(announcedIds),
      );
      expect(result.announce).toHaveLength(announcedIds.length);
      expect({ active: activeAlerts, batch }).toEqual(before);
    }),
    { numRuns: 100, examples: [[[]]] },
  );
});

it("preserves final visible rows across batch splits", () => {
  assert(
    property(changes, integer({ min: 0, max: 32 }), (batch, split) => {
      const whole = alertPresentation.apply(activeAlerts, batch),
        first = alertPresentation.apply(activeAlerts, batch.slice(0, split)),
        second = alertPresentation.apply(first.visible, batch.slice(split));
      // Audio is intentionally scoped to a batch; only the final visible rows are partition-invariant.
      expect(second.visible).toEqual(whole.visible);
    }),
    { numRuns: 100, examples: [[[], 0]] },
  );
});

it.each([
  { speechKey: "warning" },
  { sound: "powerUp" as const },
  { speechKey: "warning", sound: "powerUp" as const },
])("keeps owned audio-only alerts out of visible rows with %j", (audio) => {
  const visible = { dueMs: 1, instruction: undefined, messageKey: "warning" },
    first = alertPresentation.apply(
      [],
      [{ kind: "upsert", operation: "emitted", id: "warning", alert: visible }],
    ),
    hidden = { ...visible, display: false, ...audio },
    hiddenFirst = alertPresentation.apply(
      [],
      [{ kind: "upsert", operation: "emitted", id: "warning", alert: hidden }],
    ),
    updated = alertPresentation.apply(first.visible, [
      { kind: "upsert", operation: "updated", id: "warning", alert: hidden },
    ]),
    retracted = alertPresentation.apply(updated.visible, [
      { kind: "upsert", operation: "updated", id: "warning", alert: hidden },
      { kind: "retract", id: "warning" },
    ]);
  expect(first.visible).toHaveLength(1);
  expect(hiddenFirst.visible).toEqual([]);
  expect(hiddenFirst.announce).toEqual([{ ...hidden, outputId: "warning" }]);
  expect(updated.visible).toEqual([]);
  expect(updated.announce).toEqual([{ ...hidden, outputId: "warning" }]);
  expect(retracted).toEqual({ visible: [], announce: [] });
});

it("updates owned alerts silently and drops retracted announcements before presentation", () => {
  const initial = { dueMs: 1, instruction: undefined, messageKey: "first", speechKey: "first" },
    first = alertPresentation.apply(
      [],
      [{ alert: initial, id: "owned-alert", kind: "upsert", operation: "emitted" }],
    ),
    update = alertPresentation.apply(first.visible, [
      {
        alert: { ...initial, messageKey: "updated", speechKey: undefined },
        id: "owned-alert",
        kind: "upsert",
        operation: "updated",
      },
    ]),
    removed = alertPresentation.apply(update.visible, [{ id: "owned-alert", kind: "retract" }]),
    cancelled = alertPresentation.apply(
      [],
      [
        { alert: initial, id: "owned-alert", kind: "upsert", operation: "emitted" },
        { id: "owned-alert", kind: "retract" },
      ],
    );
  expect(first.announce).toEqual([{ ...initial, outputId: "owned-alert" }]);
  expect(update.visible).toMatchObject([{ messageKey: "updated", outputId: "owned-alert" }]);
  expect(update.announce).toEqual([]);
  expect(removed.visible).toEqual([]);
  expect(cancelled).toEqual({ announce: [], visible: [] });
});

it("announces the latest text once when an alert changes before presentation", () => {
  const first = { dueMs: 100, instruction: undefined, messageKey: "left", speechKey: "left" },
    correction = { ...first, dueMs: 200, messageKey: "right", speechKey: undefined },
    result = alertPresentation.apply(
      [],
      [
        { alert: first, id: "direction", kind: "upsert", operation: "emitted" },
        { alert: correction, id: "direction", kind: "upsert", operation: "updated" },
      ],
    );
  expect(result.visible).toEqual([{ ...correction, outputId: "direction" }]);
  expect(result.announce).toEqual([
    { ...correction, dueMs: first.dueMs, outputId: "direction", speechKey: "right" },
  ]);
});
