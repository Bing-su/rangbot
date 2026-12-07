import type { session } from "$src/engine/session/session";

type Alert = ReturnType<typeof session.create>["alerts"][number];
type LiveAlert = Alert & { outputId?: string };
type AlertChange = ReturnType<typeof session.create>["alertChanges"][number];

const severityOrder = { alarm: 0, alert: 1, info: 2 } satisfies Record<
  NonNullable<Alert["severity"]>,
  number
>;

const updateAnnouncement = (
    announce: Map<string, LiveAlert>,
    { id, alert, operation }: Extract<AlertChange, { kind: "upsert" }>,
  ) => {
    if (
      (operation === "emitted" && alert.display !== false) ||
      alert.speechKey !== undefined ||
      alert.sound !== undefined
    ) {
      announce.set(id, { ...alert, outputId: id });
    } else {
      const queued = announce.get(id);
      if (queued !== undefined) {
        // Use the latest text before speaking, while retaining the first announcement's expiry.
        announce.set(id, {
          ...alert,
          dueMs: queued.dueMs,
          outputId: id,
          speechKey: queued.speechKey === queued.messageKey ? alert.messageKey : queued.speechKey,
          sound: queued.sound,
        });
      }
    }
  },
  apply = (active: LiveAlert[], changes: readonly AlertChange[]) => {
    const announce = new Map<string, LiveAlert>();
    let visible = active;
    for (const change of changes) {
      visible = visible.filter((alert) => alert.outputId !== change.id);
      if (change.kind === "upsert") {
        if (change.alert.display !== false) {
          visible.push({ ...change.alert, outputId: change.id });
        }
        updateAnnouncement(announce, change);
      } else {
        announce.delete(change.id);
      }
    }
    return { announce: [...announce.values()], visible };
  },
  alertPresentation = { apply };

export { alertPresentation, severityOrder };
export type { AlertChange };
