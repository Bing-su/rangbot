import { type ChatTextMode, chatRuleSchema } from "$src/engine/chat/chat-rule-schema";
import { content } from "$src/engine/content";
import { type PatternGroups, encounterLogRule } from "$src/engine/session/encounter-log-rule";
import { translationRules } from "$src/engine/translation-rules";
import { z } from "zod";

import type { EncounterDefinition } from "./authoring";
import { compileResponse } from "./compile-response";
import { includeGlobalText } from "./global/messages";
import type { EncounterRegistration } from "./registration";
import {
  nameValues,
  resolveLogText,
  resolveTimelineTranslations,
  timelineNameFields,
} from "./timeline-translations";

type Cue = Extract<NonNullable<EncounterDefinition["triggers"]>[number], { on: unknown }>;
type Match = Readonly<Record<string, unknown>>;
type Alert = { messageKey: string; speechKey?: string | undefined };
type Binding = Partial<
  Record<
    | "condition"
    | "capture"
    | "delayMs"
    | "guard"
    | "instance"
    | "task"
    | "initialLocalState"
    | "preRun"
    | "outputId"
    | "postRun"
    | "request"
    | "resolve"
    | "updateState"
    | "watch",
    unknown
  >
> & {
  match?: Match | undefined;
  alert?: Alert | undefined;
  response?: unknown;
  outputMessages?: readonly string[] | undefined;
};
type Rule = {
  id: string;
  scope?: "encounter" | "phase" | "territory";
  suppressMs?: unknown;
};
type LogDefinition =
  | (Rule & Binding & { eventKind: string })
  | (Rule & {
      eventGroup: string;
      events: Readonly<Record<string, Binding>>;
      match?: Match | undefined;
      condition?: unknown;
    });
type Definition = {
  id: string;
  zoneId: string | readonly string[];
  initialState?: () => unknown;
  rootActor?: EncounterDefinition["rootActor"];
  resetOn?: EncounterDefinition["resetOn"];
  timelineAudience?: EncounterDefinition["timelineAudience"];
  triggers?: readonly (Cue | LogDefinition)[];
};

