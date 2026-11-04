import examples from "$project/tests/fixtures/protocol-log-examples.json";
import { replay } from "$src/engine/replay";
import { expect, it, vi } from "vite-plus/test";

import { registeredMechanics } from "./registered-mechanics";

vi.setConfig({ testTimeout: 5000 });

it.each([{ closes: false }, { closes: true }])(
  "owns a subsequent Grand Cross warning on the observed cast clock",
  ({ closes }) => {
    const { encounter } = registeredMechanics.cross(
        { language: "en", playerId: "10FF0001" },
        "123",
      ),
      sourceId = "grand-cross-raidwide",
      ability = examples.find(({ line, name }) => name === "Ability" && line.startsWith("21|")),
      cast = examples.find(({ line, name }) => name === "StartsUsing" && line.startsWith("20|"));
    if (ability === undefined || cast === undefined) {
      throw new Error("Missing action or cast fixture.");
    }
    const log = (sequence: number, elapsedMs: number, line: string) => ({
        sourceId,
        sequence,
        elapsedMs,
        kind: "log",
        imported: false,
        line,
      }),
      { frames } = replay.runOrdered(encounter, sourceId, [
        log(0, 0, "[12:00:00.000] Territory 01:123:Example"),
        log(1, 1, ability.line.replace("|F67|", "|BB14|")),
        log(2, 6801, cast.line.replace("|F63|", "|BB14|").replace("|4.70|", "|8.00|")),
        { sourceId, sequence: 3, elapsedMs: 9801, kind: closes ? "sourceLost" : "tick" },
      ]);
    expect(frames[2]?.state.session.logRuleTasks[0]?.dueMs).toBe(9801);
    const warnings = frames[3]?.state.session.alertChanges.flatMap((change) =>
      change.kind === "upsert" ? [change.alert.dueMs] : [],
    );
    expect(warnings).toEqual(closes ? [] : [9801]);
  },
);
