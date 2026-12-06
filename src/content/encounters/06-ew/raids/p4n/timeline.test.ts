import { parseTimeline } from "$project/scripts/cactbot/timeline-parser";
import source from "$project/tests/fixtures/cactbot/p4n.txt?raw";
import { advance } from "$project/tests/helpers/timeline-replay";
import { authoredSignal, scheduleMatches } from "$project/tests/helpers/timeline-source-parity";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineRuntime } from "$src/engine/timeline/timeline-runtime";
import { expect, it, vi } from "vite-plus/test";

import authored from "./timeline.kdl?raw";

vi.setConfig({ testTimeout: 5000 });

const document = timelineDocument.read(authored);
const original = parseTimeline({ path: "p4n.txt", source });

it("preserves fixed rows, all allowed Pinax and Shift IDs, and the repeat window", () => {
  const [opening, rotation] = document.phases;
  if (opening === undefined || rotation === undefined) {
    throw new Error("Expected an opening and a rotation");
  }
  expect(original.diagnostics).toEqual([]);
  const rows = original.rows
    .filter((row) => row.kind === "event")
    .filter((row) => row.jump?.target !== 0)
    .flatMap((row) =>
      row.signal?.fields["id"]?.[0] === "6A4[456]"
        ? [
            {
              ...row,
              signal: {
                ...row.signal,
                fields: { ...row.signal.fields, id: ["6A44", "6A45", "6A46"] },
              },
            },
          ]
        : [row],
    );
  scheduleMatches(
    rows.filter(({ atMs }) => atMs < 335900),
    opening,
    0,
  );
  scheduleMatches(
    rows
      .filter(({ atMs }) => atMs >= 335900)
      .flatMap((row) =>
        row.atMs === 335900 || row.jump !== undefined ? [{ ...row, signal: undefined }] : [row],
      ),
    rotation,
    335900,
  );
  expect(rows.find(({ atMs }) => atMs === 502700)?.jump).toEqual({ kind: "jump", target: 335900 });
  expect(rotation.enter.map(authoredSignal)).toEqual([
    {
      kind: "Ability",
      fields: { id: ["69CB"], source: ["Hesperos"] },
      atMs: 335900,
      beforeMs: 2500,
      afterMs: 2500,
    },
    {
      kind: "Ability",
      fields: { id: ["69CB"], source: ["Hesperos"] },
      atMs: 166800,
      beforeMs: 50000,
      afterMs: 50000,
    },
  ]);
});

it("corrects the repeat with observed Setting the Scene and retains an unresolved Pinax order", () => {
  const idle = timelineRuntime.create(document);
  const pull = advance(idle, 0, "InCombat", { inGameCombat: "1", isGameEntering: "1" });
  const scene = { id: "69CB", source: "Hesperos" };
  const rotation = advance(pull, 335900, "Ability", scene);
  const repeat = advance(rotation, 506000, "Ability", scene);
  expect(repeat.serial).toBeGreaterThan(rotation.serial);
  const projection = timelineRuntime.project(repeat, { horizonMs: 50000, maxRows: 20 });
  expect(projection.rows).toContainEqual(
    expect.objectContaining({ eventId: "fight/rotation/pinax-1-3684", remainingMs: 32500 }),
  );
  expect(advance(idle, 506000, "Ability", scene).running).toBe(false);
});
