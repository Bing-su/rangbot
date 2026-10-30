import content from "./content";
import session from "./session";

const verify = async (encounter: unknown, catalogs: { en: string; ko: string }) => {
    const current = session.create(encounter),
      i18n = await content.createI18n("en", catalogs),
      keys = new Set([
        ...current.timeline.entries.map((entry) => entry.id),
        ...current.encounter.triggers.map((trigger) => trigger.messageKey),
        ...current.encounter.triggers.flatMap((trigger) => trigger.messageKeys),
        ...current.encounter.headMarkers.map((trigger) => trigger.messageKey),
        ...current.encounter.chatTriggers.map((trigger) => trigger.messageKey),
      ]);
    return [...keys].filter((key) => content.translate(i18n, key).kind === "missing");
  },
  verifyContent = { verify };

export default verifyContent;
