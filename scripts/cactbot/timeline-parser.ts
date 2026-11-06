import ts from "typescript";
import { z } from "zod";

import { type Source, type SourceLocation, literal, parseSource } from "./static-source";

type Token = { kind: "quoted" | "object" | "word"; text: string };
type Signal = { kind: string; fields: Record<string, string[]> };
type Jump = { kind: "jump" | "forcejump"; target: string | number };
type TimelineEvent = SourceLocation & {
  kind: "event";
  id: string;
  atMs: number;
  name: string;
  durationMs: number;
  beforeMs: number;
  afterMs: number;
  signal: Signal | undefined;
  jump: Jump | undefined;
  visible: boolean;
  original: string;
};
type TimelineDirective = SourceLocation &
  (
    | { kind: "hide"; name: string; original: string }
    | { kind: "label"; name: string; atMs: number; original: string }
  );
type TimelineRow = TimelineEvent | TimelineDirective;
type TimelineDiagnostic = SourceLocation & { reason: string; implementation: string };
type ParsedTimeline = { rows: TimelineRow[]; diagnostics: TimelineDiagnostic[] };

const quotedEnd = (text: string, start: number): number => {
  const quote = text[start];
  for (let index = start + 1; index < text.length; index += 1) {
    if (text[index] === "\\") {
      index += 1;
    } else if (text[index] === quote) {
      return index + 1;
    }
  }
  throw new Error("Unterminated quoted text");
};

const objectEnd = (text: string, start: number): number => {
  let depth = 0;
  for (let index = start; index < text.length; index += 1) {
    const char = text[index];
    if (char === '"' || char === "'") {
      index = quotedEnd(text, index) - 1;
    } else if (char === "{") {
      depth += 1;
    } else if (char === "}") {
      depth -= 1;
      if (depth === 0) {
        return index + 1;
      }
    }
  }
  throw new Error("Unterminated sync object");
};

