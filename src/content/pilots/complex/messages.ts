import { content } from "$src/engine/content";

import english from "./en.toml?raw";
import korean from "./ko.toml?raw";
import type { EventId, MessageArguments } from "./messages.generated";

type Language = "en" | "ko";
type Alert = Readonly<{
  id: string;
  messageKey: string;
  severity: "info" | "alert" | "alarm";
  values: Readonly<Record<string, string | number>>;
}>;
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
  spokenAlert = <Key extends keyof MessageArguments>(
    id: string,
    messageKey: Key,
    values: MessageArguments[Key],
    severity?: Alert["severity"],
  ) => ({ ...alert(id, messageKey, values, severity), speechKey: messageKey }),
  unavailable = (id: string, reason: string) => ({
    alerts: [spokenAlert(id, "unknown", { reason }, "info")],
    diagnostic: "insufficientEvidence" as const,
  }),
  cue = (eventId: EventId | readonly [EventId, ...EventId[]]) => ({
    eventId,
    kind: "timelineCue" as const,
  }),
  messages = { cue, spokenAlert, unavailable, word };
export type { Language };
export { messages };
