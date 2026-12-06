import { z } from "zod";

import { definitions } from "../../resources/protocol/log-lines";
import { wire } from "./events/wire";

type Definition = (typeof definitions)[number];
interface RecordData {
  readonly fields: Readonly<Record<string, string>>;
  readonly format: "network" | "parsed";
  readonly kind: Definition["name"];
  readonly lineType: Definition["type"];
  readonly messageType: Definition["messageType"];
  readonly raw: string;
  readonly rawFields: readonly string[];
  readonly repeating: readonly (readonly string[])[];
  readonly time: string;
}
type Result =
  | { readonly kind: "event"; readonly event: RecordData }
  | { readonly kind: "ignored" }
  | { readonly kind: "invalid"; readonly reason: string };

type Header = {
  kind: "header";
  definition: Definition;
  format: RecordData["format"];
  time: string;
  values: string[];
};
type HeaderResult = Header | Exclude<Result, { kind: "event" }>;

const byType = new Map<string, Definition>(
    definitions.map((definition) => [definition.type, definition]),
  ),
  // The ACT writer emits literal 0 when its hash provider is unavailable.
  checksum = z.string().regex(/^(?:0|[0-9a-f]{16}|[0-9a-f]{32})$/i),
  parsedHeader =
    /^\[(?<clock>[^\]]*)\] (?<message>\S+) (?<type>[0-9a-fA-F]+)(?::(?<body>[\s\S]*))?$/,
  // Original trailing text can contain the delimiter, e.g. echo text or an RSV substitution.
  trailingText = new Set([
    "GameLog",
    "ChangeZone",
    "ParserInfo",
    "ProcessInfo",
    "Debug",
    "Version",
    "Error",
    "RSVData",
    "Countdown",
    "CountdownCancel",
  ]),
  splitParsed = (body: string, definition: Definition) => {
    const textPositions = new Set<number>(
        Object.entries(definition.fields)
          .filter(([name]) => name === "ability" || name === "effect")
          .map(([, index]) => index),
      ),
      values: string[] = [];
    let start = 0;
    for (let index = 0; index < body.length; index += 1) {
      if (body[index] !== ":") {
        continue;
      }
      const position = values.length + 2;
      let textValue = textPositions.has(position);
      if (definition.name === "CombatantMemory" && position >= definition.repeating.startingIndex) {
        textValue =
          (position - definition.repeating.startingIndex) % definition.repeating.names.length !== 0;
      }
      if (textValue && body[index + 1] === " ") {
        continue;
      }
      values.push(body.slice(start, index));
      start = index + 1;
    }
    values.push(body.slice(start));
    return values;
  },
  readDisplay = (line: string): HeaderResult => {
    const groups = parsedHeader.exec(line)?.groups;
    if (groups === undefined) {
      return { kind: "ignored" };
    }
    const { body, clock = "", message: label, type: code = "" } = groups,
      type = String(Number.parseInt(code, 16)).padStart(2, "0"),
      definition = byType.get(type),
      time = `[${clock}]`;
    if (definition === undefined) {
      return { kind: "ignored" };
    }
    if (
      body === undefined ||
      label !== definition.messageType ||
      !wire.parsedTime.safeParse(time).success
    ) {
      return { kind: "invalid", reason: "Invalid display record header" };
    }
    // Preserve ': ' only in source-defined text slots, not before a leading-space field.
    return {
      definition,
      format: "parsed",
      kind: "header",
      time,
      values: [code, time, ...splitParsed(body, definition)],
    };
  },
  readNetwork = (line: string): HeaderResult => {
    const type = line.split("|", 1)[0] ?? "",
      definition = byType.get(type);
    if (definition === undefined) {
      return { kind: "ignored" };
    }
    const parts = line.split("|");
    if (
      !checksum.safeParse(parts.at(-1)).success ||
      !wire.networkTime.safeParse(parts[1]).success
    ) {
      return { kind: "invalid", reason: "Invalid network timestamp or checksum shape" };
    }
    return {
      definition,
      format: "network",
      kind: "header",
      time: parts[1] ?? "",
      values: parts.slice(0, -1),
    };
  },
  readFields = (definition: Definition, values: string[]) => {
    const fields: [string, string][] = [];
    for (const [name, index] of Object.entries(definition.fields)) {
      const value = values[index];
      if (value === undefined) {
        if (definition.firstOptionalField === undefined || index < definition.firstOptionalField) {
          return { kind: "invalid" as const, reason: `Missing required field: ${name}` };
        }
      } else {
        fields.push([name, value]);
      }
    }
    return { fields: Object.freeze(Object.fromEntries(fields)), kind: "fields" as const };
  },
  readRepeating = (definition: Definition, values: string[]) => {
    const repeating: (readonly string[])[] = [];
    if ("repeating" in definition) {
      const tail = values.slice(definition.repeating.startingIndex),
        width = definition.repeating.names.length;
      if (definition.name === "PacketDump") {
        // FormatByteArray terminates each complete word with a separator, including before the checksum.
        if (tail.pop() !== "" || tail.some((word) => !/^[0-9a-f]{8}$/i.test(word))) {
          return { kind: "invalid" as const, reason: "Invalid packet dump words or terminator" };
        }
      }
      if (tail.length % width !== 0) {
        return { kind: "invalid" as const, reason: "Incomplete repeating field group" };
      }
      for (let index = 0; index < tail.length; index += width) {
        repeating.push(Object.freeze(tail.slice(index, index + width)));
      }
    }
    return { kind: "repeating" as const, repeating: Object.freeze(repeating) };
  },
  parse = (line: string): Result => {
    const header = line.startsWith("[") ? readDisplay(line) : readNetwork(line);
    if (header.kind !== "header") {
      return header;
    }
    const { definition, format, time, values: original } = header,
      delimiter = format === "parsed" ? ":" : "|",
      last = Math.max(...Object.values(definition.fields)),
      values =
        trailingText.has(definition.name) && original.length > last + 1
          ? [...original.slice(0, last), original.slice(last).join(delimiter)]
          : original,
      fields = readFields(definition, values);
    if (fields.kind === "invalid") {
      return fields;
    }
    if (definition.name === "PlayerStats" && values.length !== last + 1) {
      // Reject shifted stat layouts instead of treating tenacity as a content ID or dropping a field.
      return {
        kind: "invalid",
        reason: "Player stat field count does not match the current producer",
      };
    }
    const repeating = readRepeating(definition, values);
    if (repeating.kind === "invalid") {
      return repeating;
    }
    if (definition.name === "PartyList") {
      const count = values[2] ?? "";
      // The reported party count can be smaller than the list, which also contains alliance IDs.
      if (
        !/^\d+$/.test(count) ||
        Number(count) > 24 ||
        values.length < 3 + Number(count) ||
        values.length > 27
      ) {
        return {
          kind: "invalid",
          reason: "Party count or member list is outside the producer bounds",
        };
      }
    }
    return {
      event: Object.freeze({
        fields: fields.fields,
        format,
        kind: definition.name,
        lineType: definition.type,
        messageType: definition.messageType,
        raw: line,
        rawFields: Object.freeze(original),
        repeating: repeating.repeating,
        time,
      }),
      kind: "event",
    };
  },
  protocolLog = { definitions, parse };

function observationHeader({
  kind,
  lineType,
  messageType,
  time,
}: RecordData): Pick<RecordData, "kind" | "lineType" | "messageType" | "time"> {
  return { kind, lineType, messageType, time };
}

export { observationHeader, protocolLog };
export type { RecordData };
