import { resolveTimelineTranslations } from "$src/compiler/timeline-translations";
import { content } from "$src/engine/content";
import { timelineDocument } from "$src/engine/timeline/timeline-document";
import { timelineInput } from "$src/engine/timeline/timeline-input";
import { timelinePlan } from "$src/engine/timeline/timeline-plan";
import { defaultWindowMs } from "$src/engine/timeline/timeline-time";
import { stringify } from "smol-toml";
import { z } from "zod";

import { type Field, inspectTriggers } from "./inspect";
import { type Source, parseSource } from "./static-source";
import { type LoweredTimeline, type TimelineOptions, lowerTimeline } from "./timeline-lowering";
import { type Signal, type TimelineEvent, parseTimeline } from "./timeline-parser";

type Replacement = { replaceSync: Record<string, string>; replaceText: Record<string, string> };
type RenderedTimeline = { kdl: string; english: string; korean: string; sourceMap: string };

const replacementSchema = z.array(
  z.object({
    locale: z.string(),
    replaceSync: z.record(z.string(), z.string()).default({}),
    replaceText: z.record(z.string(), z.string()).default({}),
  }),
);

const readReplacement = (triggerFields: readonly Field[]): Replacement => {
  const field = triggerFields.find(({ name }) => name === "timelineReplace");
  if (field === undefined) {
    return { replaceSync: {}, replaceText: {} };
  }
  if (field.kind !== "literal") {
    throw new Error(
      `${field.path}:${field.line}: timelineReplace requires literal maps. Resolve computed replacements explicitly before lowering.`,
    );
  }
  const locales = replacementSchema.parse(field.value),
    korean = locales.filter(({ locale }) => locale === "ko");
  if (korean.length > 1) {
    throw new Error(
      "Duplicate Korean timeline replacement maps require a reviewed composition order",
    );
  }
  return korean[0] ?? { replaceSync: {}, replaceText: {} };
};

const seconds = (milliseconds: number): string => (milliseconds / 1000).toFixed(1),
  hasPattern = (value: string) => /[.*+?^${}()|[\]\\]/.test(value);

const reservedProperties = new Set(["at", "before", "after", "from", "resume-at"]);

const signalLines = (role: string, signal: Signal, timing = ""): string[] => {
  const properties: string[] = [],
    children: string[] = [];
  for (const [field, patterns] of Object.entries(signal.fields)) {
    const kind = patterns.some(hasPattern) ? "regex" : "field",
      alternatives = patterns;
    const [only] = alternatives;
    if (
      kind === "field" &&
      alternatives.length === 1 &&
      only !== undefined &&
      !reservedProperties.has(field)
    ) {
      const key = /^[A-Za-z][A-Za-z0-9_-]*$/.test(field) ? field : JSON.stringify(field);
      properties.push(`${key}=${JSON.stringify(only)}`);
    } else {
      const values = alternatives.map((value) => JSON.stringify(value)).join(" ");
      children.push(`${kind} ${JSON.stringify(field)} ${values}`);
    }
  }
  const attributes = properties.length === 0 ? "" : ` ${properties.join(" ")}`,
    header = `${role} ${JSON.stringify(signal.kind)}${timing}${attributes}`;
  return children.length === 0
    ? [header]
    : [`${header} {`, ...children.map((line) => `    ${line}`), "}"];
};

const renderEvent = (event: TimelineEvent, originMs: number): string[] => {
  const at = seconds(event.atMs - originMs),
    duration = event.durationMs === 0 ? "" : ` duration=${seconds(event.durationMs)}`,
    visible = event.visible ? "" : " visible=#false",
    header = `event ${JSON.stringify(event.id)} ${at} name=${JSON.stringify(event.name)}${duration}${visible}`;
  if (event.signal === undefined) {
    return [header];
  }
  const timing =
    event.beforeMs === defaultWindowMs && event.afterMs === defaultWindowMs
      ? ""
      : ` before=${seconds(event.beforeMs)} after=${seconds(event.afterMs)}`;
  return [
    `${header} {`,
    ...signalLines("sync", event.signal, timing).map((line) => `    ${line}`),
    "}",
  ];
};

