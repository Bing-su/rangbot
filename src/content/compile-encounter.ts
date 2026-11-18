import { type ChatTextMode, chatRuleSchema } from "$src/engine/chat/chat-rule-schema";
import { content } from "$src/engine/content";
import { sessionSchemas } from "$src/engine/session/session-schema";
import { translationRules } from "$src/engine/translation-rules";
import {
  contentSettingsSchema,
  optionStorageKey,
  optionTextKeys,
} from "$src/settings/content-options";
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
import { triggerMatch } from "./trigger-match";
import type { Match } from "./trigger-match";

type Cue = Omit<
  Extract<NonNullable<EncounterDefinition["triggers"]>[number], { on: unknown }>,
  "condition"
> & { condition?: unknown };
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
  suppressMs?: unknown;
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
  settings?: EncounterDefinition["settings"];
  initialState?: () => unknown;
  rootActor?: EncounterDefinition["rootActor"];
  resetOn?: EncounterDefinition["resetOn"];
  timelineAudience?: EncounterDefinition["timelineAudience"];
  triggers?: readonly (Cue | LogDefinition)[];
};

type Captured<T> = T extends { capture: (...args: never[]) => infer Capture }
  ? Capture
  : Record<string, never>;
// Collection types erase captures, so recheck concrete consumers before compiling them.
type CheckedConsumer<Value, Capture> = Value extends (context: infer Context) => unknown
  ? Context extends { readonly capture: infer Expected }
    ? // shortcut: erased contexts cannot be rechecked; retain concrete declarations for capture safety.
      [Expected] extends [never]
      ? Value
      : [Capture] extends [Expected]
        ? Value
        : (context: Omit<Context, "capture"> & { readonly capture: Capture }) => unknown
    : Value
  : Value extends object
    ? { [Key in keyof Value]: CheckedConsumer<Value[Key], Capture> }
    : Value;
type CheckedTrigger<Trigger> = Trigger extends { events: infer Events }
  ? Trigger & {
      events: { [Kind in keyof Events]: CheckedConsumer<Events[Kind], Captured<Events[Kind]>> };
    }
  : CheckedConsumer<Trigger, Captured<Trigger>>;
type CheckedTriggers<Triggers> = { [Index in keyof Triggers]: CheckedTrigger<Triggers[Index]> };
type CheckedDefinition<D> = {
  [Key in keyof D]: Key extends "triggers" ? CheckedTriggers<D[Key]> : D[Key];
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
  observedKinds = (kind: string) =>
    kind === "ActionEffect" ? ["Ability", "NetworkAOEAbility"] : [kind],
  compileEncounter = <const D extends Definition>(
    definition: D & CheckedDefinition<D>,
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
      messageContract = content.messageContract({ en: english, ko: korean }),
      settings =
        definition.settings === undefined
          ? undefined
          : contentSettingsSchema.parse(definition.settings),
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
            if (key === undefined) {
              return [];
            }
            if (!Object.hasOwn(messageContract, key)) {
              throw new Error(`Unknown alert message: ${definition.id}/${key}`);
            }
            return messageContract[key] ?? [];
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
          hooks = response === undefined ? authored : { ...authored, ...compileResponse(binding) };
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
        const { phase, ...match } = triggerMatch.combine(
            translatedMatch(common),
            translatedMatch(specific),
            { eventKind, id, textMode },
          ),
          task = sessionSchemas.taskSchema.parse(hooks.task);
        return {
          ...hooks,
          task:
            task?.cancelOn === undefined || "triggerId" in task.cancelOn
              ? task
              : {
                  ...task,
                  cancelOn: {
                    ...task.cancelOn,
                    on: {
                      ...task.cancelOn.on,
                      match: translatedMatch(task.cancelOn.on.match),
                    },
                  },
                },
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
    if (settings !== undefined) {
      for (const option of settings.options) {
        optionStorageKey(definition.id, option.id);
      }
      for (const key of optionTextKeys(settings)) {
        if (!Object.hasOwn(english.settings, key) || !Object.hasOwn(korean.settings, key)) {
          throw new Error(`Missing content settings text: ${definition.id}/${key}`);
        }
      }
    }
    return {
      id: definition.id,
      zoneIds,
      catalogs: resolvedCatalogs,
      descriptionKey: "app.liveDescription",
      ...(settings === undefined ? {} : { settings }),
      encounter: {
        id: definition.id,
        contentSettings: settings,
        messageContract,
        timeline:
          timeline === undefined
            ? undefined
            : resolveTimelineTranslations(
                timeline,
                [english, korean],
                `${definition.id}/timeline.kdl`,
              ),
        initialState: definition.initialState,
        rootActor: definition.rootActor,
        resetOn: definition.resetOn?.flatMap((rule) =>
          observedKinds(rule.eventKind).map(
            (kind) => bind({ match: rule.match }, kind, 0, `${definition.id}/reset`).on,
          ),
        ),

        timelineAudience: definition.timelineAudience,
        zoneId: zoneIds[0],
        encounterLogRules: triggers.flatMap((rule, order) => {
          if ("on" in rule) {
            return [];
          }
          if ("eventKind" in rule) {
            const { eventKind, scope, ...binding } = rule;
            return observedKinds(eventKind).map((kind) =>
              Object.assign(bind(binding, kind, order, rule.id), {
                id: eventKind === "ActionEffect" ? JSON.stringify([rule.id, kind]) : rule.id,
                groupId: eventKind === "ActionEffect" ? rule.id : undefined,
                scope,
              }),
            );
          }
          // Runtime dispatch uses the handler keys. The group name exists for contextual typing.
          const entries = Object.entries(rule.events);
          if (entries.length === 0) {
            throw new Error(`Event group requires at least one handler: ${rule.id}`);
          }
          return entries.flatMap(([eventKind, handler]) =>
            observedKinds(eventKind).map((kind) =>
              Object.assign(bind(handler, kind, order, rule.id, rule.match), {
                id:
                  eventKind === "ActionEffect"
                    ? JSON.stringify([rule.id, eventKind, kind])
                    : JSON.stringify([rule.id, kind]),
                groupId: rule.id,
                groupCondition: rule.condition,
                scope: rule.scope,
                suppressMs: handler.suppressMs ?? rule.suppressMs,
              }),
            ),
          );
        }),
        timelineTriggers: triggers.flatMap((rule, order) => {
          if (!("on" in rule)) {
            return [];
          }
          const { on, alert, condition } = rule,
            eventIds = new Set(typeof on.eventId === "string" ? [on.eventId] : on.eventId);
          if (eventIds.size === 0) {
            throw new Error(`Timeline cue requires at least one event ID: ${rule.id}`);
          }
          return [...eventIds].map((entryId) =>
            Object.assign({}, alert, {
              condition,
              order,
              beforeMs: on.beforeMs ?? 0,
              suppression:
                on.suppressMs === undefined || on.suppressMs === 0
                  ? undefined
                  : { group: rule.id, durationMs: on.suppressMs },
              entryId,
              resolveParameters: parametersFor(alert),
            }),
          );
        }),
      },
    };
  };

export { compileEncounter };
