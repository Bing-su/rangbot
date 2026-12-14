import { contentOwner, type router } from "$src/engine/encounter-router";
import type { Transition } from "$src/engine/timeline/timeline-status";
import type { TFunction } from "i18next";

import type { OverlayFrame, TimelineSignal } from "./overlay-frame";

const timelineOptionKey = (contentId: string, choiceId: string, optionId: string): string =>
  JSON.stringify([contentId, choiceId, optionId]);
type Projection = ReturnType<typeof router.timeline>;
type Label = (id: string, name: string) => string;

function describe(
  signal: Transition,
  contentId: string,
  translate: TFunction,
  label: Label,
  contentLanguage: string,
): TimelineSignal {
  const id = contentOwner(contentId, signal.id);
  switch (signal.kind) {
    case "merged":
      return { id, icon: "structure.merge", label: translate("overlay.timeline.mergePoint") };
    case "unresolved":
      return { id, icon: "structure.choice", label: translate("overlay.timeline.pathUnresolved") };
    case "selected": {
      const name = signal.name === undefined ? "" : label(contentId, signal.name);
      return {
        id,
        icon: "structure.selected",
        confirmedOption: timelineOptionKey(contentId, signal.id, signal.optionId),
        compactLabel: `#${signal.number}`,
        persistent: true,
        label:
          name === ""
            ? translate("overlay.timeline.pathSelected", { count: signal.number })
            : translate("overlay.timeline.namedSelected", { name, lng: contentLanguage }),
      };
    }
    case "exited":
      return { id, icon: "structure.loop", label: translate("overlay.timeline.loopExited") };
    case "running": {
      const { count, total } = signal;
      let text = translate("overlay.timeline.loopIteration", { count });
      if (total !== undefined) {
        text = translate(
          total === count ? "overlay.timeline.loopLast" : "overlay.timeline.loopOfTotal",
          { count, total },
        );
      }
      return {
        id,
        icon: "structure.loop",
        label: text,
        compactLabel: total === undefined ? `×${count}` : `${count}/${total}`,
        persistent: true,
        iteration: count,
      };
    }
    default:
      throw new Error("Unknown timeline signal");
  }
}

function timelineStatus(
  projection: Projection | undefined,
  translate: TFunction,
  label: Label,
  contentLanguage: string,
  eventLabel: (
    item: Projection["active"][number]["completed"][number] & { contentId: string },
  ) => string,
): Pick<OverlayFrame, "timelineKey" | "timelineStatus"> {
  if (projection === undefined) {
    return {};
  }
  const { active, key } = projection;
  const first = active[0];
  if (first === undefined) {
    return {};
  }
  const completed: Record<string, { age: number; label: string }> = {};
  const signals: TimelineSignal[] = [];
  for (const current of active) {
    for (const signal of current.signals) {
      signals.push(describe(signal, current.id, translate, label, contentLanguage));
    }
    for (const item of current.completed) {
      const text = eventLabel({ ...item, contentId: current.id });
      if (text !== "") {
        completed[contentOwner(current.id, item.id)] = { age: item.age, label: text };
      }
    }
  }
  return {
    timelineKey: JSON.stringify([key, contentLanguage]),
    timelineStatus: {
      phase: first.phaseName === undefined ? undefined : label(first.id, first.phaseName),
      nowLabel: translate("overlay.timeline.now"),
      gapLabel: translate("overlay.timeline.gap", { time: "{time}" }),
      clockKey: JSON.stringify([first.id, first.clockId]),
      originMs: first.originMs,
      synchronizationLabel: translate("overlay.timeline.syncChange", { delta: "{time}" }),
      signals,
      completed,
    },
  };
}
export { timelineOptionKey, timelineStatus };