const renderDocument = (timeline: LoweredTimeline, options: TimelineOptions): string => {
  const start = timeline.start.signal;
  if (start === undefined) {
    throw new Error("Lowered lifecycle must retain its start signal");
  }
  const lines = [
    "// Conversion draft from scripts/import-cactbot.ts; review before adapting for Rangbot.",
    `timeline 2 ${JSON.stringify(options.title)} {`,
  ];
  lines.push(...signalLines("start", start).map((line) => `    ${line}`));
  if (timeline.wipe?.signal !== undefined) {
    lines.push(...signalLines("wipe", timeline.wipe.signal).map((line) => `    ${line}`));
  }
  lines.push(
    '    phase "fight" {',
    '        step "main" {',
    ...signalLines("enter", start).map((line) => `            ${line}`),
  );
  for (const event of timeline.opening) {
    lines.push(...renderEvent(event, 0).map((line) => `            ${line}`));
  }
  if (timeline.loop !== undefined) {
    lines.push(
      `            loop "cycle" start=${seconds(timeline.loop.startMs)} every=${seconds(timeline.loop.everyMs)} {`,
    );
    for (const event of timeline.loop.events) {
      lines.push(
        ...renderEvent(event, timeline.loop.startMs).map((line) => `                ${line}`),
      );
    }
    lines.push("            }");
  }
  return lines.concat(["        }", "    }", "}", ""]).join("\n");
};

const renderTimeline = (
  timeline: LoweredTimeline,
  options: TimelineOptions,
  triggerFields: readonly Field[],
): RenderedTimeline => {
  const replacements = readReplacement(triggerFields),
    kdl = renderDocument(timeline, options),
    catalog = (locale: "en" | "ko") =>
      stringify({
        messages: {},
        names:
          locale === "en"
            ? Object.fromEntries(Object.keys(replacements.replaceSync).map((key) => [key, "$&"]))
            : replacements.replaceSync,
        timeline: locale === "en" ? {} : replacements.replaceText,
      }),
    english = catalog("en"),
    korean = catalog("ko"),
    expanded = resolveTimelineTranslations(kdl, [
      content.readCatalog(english),
      content.readCatalog(korean),
    ]),
    document = timelineDocument.read(expanded),
    input = timelineInput.inspect(document);
  const labels = timelinePlan
    .definitions(document)
    .filter((event) => event.visible)
    .map((event) => event.name);
  for (const [locale, source] of Object.entries({ en: english, ko: korean })) {
    const conflicts = content.inspectRules(content.readCatalog(source), "timeline", labels);
    if (conflicts.length > 0) {
      throw new Error(
        `Conflicting timeline translations in ${locale}: ${JSON.stringify(conflicts)}`,
      );
    }
  }
  if (input.diagnostics.length > 0) {
    throw new Error(
      `Unavailable timeline inputs: ${JSON.stringify(input.diagnostics)}. Implement the canonical parser/producer fields or keep this timeline offline; never discard unsupported predicates.`,
    );
  }
  const sourceMap = stringify({
    unchecked: [...timelineDocument.unchecked],
    loop:
      timeline.loop === undefined
        ? []
        : [
            {
              startMs: timeline.loop.startMs,
              everyMs: timeline.loop.everyMs,
              sourceTargetMs: timeline.loop.head.atMs,
              sourceJumpMs: timeline.loop.terminal.atMs,
              headEvent: `fight/main/loop/cycle/${timeline.loop.head.id}`,
              reason:
                "Quiet seam activates the loop one authored tick before the full head sync window; terminal duplicate aliases the next head occurrence.",
            },
          ],
    rows: timeline.rows.map((row) => {
      const basic = { path: row.path, line: row.line, original: row.original };
      if (row.kind !== "event") {
        return { ...basic, disposition: row.kind, eventId: "" };
      }
      let eventId = row.id,
        disposition = "event";
      if (row === timeline.loop?.terminal) {
        eventId = timeline.loop.head.id;
        disposition = "next-loop-head";
      }
      if (row === timeline.wipe) {
        eventId = "";
        disposition = "wipe";
      }
      if (eventId !== "") {
        const repeated =
          row === timeline.loop?.terminal || timeline.loop?.events.includes(row) === true;
        eventId = `fight/main/${repeated ? "loop/cycle/" : ""}${eventId}`;
      }
      return {
        ...basic,
        disposition,
        eventId,
        sourceTimeMs: row.atMs,
        visible: row.visible,
        durationMs: row.durationMs,
      };
    }),
  });
  return { kdl, english, korean, sourceMap };
};

export { renderTimeline };
export type { RenderedTimeline };

const convertTimeline = (
  source: Source,
  triggerSource: Source,
  options: TimelineOptions,
): RenderedTimeline => {
  const lowered = lowerTimeline(parseTimeline(source), options);
  if (lowered.timeline === undefined) {
    throw new Error(
      lowered.diagnostics
        .map(
          ({ path, line, reason, implementation }) =>
            `${path}:${line}: ${reason}\nImplementation: ${implementation}`,
        )
        .join("\n"),
    );
  }
  const triggers = inspectTriggers(parseSource(triggerSource));
  return renderTimeline(lowered.timeline, options, triggers.fields);
};

export { convertTimeline };