const tokenize = (text: string): Token[] => {
  const tokens: Token[] = [];
  let index = 0;
  while (index < text.length) {
    const char = text[index] ?? "";
    if (char === "#") {
      break;
    }
    if (/\s/.test(char)) {
      index += 1;
      continue;
    }
    if (char === '"' || char === "'" || char === "{") {
      const end = char === "{" ? objectEnd(text, index) : quotedEnd(text, index);
      tokens.push({ kind: char === "{" ? "object" : "quoted", text: text.slice(index, end) });
      index = end;
    } else {
      const word = /^[^\s#]+/.exec(text.slice(index))?.[0] ?? "";
      tokens.push({ kind: "word", text: word });
      index += word.length;
    }
  }
  return tokens;
};

const readLiteral = (text: string): unknown => {
  const file = parseSource({ path: "timeline-literal.ts", source: `const value = (${text});` }),
    statement = file.statements[0];
  if (statement === undefined || !ts.isVariableStatement(statement)) {
    throw new Error("Expected a static timeline literal");
  }
  const initializer = statement.declarationList.declarations[0]?.initializer;
  if (initializer === undefined) {
    throw new Error("Expected a static timeline literal");
  }
  return literal(initializer);
};

const textToken = (token: Token | undefined): string => {
  if (token?.kind !== "quoted") {
    throw new Error("Expected quoted event or label text");
  }
  return z.string().min(1).parse(readLiteral(token.text));
};

const milliseconds = (text: string | undefined): number => {
  if (text === undefined || !/^\d+(?:\.\d0*)?$/.test(text)) {
    throw new Error(`Time must be nonnegative seconds in tenths: ${text ?? "missing"}`);
  }
  const value = Math.round(Number(text) * 1000);
  return z.number().int().nonnegative().max(10_000_000_000_000).parse(value);
};

const signalFields = z.record(
  z.string().min(1),
  z.union([z.string(), z.array(z.string()).nonempty()]),
);

const parseSignal = (kind: string, token: Token | undefined): Signal => {
  if (token?.kind !== "object" || !/^[A-Za-z][A-Za-z0-9]*$/.test(kind)) {
    throw new Error(`Unsupported timeline command or legacy sync: ${kind}`);
  }
  const fields = signalFields.parse(readLiteral(token.text));
  return {
    kind,
    fields: Object.fromEntries(
      Object.entries(fields).map(([key, value]) => [
        key,
        typeof value === "string" ? [value] : value,
      ]),
    ),
  };
};

const parseWindow = (text: string | undefined): { beforeMs: number; afterMs: number } => {
  const parts = text?.split(",") ?? [];
  if (parts.length < 1 || parts.length > 2) {
    throw new Error("Expected window before,after or window seconds");
  }
  if (parts.length === 1) {
    const half = milliseconds(parts[0]) / 2;
    if (half % 100 !== 0) {
      throw new Error("A symmetric window needs half-widths representable in KDL tenths");
    }
    return { beforeMs: half, afterMs: half };
  }
  return { beforeMs: milliseconds(parts[0]), afterMs: milliseconds(parts.at(-1)) };
};

const eventOptions = (event: TimelineEvent, tokens: Token[]): void => {
  const seen = new Set<string>();
  for (let index = 0; index < tokens.length; index += 2) {
    const name = tokens[index]?.text ?? "",
      value = tokens[index + 1];
    if (seen.has(name)) {
      throw new Error(`Duplicate timeline command: ${name}`);
    }
    seen.add(name);
    switch (name) {
      case "duration":
        event.durationMs = milliseconds(value?.text);
        break;
      case "window":
        Object.assign(event, parseWindow(value?.text));
        break;
      case "jump":
      case "forcejump":
        if (event.jump !== undefined) {
          throw new Error("An event cannot have multiple jumps");
        }
        event.jump = {
          kind: name,
          target: value?.kind === "quoted" ? textToken(value) : milliseconds(value?.text),
        };
        break;
      default:
        if (event.signal !== undefined) {
          throw new Error("An event cannot have multiple sync objects");
        }
        event.signal = parseSignal(name, value);
    }
  }
  if (event.signal === undefined && (seen.has("window") || event.jump !== undefined)) {
    throw new Error("Window and jump modifiers require a sync object");
  }
};

const eventId = (name: string, atMs: number): string => {
  const slug = name
    .toLowerCase()
    .replaceAll(/[^a-z0-9]+/g, "-")
    .replaceAll(/^-|-$/g, "");
  return `${slug === "" ? "event" : slug}-${atMs / 100}`;
};

const parseRow = (source: SourceLocation, original: string): TimelineRow | undefined => {
  const tokens = tokenize(original);
  if (tokens.length === 0) {
    return undefined;
  }
  if (tokens[0]?.text === "hideall" && tokens.length === 2) {
    return { ...source, kind: "hide", name: textToken(tokens[1]), original };
  }
  const atMs = milliseconds(tokens[0]?.text);
  if (tokens[1]?.text === "label" && tokens.length === 3) {
    return { ...source, kind: "label", name: textToken(tokens[2]), atMs, original };
  }
  const name = textToken(tokens[1]),
    event: TimelineEvent = {
      ...source,
      kind: "event",
      id: eventId(name, atMs),
      atMs,
      name,
      durationMs: 0,
      beforeMs: 2500,
      afterMs: 2500,
      signal: undefined,
      jump: undefined,
      visible: true,
      original,
    };
  eventOptions(event, tokens.slice(2));
  return event;
};

const parseTimeline = ({ path, source }: Source): ParsedTimeline => {
  const rows: TimelineRow[] = [],
    diagnostics: TimelineDiagnostic[] = [],
    ids = new Map<string, number>();
  for (const [index, original] of source.split(/\r?\n/).entries()) {
    const location = { path, line: index + 1 };
    try {
      const row = parseRow(location, original);
      if (row !== undefined) {
        rows.push(row);
      }
    } catch (error) {
      diagnostics.push({
        ...location,
        reason: error instanceof Error ? error.message : String(error),
        implementation:
          "Extend the timeline grammar or replace a legacy raw-log regex with an explicit canonical signal. Preserve timing precision and every condition; add a parser fixture before enabling conversion.",
      });
    }
  }
  const hidden = new Set(rows.filter((row) => row.kind === "hide").map((row) => row.name));
  for (const row of rows) {
    if (row.kind === "event") {
      const count = (ids.get(row.id) ?? 0) + 1;
      ids.set(row.id, count);
      row.visible = !hidden.has(row.name);
      row.id = count === 1 ? row.id : `${row.id}-${count}`;
    }
  }
  return { rows, diagnostics };
};

export { parseTimeline, readLiteral };
export type { ParsedTimeline, Signal, TimelineDiagnostic, TimelineEvent, TimelineRow };
