import type { inputAdapter } from "$src/engine/input/input-adapter";
import type { PresentationChange } from "$src/engine/pilot/pilot-output";

import { mechanicPilot } from "./mechanic-pilot";
import type { Frame } from "./mechanic-pilot";
import { pilotInput } from "./pilot-input";

type Change = Frame<unknown>["changes"][number];
type Accepted = ReturnType<typeof pilotInput.prepare>;
type Consumer = (accepted: Accepted) => readonly Change[];

const present = (changes: readonly Change[], owner?: string): readonly PresentationChange[] => {
    const output: PresentationChange[] = [];
    for (const change of changes) {
      // Alert IDs are local to a module. Qualify upserts and retractions the same way.
      let { id } = change;
      if (owner !== undefined) {
        id = JSON.stringify([owner, id]);
      }
      if (change.kind === "retract") {
        output.push({ id, kind: "retract" });
      } else {
        const { messageKey, severity, values } = change.alert;
        let speechKey: string | undefined = undefined;
        if (change.sound) {
          speechKey = messageKey;
        }
        output.push({
          alert: {
            dueMs: change.dueMs,
            instruction: undefined,
            messageKey,
            severity,
            // Keep a visual refresh silent when this output has already announced.
            speechKey,
            values,
          },
          id,
          kind: "upsert",
        });
      }
    }
    return output;
  },
  bind = <Data>(
    sourceId: string,
    module: Parameters<typeof pilotInput.create<Data>>[2],
  ): Consumer => {
    let current = mechanicPilot.create(module.initial, sourceId);
    return (accepted) => {
      current = pilotInput.stepAccepted(current, module, accepted);
      return current.changes;
    };
  },
  connect = <Data>(sourceId: string, module: Parameters<typeof pilotInput.create<Data>>[2]) => {
    const consume = bind(sourceId, module);
    return (frame: ReturnType<typeof inputAdapter.step>) =>
      present(consume(pilotInput.prepare(frame)));
  },
  connectGroup =
    (consumers: Readonly<Record<string, Consumer>>): ReturnType<typeof connect> =>
    (frame) => {
      const accepted = pilotInput.prepare(frame);
      return Object.entries(consumers).flatMap(([owner, consume]) =>
        present(consume(accepted), owner),
      );
    },
  legacyPilotOutput = { bind, connect, connectGroup };

export { legacyPilotOutput };
