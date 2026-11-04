import { jobGauge } from "$src/engine/job-gauge/job-gauge";
import type { logInput } from "$src/engine/log/log-input";

import { overlayEvent } from "./overlay-event";

type Event = Extract<ReturnType<typeof overlayEvent.parse>, { kind: "event" }>["event"];
interface Message {
  readonly event: Event;
  readonly raw: string;
  readonly gauge?: ReturnType<typeof jobGauge.decode>;
}

// Freeze the privately parsed JSON tree so one consumer cannot alter another consumer's snapshot evidence.
const freeze = (event: Event): Event => {
    const pending: unknown[] = [event];
    while (pending.length > 0) {
      const value = pending.pop();
      if (typeof value === "object" && value !== null) {
        for (const child of Object.values(value)) {
          pending.push(child);
        }
        Object.freeze(value);
      }
    }
    return event;
  },
  read = (raw: string): Message | undefined => {
    const result = overlayEvent.parse(raw);
    if (result.kind === "invalid") {
      throw new Error(`Invalid supported OverlayPlugin event: ${result.reason}`);
    }
    if (result.kind === "ignored") {
      return undefined;
    }
    if (result.event.type === "JobGaugeChanged") {
      return Object.freeze({
        event: freeze(result.event),
        gauge: Object.freeze(jobGauge.decode(result.event)),
        raw,
      });
    }
    return Object.freeze({ event: freeze(result.event), raw });
  },
  identityMessage = (
    text: string,
    radix: 10 | 16,
    payload: (id: number) => Record<string, string | number>,
  ): Message | undefined => {
    // Map IDs are decimal on the ACT wire, unlike territory and actor IDs.
    if (radix === 10 && !/^\d+$/.test(text)) {
      return undefined;
    }
    const id = Number.parseInt(text, radix);
    if (id <= 4_294_967_295) {
      return read(JSON.stringify(payload(id)));
    }
    return undefined;
  },
  fromObservation = (parsed: ReturnType<typeof logInput.read>["parsed"]): Message | undefined => {
    if (parsed.kind !== "event") {
      return undefined;
    }
    // The original ACT line still owns the session transition and source order.
    // oxlint-disable-next-line typescript/switch-exhaustiveness-check -- Only records with an equivalent envelope produce one.
    switch (parsed.event.kind) {
      case "zone": {
        const { name, zoneId } = parsed.event;
        return identityMessage(zoneId, 16, (zoneID) => ({
          type: "ChangeZone",
          zoneID,
          zoneName: name,
        }));
      }
      case "player": {
        const { name, playerId } = parsed.event;
        return identityMessage(playerId, 16, (charID) => ({
          charID,
          charName: name,
          type: "ChangePrimaryPlayer",
        }));
      }
      case "Map": {
        const { id, placeName, placeNameSub, regionName } = parsed.event;
        return identityMessage(id, 10, (mapID) => ({
          mapID,
          placeName,
          placeNameSub,
          regionName,
          type: "ChangeMap",
        }));
      }
      case "InCombat": {
        // Line 260 carries both source flags. Never derive game combat from the ACT flag alone.
        const { inACTCombat, inGameCombat } = parsed.event;
        return read(JSON.stringify({ inACTCombat, inGameCombat, type: "InCombat" }));
      }
      default: {
        return undefined;
      }
    }
  },
  fromLog = ({ parsed, record }: ReturnType<typeof logInput.read>): readonly Message[] => {
    const derived = fromObservation(parsed);
    // Display records lack the original pipe-delimited fields the LogLine producer supplies.
    const messages = derived === undefined ? [] : [derived];
    if (record?.format === "network") {
      const event = Object.freeze({
        line: record.raw.split("|"),
        rawLine: record.raw,
        type: "LogLine" as const,
      });
      Object.freeze(event.line);
      const logLine = Object.freeze({ event, raw: JSON.stringify(event) });
      if (derived?.event.type === "InCombat") {
        // The combat producer writes line 260 before notifying its separate event subscribers.
        messages.unshift(logLine);
      } else {
        // The optional event source sends zone, map and player events before LogLine.
        messages.push(logLine);
      }
    }
    return Object.freeze(messages);
  },
  overlayInput = { fromLog, fromObservation, read };

export { overlayInput };
