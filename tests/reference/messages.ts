import { messages as currentMessages } from "$src/content/pilots/complex/messages";
import type { MessageArguments } from "$src/content/pilots/complex/messages.generated";

import type { Alert } from "./mechanic-contract";

// Preserve the reference executor's free-form diagnostic and silent unknown alert.
const alert = <Key extends keyof MessageArguments>(
    id: string,
    messageKey: Key,
    values: MessageArguments[Key],
    severity: Alert["severity"] = "alert",
  ): Alert => ({ id, messageKey, severity, values }),
  unknown = (id: string, reason: string) => ({
    alerts: [alert(id, "unknown", { reason }, "info")],
    diagnostic: reason,
  }),
  messages = { ...currentMessages, alert, unknown };

export { messages };