const textModeSchema = chatRuleSchema.shape.mode.default("exact"),
  textOptionsSchema = z.union([
    z.strictObject({ logText: z.string().nonempty(), mode: textModeSchema }),
    z.strictObject({
      value: z.union([z.string(), z.array(z.string()).nonempty()]),
      mode: textModeSchema,
    }),
  ]),
  alternatives = (value: unknown): readonly unknown[] => (Array.isArray(value) ? value : [value]),
  normalizeMatch = (input: Match, eventKind: string, textMode?: ChatTextMode): Match => {
    const { phase, ...fields } = input,
      { match } = encounterLogRule.matcherSchema.parse({ eventKind, match: fields, textMode });
    return phase === undefined ? match : { ...match, phase };
  },
  // After normalizeMatch, object-valued event fields are validated name pattern groups; phase stays separate.
  isPatternGroup = (value: unknown): value is PatternGroups =>
    typeof value === "object" && value !== null && !Array.isArray(value),
  intersect = (
    left: unknown,
    right: unknown,
    ignoreCase: boolean,
    mode: ChatTextMode | undefined,
  ) => {
    if (typeof left === "string" && typeof right === "string") {
      if (ignoreCase) {
        return left.toUpperCase() === right.toUpperCase() ? [left] : [];
      }
      if (mode === "prefix") {
        if (left.startsWith(right)) {
          return [left];
        }
        return right.startsWith(left) ? [right] : [];
      }
      if (mode === "suffix") {
        if (left.endsWith(right)) {
          return [left];
        }
        return right.endsWith(left) ? [right] : [];
      }
    }
    return left === right ? [left] : [];
  },
  combineMatch = (common: Match, specific: Match, id: string, chatMode?: ChatTextMode) => {
    const result = { ...common, ...specific };
    for (const [field, value] of Object.entries(common)) {
      if (!Object.hasOwn(specific, field)) {
        continue;
      }
      const allowed = alternatives(specific[field]),
        intersection = alternatives(value).flatMap((left) =>
          allowed.flatMap((right) =>
            intersect(
              left,
              right,
              field === "code" && chatMode !== undefined,
              field === "text" ? chatMode : undefined,
            ),
          ),
        );
      const other = specific[field];
      if (field !== "phase" && (isPatternGroup(value) || isPatternGroup(other))) {
        const literals = (input: unknown) => [
          z.array(z.string()).parse(alternatives(input)).map(translationRules.escape),
        ];
        result[field] = {
          patterns: [
            ...(isPatternGroup(value) ? value.patterns : literals(value)),
            ...(isPatternGroup(other) ? other.patterns : literals(other)),
          ],
        };
        continue;
      }
      if (intersection.length === 0) {
        throw new Error(`Disjoint match field ${field} in trigger ${id}`);
      }
      result[field] = intersection;
    }
    return result;
  },
  compileEncounter = (
    definition: Definition,
    timeline: string | undefined,
    catalogs: EncounterRegistration["catalogs"],
  ): EncounterRegistration => {
    const triggers = definition.triggers ?? [],
      ids = new Set(triggers.map(({ id }) => id));
    if (ids.size !== triggers.length || triggers.some(({ id }) => id.trim() === "")) {
      throw new Error(`Encounter trigger IDs must be nonempty and unique: ${definition.id}`);
    }
    const zoneIds = z
      .array(
        z
          .string()
          .regex(/^[0-9a-f]{1,8}$/i)
          .transform((id) => id.toUpperCase().replace(/^0+(?=.)/, "")),
      )
      .nonempty()
      .refine((regions) => new Set(regions).size === regions.length && !regions.includes("0"))
      .parse(typeof definition.zoneId === "string" ? [definition.zoneId] : definition.zoneId);
    const resolvedCatalogs = includeGlobalText(catalogs),
      english = content.readCatalog(resolvedCatalogs.en),
      korean = content.readCatalog(resolvedCatalogs.ko),
      text = resolveLogText([english.logText, korean.logText]),
      translatedMatch = (match: Match): Match =>
        Object.fromEntries(
          Object.entries(match).map(([field, value]) => {
            if (!timelineNameFields.has(field)) {
              return [field, value];
            }
            const values = alternatives(value),
              translated = values.map((entry) =>
                typeof entry === "string" ? nameValues([english, korean], entry) : undefined,
              );
            if (translated.every((patterns) => patterns === undefined)) {
              return [field, value];
            }
            const patterns = values.flatMap(
              (entry, index) =>
                translated[index] ??
                (typeof entry === "string" ? [translationRules.escape(entry)] : []),
            );
            return [field, { patterns: [patterns] }];
          }),
        ),
      parametersFor = (alert: Alert) => [
        ...new Set(
          [alert.messageKey, alert.speechKey].flatMap((key) => {
            return key === undefined
              ? []
              : content.messageParameters({ en: english, ko: korean }, key);
          }),
        ),
      ],
      bind = (
        binding: Binding,
        eventKind: string,
        order: number,
        id: string,
        common: Match = {},
      ) => {
        const { match: fields, response, ...authored } = binding,
          { outputMessages, ...hooks } =
            response === undefined ? authored : { ...authored, ...compileResponse(binding) };
        let specific = fields ?? {};
        let textMode: ChatTextMode | undefined;
        if (eventKind === "gameLog") {
          textMode = "exact";
          const { text: pattern } = specific;
          if (typeof pattern === "object" && pattern !== null && !Array.isArray(pattern)) {
            // Resolve the authoring form once for both host subscriptions and replay.
            const options = textOptionsSchema.parse(pattern);
            textMode = options.mode;
            specific = {
              ...specific,
              text: "logText" in options ? text(options.logText) : options.value,
            };
          }
          // Validate each filter before intersection can hide an empty or oversized alternative.
          for (const patternText of [common.text, specific.text]) {
            if (patternText !== undefined) {
              z.array(chatRuleSchema.shape.text).nonempty().parse(alternatives(patternText));
            }
          }
        }
        const { phase, ...match } = combineMatch(
          normalizeMatch(translatedMatch(common), eventKind, textMode),
          normalizeMatch(translatedMatch(specific), eventKind, textMode),
          id,
          textMode,
        );
        return {
          ...hooks,
          outputMessages:
            outputMessages === undefined
              ? undefined
              : Object.fromEntries(
                  outputMessages.map((messageKey) => {
                    if (response !== undefined && !Object.hasOwn(english.messages, messageKey)) {
                      throw new Error(`Missing response message ${messageKey} in trigger ${id}`);
                    }
                    return [messageKey, parametersFor({ messageKey })];
                  }),
                ),
          order,
          phases: phase === undefined ? undefined : alternatives(phase),
          resolveParameters: hooks.alert === undefined ? undefined : parametersFor(hooks.alert),
          on: {
            eventKind,
            match,
            textMode,
          },
        };
      };
    return {
      id: definition.id,
      zoneIds,
      catalogs: resolvedCatalogs,
      descriptionKey: "app.liveDescription",
      encounter: {
        timeline:
          timeline === undefined
            ? undefined
            : resolveTimelineTranslations(timeline, [english, korean]),
        initialState: definition.initialState,
        rootActor: definition.rootActor,
        resetOn: definition.resetOn?.map(
          (rule) => bind({ match: rule.match }, rule.eventKind, 0, `${definition.id}/reset`).on,
        ),

        timelineAudience: definition.timelineAudience,
        zoneId: zoneIds[0],
        encounterLogRules: triggers.flatMap((rule, order) => {
          if ("on" in rule) {
            return [];
          }
          if ("eventKind" in rule) {
            const { eventKind, scope, ...binding } = rule;
            return [{ ...bind(binding, eventKind, order, rule.id), id: rule.id, scope }];
          }
          // Runtime dispatch uses the handler keys. The group name exists for contextual typing.
          const entries = Object.entries(rule.events);
          if (entries.length === 0) {
            throw new Error(`Event group requires at least one handler: ${rule.id}`);
          }
          return entries.map(([eventKind, handler]) =>
            Object.assign(bind(handler, eventKind, order, rule.id, rule.match), {
              id: JSON.stringify([rule.id, eventKind]),
              groupId: rule.id,
              groupCondition: rule.condition,
              scope: rule.scope,
              suppressMs: rule.suppressMs,
            }),
          );
        }),
        timelineTriggers: triggers.flatMap((rule, order) => {
          if (!("on" in rule)) {
            return [];
          }
          const { on, alert } = rule,
            eventIds = new Set(typeof on.eventId === "string" ? [on.eventId] : on.eventId);
          if (eventIds.size === 0) {
            throw new Error(`Timeline cue requires at least one event ID: ${rule.id}`);
          }
          return [...eventIds].map((entryId) =>
            Object.assign({}, alert, {
              order,
              beforeMs: on.beforeMs ?? 0,
              entryId,
              resolveParameters: alert.resolve === undefined ? undefined : parametersFor(alert),
            }),
          );
        }),
      },
    };
  };

export { compileEncounter };
