import { content } from "$src/engine/content";
import { session } from "$src/engine/session/session";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";

const inspect = async (encounter: unknown, catalogs: { en: string; ko: string }) => {
    const current = session.create(encounter),
      i18n = await content.createI18n("en", catalogs),
      keys = new Set([
        ...(current.structured === undefined
          ? []
          : timelinePlan
              .definitions(current.structured.frame.document)
              .filter((event) => event.visible)
              .map((event) => event.id)),
        ...current.encounter.proximityWatches.map((trigger) => trigger.messageKey),
        ...current.encounter.timelineTriggers.map((trigger) => trigger.messageKey),
        ...current.encounter.encounterLogRules.flatMap(({ alert }) => alert?.messageKey ?? []),
        ...current.encounter.encounterLogRules.flatMap(({ outputMessages }) =>
          Object.keys(outputMessages ?? {}),
        ),
        ...[
          ...current.encounter.timelineTriggers,
          ...current.encounter.encounterLogRules.flatMap(({ alert }) => alert ?? []),
        ]
          .map((trigger) => trigger.speechKey)
          .filter((key): key is string => key !== undefined),
      ]);
    return {
      en: [...keys].filter((key) => i18n.getResource("en", "translation", key) === undefined),
      ko: [...keys].filter((key) => i18n.getResource("ko", "translation", key) === undefined),
    };
  },
  verify = async (encounter: unknown, catalogs: { en: string; ko: string }) => {
    const result = await inspect(encounter, catalogs);
    return result.en;
  },
  verifyContent = { inspect, verify };

export { verifyContent };
