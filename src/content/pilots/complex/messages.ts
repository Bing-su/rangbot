import content from "../../../engine/content";
import type { Alert, Match } from "../../../engine/mechanic-pilot";
/* oxlint-disable max-params -- Keep alert ID, key, variables, and severity explicit at author call sites. */
import english from "./en.toml?raw";
import korean from "./ko.toml?raw";
import type { EventId, MessageArguments } from "./messages.generated";

type Language = "en" | "ko";
type Term = {
  [Key in keyof MessageArguments]: string extends keyof MessageArguments[Key] ? Key : never;
}[keyof MessageArguments];

const catalogs = { en: content.readCatalog(english), ko: content.readCatalog(korean) },
  word = (language: Language, key: Term): string => {
    const text = catalogs[language].messages[key];
    if (typeof text !== "string") {
      throw new Error(`Missing scalar term: ${key}`);
    }
    return text;
  },
  alert = <Key extends keyof MessageArguments>(
    id: string,
    messageKey: Key,
    values: MessageArguments[Key],
    severity: Alert["severity"] = "alert",
  ): Alert => ({ id, messageKey, severity, values }),
  unknown = (id: string, reason: string) => ({
    alerts: [alert(id, "unknown", { reason }, "info")],
    diagnostic: reason,
  }),
  cue = (eventId: EventId | readonly [EventId, ...EventId[]]): Match => ({
    eventId,
    kind: "timelineCue",
  }),
  messages = { alert, cue, unknown, word };
// oxlint-disable-next-line import/no-named-export -- Authors share the independent content-language type.
export type { Language };
export default messages;
