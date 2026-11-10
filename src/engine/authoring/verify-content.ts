import { content } from "$src/engine/content";
import { session } from "$src/engine/session/session";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";

const inspectTimelineState = (
    current: ReturnType<typeof session.create>,
    catalogs: { en: string; ko: string },
  ) => {
    const events =
        current.structured === undefined
          ? []
          : timelinePlan
              .definitions(current.structured.frame.document)
              .filter((event) => event.visible),
      inspectLocale = (locale: "en" | "ko") => {
        const catalog = content.readCatalog(catalogs[locale]),
          conflicts = content.inspectRules(catalog, "timeline", [
            ...new Set(events.map((event) => event.name)),
          ]);
        if (conflicts.length > 0) {
          throw new Error(
            `Conflicting timeline translations in ${locale}: ${JSON.stringify(conflicts)}`,
          );
        }
        return events
          .filter((event) => !content.timelineText(catalog, event.name).matched)
          .map((event) => event.id);
      };
    return { en: inspectLocale("en"), ko: inspectLocale("ko") };
  },
  inspectTimeline = (encounter: unknown, catalogs: { en: string; ko: string }) =>
    inspectTimelineState(session.create(encounter), catalogs),
  inspect = async (encounter: unknown, catalogs: { en: string; ko: string }) => {
    const current = session.create(encounter),
      i18n = await content.createI18n("en", catalogs),
      keys = new Set([
        ...current.encounter.timelineTriggers.map((trigger) => trigger.messageKey),
        ...current.encounter.encounterLogRules.flatMap(({ alert }) => alert?.messageKey ?? []),
        ...Object.keys(content.readCatalog(catalogs.en).messages),
        ...Object.keys(content.readCatalog(catalogs.ko).messages),
        ...Object.keys(current.encounter.messageContract),
        ...[
          ...current.encounter.timelineTriggers,
          ...current.encounter.encounterLogRules.flatMap(({ alert }) => alert ?? []),
        ]
          .map((trigger) => trigger.speechKey)
          .filter((key): key is string => key !== undefined),
      ]);
    inspectTimelineState(current, catalogs);
    return {
      en: [...keys].filter((key) => i18n.getResource("en", "translation", key) === undefined),
      ko: [...keys].filter((key) => i18n.getResource("ko", "translation", key) === undefined),
    };
  },
  verify = async (encounter: unknown, catalogs: { en: string; ko: string }) => {
    const result = await inspect(encounter, catalogs);
    return result.en;
  },
  verifyContent = { inspect, inspectTimeline, verify };

export { verifyContent };
