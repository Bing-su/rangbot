import type { inputAdapter } from "$src/engine/input/input-adapter";
import type { session } from "$src/engine/session/session";

import { mechanicPilot } from "./mechanic-pilot";
import type { Frame } from "./mechanic-pilot";
import { pilotInput } from "./pilot-input";

type Alert = ReturnType<typeof session.create>["alerts"][number];
type Change = Frame<unknown>["changes"][number];
type Accepted = ReturnType<typeof pilotInput.prepare>;
type Consumer = (accepted: Accepted) => readonly Change[];
type LiveAlert = Alert & { pilotId?: string };
type PresentationChange =
  | Readonly<{ id: string; kind: "retract" }>
  | Readonly<{ alert: Alert; id: string; kind: "upsert" }>;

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
  updateAnnouncement = (announce: Map<string, LiveAlert>, id: string, alert: Alert) => {
    if (alert.speechKey !== undefined) {
      announce.set(id, { ...alert, pilotId: id });
    } else {
      const queued = announce.get(id);
      if (queued !== undefined) {
        // Use the latest text before speaking, while retaining the first announcement's expiry.
        announce.set(id, {
          ...alert,
          dueMs: queued.dueMs,
          pilotId: id,
          speechKey: alert.messageKey,
        });
      }
    }
  },
  apply = (active: LiveAlert[], changes: readonly PresentationChange[]) => {
    const announce = new Map<string, LiveAlert>();
    let visible = active;
    for (const change of changes) {
      visible = visible.filter((alert) => alert.pilotId !== change.id);
      if (change.kind === "upsert") {
        visible.push({ ...change.alert, pilotId: change.id });
        updateAnnouncement(announce, change.id, change.alert);
      } else {
        announce.delete(change.id);
      }
    }
    return { announce: [...announce.values()], visible };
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
  pilotOutput = { apply, bind, connect, connectGroup };

export { pilotOutput };
