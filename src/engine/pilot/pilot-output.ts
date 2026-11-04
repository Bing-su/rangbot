import type { session } from "$src/engine/session/session";

type Alert = ReturnType<typeof session.create>["alerts"][number];
type LiveAlert = Alert & { pilotId?: string };
type PresentationChange =
  | Readonly<{ id: string; kind: "retract" }>
  | Readonly<{ alert: Alert; id: string; kind: "upsert" }>;

const updateAnnouncement = (announce: Map<string, LiveAlert>, id: string, alert: Alert) => {
    if (alert.speechKey !== undefined || alert.sound !== undefined) {
      announce.set(id, { ...alert, pilotId: id });
    } else {
      const queued = announce.get(id);
      if (queued !== undefined) {
        // Use the latest text before speaking, while retaining the first announcement's expiry.
        announce.set(id, {
          ...alert,
          dueMs: queued.dueMs,
          pilotId: id,
          speechKey: queued.speechKey === queued.messageKey ? alert.messageKey : queued.speechKey,
          sound: queued.sound,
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
  pilotOutput = { apply };

export { pilotOutput };
export type { PresentationChange };
