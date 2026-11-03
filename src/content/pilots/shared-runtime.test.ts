import examples from "$project/tests/fixtures/protocol-log-examples.json";
import { mechanicPilot } from "$src/engine/pilot/mechanic-pilot";
import { pilotInput } from "$src/engine/pilot/pilot-input";
import { pilotOutput } from "$src/engine/pilot/pilot-output";
import { replay } from "$src/engine/replay";
import { expect, it, vi } from "vite-plus/test";

import { helloWorld } from "./complex/hello-world";
import timeline from "./complex/hello-world.kdl?raw";
import { hallowedDamage } from "./oopsy/hallowed-damage";

vi.setConfig({ testTimeout: 5000 });

it.each([
  { alert: "spread", cue: "helloWorld", line: "[12:00:00.000] ChatLog 00:0038::unrelated" },
  {
    alert: undefined,
    cue: "helloWorld",
    line: "[12:00:00.000] StatusRemove 1E:D65:Rot:0.00:40000001:Boss:10FF0001:Player:00:50000:50000",
  },
  {
    // A replacement with a short duration cannot inherit the old spread deadline.
    alert: undefined,
    cue: "helloWorld",
    line: "[12:00:00.000] StatusAdd 1A:D65:Rot:2.00:40000001:Boss:10FF0001:Player:00:50000:50000",
  },
  { alert: undefined, cue: undefined, line: "[12:00:00.000] ChatLog 00:0038::test-wipe" },
  { alert: undefined, cue: undefined, line: undefined },
])(
  "shares one replay across raidboss and oopsy at boundary $line",
  ({ alert, cue, line: deadlineLog }) => {
    const playerId = "10FF0001",
      sourceId = "shared-runtime",
      action = examples.find(({ name, line }) => name === "Ability" && line.startsWith("21|"));
    if (action === undefined) {
      throw new Error("Missing action fixture");
    }
    const raidboss = helloWorld.create({ language: "en" }),
      oopsy = hallowedDamage.create(),
      lines = [
        "[12:00:00.000] Territory 01:123:Example",
        "[12:00:00.000] ChangePrimaryPlayer 02:10FF0001:Player",
        action.line.replace("|F67|", "|7B55|"),
        "[12:00:00.000] StatusAdd 1A:52:Hallowed Ground:10.00:10FF0001:Player:10FF0001:Player:00:50000:50000",
        action.line.replace("|750003|4620000|", "|750003|4621000|"),
        "[12:00:00.000] StatusAdd 1A:D65:Rot:10.00:40000001:Boss:10FF0001:Player:00:50000:50000",
      ].map((rawLine, sequence) => ({
        elapsedMs: sequence,
        imported: false,
        kind: "log",
        line: rawLine,
        sequence,
        sourceId,
      })),
      // The synthetic wipe closes the same pull as the KDL cue and direct status rules.
      encounter = {
        timeline: timeline.replace(
          'start "Ability"',
          'wipe "GameLog" code="0038" line="test-wipe"\n    start "Ability"',
        ),
        zoneId: "123",
      },
      boundary = { elapsedMs: 7005, sequence: 6, sourceId },
      { frames } = replay.runOrdered(encounter, sourceId, [
        ...lines,
        deadlineLog === undefined
          ? { ...boundary, kind: "sourceLost" }
          : { ...boundary, imported: false, kind: "log", line: deadlineLog },
        { elapsedMs: 7005, kind: "tick", sequence: 7, sourceId },
      ]),
      present = pilotOutput.connectGroup({
        oopsy: pilotOutput.bind(sourceId, oopsy),
        raidboss: pilotOutput.bind(sourceId, raidboss),
      });
    let oopsyFrame = mechanicPilot.create(oopsy.initial, sourceId),
      raidFrame = mechanicPilot.create(raidboss.initial, sourceId),
      visible: Parameters<typeof pilotOutput.apply>[0] = [];
    for (const frame of frames) {
      const accepted = pilotInput.prepare(frame);
      oopsyFrame = pilotInput.stepAccepted(oopsyFrame, oopsy, accepted);
      raidFrame = pilotInput.stepAccepted(raidFrame, raidboss, accepted);
    }
    for (const frame of frames) {
      visible = pilotOutput.apply(visible, present(frame)).visible;
    }
    expect(raidFrame.alerts["hello-world/timeline"]?.messageKey).toBe(cue);
    expect(raidFrame.alerts["hello-world/spread"]?.messageKey).toBe(alert);
    expect(visible.map(({ messageKey }) => messageKey)).toEqual(
      [cue, alert].filter((key) => key !== undefined),
    );
    const lost = deadlineLog === undefined;
    expect({ last: oopsyFrame.data.last }).toMatchObject({
      last: lost ? undefined : { damage: 0, immunity: "observed", targetId: playerId },
    });
    expect([raidFrame.halted, oopsyFrame.halted]).toEqual([lost, lost]);
    expect([raidFrame.sequence, oopsyFrame.sequence]).toEqual([7, 7]);
  },
);
