import examples from "$project/tests/fixtures/protocol-log-examples.json";
import { hallowedDamage } from "$project/tests/reference/hallowed-damage";
import { helloWorld } from "$project/tests/reference/hello-world";
import { legacyPilotOutput } from "$project/tests/reference/legacy-pilot-output";
import { mechanicPilot } from "$project/tests/reference/mechanic-pilot";
import { pilotInput } from "$project/tests/reference/pilot-input";
import { alertPresentation } from "$src/engine/alert-presentation";
import { replay } from "$src/engine/replay";
import { expect, it, vi } from "vite-plus/test";

import timeline from "./complex/hello-world.kdl?raw";
import { registeredMechanics } from "./complex/registered-mechanics";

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
      { encounter } = registeredMechanics.top(
        { language: "en" },
        "123",
        timeline.replace(
          'start "Ability"',
          'wipe "GameLog" code="0038" line="test-wipe"\n    start "Ability"',
        ),
        true,
      ),
      boundary = { elapsedMs: 7005, sequence: 6, sourceId },
      { frames } = replay.runOrdered(encounter, sourceId, [
        ...lines,
        deadlineLog === undefined
          ? { ...boundary, kind: "sourceLost" }
          : { ...boundary, imported: false, kind: "log", line: deadlineLog },
        { elapsedMs: 7005, kind: "tick", sequence: 7, sourceId },
      ]),
      present = legacyPilotOutput.connectGroup({
        oopsy: legacyPilotOutput.bind(sourceId, oopsy),
        raidboss: legacyPilotOutput.bind(sourceId, raidboss),
      });
    let oopsyFrame = mechanicPilot.create(oopsy.initial, sourceId),
      raidFrame = mechanicPilot.create(raidboss.initial, sourceId),
      visible: Parameters<typeof alertPresentation.apply>[0] = [],
      registered: Parameters<typeof alertPresentation.apply>[0] = [];
    for (const frame of frames) {
      const accepted = pilotInput.prepare(frame);
      oopsyFrame = pilotInput.stepAccepted(oopsyFrame, oopsy, accepted);
      raidFrame = pilotInput.stepAccepted(raidFrame, raidboss, accepted);
    }
    for (const frame of frames) {
      visible = alertPresentation.apply(visible, present(frame)).visible;
      registered = alertPresentation.apply(registered, frame.state.session.alertChanges).visible;
    }
    expect([
      raidFrame.alerts["hello-world/timeline"]?.messageKey,
      raidFrame.alerts["hello-world/spread"]?.messageKey,
    ]).toEqual([cue, alert]);
    expect(registered.map(({ messageKey }) => messageKey)).toEqual(
      [cue, alert].filter((key) => key !== undefined),
    );
    expect(visible.map(({ messageKey }) => messageKey)).toEqual(
      [cue, alert].filter((key) => key !== undefined),
    );
    const lost = deadlineLog === undefined;
    const retainedEvidence = [...(frames.at(-1)?.state.session.logRuleState.values() ?? [])].find(
      ({ ownerId }) => ownerId === "territory",
    )?.localState;
    expect(retainedEvidence).toEqual(lost ? undefined : oopsyFrame.data.last);
    expect({ last: oopsyFrame.data.last }).toMatchObject({
      last: lost ? undefined : { damage: 0, immunity: "observed", targetId: playerId },
    });
    expect([raidFrame.halted, oopsyFrame.halted]).toEqual([lost, lost]);
  },
);
