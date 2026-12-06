import { type CompiledContent, compileContent } from "$src/compiler/compile-content";
import {
  nameValues,
  resolveLogText,
  timelineNameFields,
} from "$src/compiler/timeline-translations";
import { type ChatTextMode, chatText, chatTextMode } from "$src/engine/chat/chat-rule-schema";
import { type CatalogSources, readCatalogs } from "$src/engine/content-catalog";
import { hexKey } from "$src/engine/log/hex-field";
import type { SharedState } from "$src/engine/session/encounter-log-rule";
import { sessionSchemas } from "$src/engine/session/session-schema";
import { translationRules } from "$src/engine/translation-rules";
import {
  type ContentOptionValues,
  type ContentSettingsDefinition,
  type NoContentOptions,
  contentSettingsSchema,
  optionStorageKey,
  optionTextKeys,
} from "$src/settings/content-options";
import { z } from "zod";

import type { AuthoredTask, CueAlert, EncounterDefinition } from "./authoring";
import { compileResponse } from "./compile-response";
import { readGlobalCatalogs } from "./global/messages";
import type { EncounterRegistration } from "./registration";
import { triggerMatch } from "./trigger-match";
import type { Match } from "./trigger-match";

type AuthoredCue = Extract<NonNullable<EncounterDefinition["triggers"]>[number], { on: unknown }>;
type CueResolver = NonNullable<AuthoredCue["alert"]["resolve"]>;
type Cue = Omit<AuthoredCue, "condition" | "alert"> & {
  condition?: unknown;
  alert: Omit<AuthoredCue["alert"], "resolve"> & {
    // Keep the world and result contract when storing resolvers with different state types.
    resolve?: (world: Parameters<CueResolver>[0], state: never) => ReturnType<CueResolver>;
  };
};
type Alert = { messageKey: string; speechKey?: string | undefined };
type Binding = {
  condition?: unknown;
  capture?: unknown;
  delayMs?: unknown;
  guard?: unknown;
  instance?: unknown;
  task?: AuthoredTask<never, never>;
  initialLocalState?: unknown;
  preRun?: unknown;
  outputId?: unknown;
  postRun?: unknown;
  request?: unknown;
  resolve?: unknown;
  updateState?: unknown;
  watch?: unknown;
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
      events: Readonly<Record<string, Binding | readonly Binding[]>>;
      round?: { startOn: string | readonly string[]; endOn?: string | readonly string[] };
      match?: Match | undefined;
      condition?: unknown;
    });
type Definition = {
  id: string;
  zoneId: string | readonly string[];
  settings?: EncounterDefinition["settings"];
  initialState?: () => SharedState;
  rootActor?: EncounterDefinition["rootActor"];
  resetOn?: EncounterDefinition["resetOn"];
  triggers?: readonly (Cue | LogDefinition)[];
};
type EncounterMetadata = Pick<EncounterRegistration, "id" | "zoneIds" | "settings">;
type EncounterFactory = ((compiled: CompiledContent) => EncounterRegistration) & {
  readonly metadata: EncounterMetadata;
};

type Captured<T> = T extends { capture: (...args: never[]) => infer Capture }
  ? Capture
  : Record<string, never>;
type EncounterOptions<D> = D extends {
  readonly settings: infer Settings extends ContentSettingsDefinition;
}
  ? ContentOptionValues<Settings>
  : NoContentOptions;

type WithCapture<Context, Capture> = Context extends { readonly capture: infer Expected }
  ? // Collections erase capture requirements, but concrete declarations still expose them.
    [Expected] extends [never]
    ? Context
    : [Capture] extends [Expected]
      ? Context
      : Omit<Context, "capture"> & { readonly capture: Capture }
  : Context;

type WithOptions<Context, Options> = Context extends { readonly context?: infer TriggerContext }
  ? TriggerContext extends { readonly options?: infer Expected }
    ? [Options] extends [Expected]
      ? Context
      : Omit<Context, "context"> & {
          readonly context: Omit<TriggerContext, "options"> & { readonly options: Options };
        }
    : Context
  : Context;

// Compare each available option shape with the hook's complete input type.
type SuppliedContext<Context, Capture, Options> = Options extends unknown
  ? WithOptions<WithCapture<Context, Capture>, Options>
  : never;

type InvalidConsumers<Value, Capture, Options> = Value extends (context: infer Context) => void
  ? [SuppliedContext<Context, Capture, Options>] extends [Context]
    ? never
    : true
  : Value extends readonly (infer Item)[]
    ? InvalidConsumers<Item, Capture, Options>
    : Value extends object
      ? { [Key in keyof Value]-?: InvalidConsumers<Value[Key], Capture, Options> }[keyof Value]
      : never;
type InvalidBinding<Hooks, Options> = Hooks extends object
  ? InvalidConsumers<Hooks, Captured<Hooks>, Options>
  : never;
type InvalidHandler<Handler, Options> = Handler extends readonly (infer Item)[]
  ? InvalidBinding<Item, Options>
  : InvalidBinding<Handler, Options>;
type InvalidHandlers<Events, Options> = Events extends object
  ? { [Kind in keyof Events]-?: InvalidHandler<Events[Kind], Options> }[keyof Events]
  : never;
type InvalidTrigger<Trigger, Options> = Trigger extends { events: infer Events }
  ? InvalidBinding<Omit<Trigger, "events">, Options> | InvalidHandlers<Events, Options>
  : InvalidBinding<Trigger, Options>;

type IncompatibleTrigger<Trigger, Options> = Trigger extends {
  readonly id: infer Id extends string;
}
  ? [InvalidTrigger<Trigger, Options>] extends [never]
    ? never
    : `Trigger "${Id}" requires options or capture values it cannot receive`
  : never;
type EncounterState<D> = D extends { readonly initialState: () => infer State extends SharedState }
  ? State
  : SharedState;
type IncompatibleCueResolver<Trigger, State extends SharedState> = Trigger extends {
  readonly id: infer Id extends string;
  readonly on: { readonly kind: "timelineCue" };
  readonly alert: { readonly resolve?: infer Resolve };
}
  ? [Resolve] extends [CueAlert<State>["resolve"]]
    ? never
    : `Timeline cue "${Id}" resolver requires state it cannot receive`
  : never;
type IncompatibleTriggers<D> = D extends {
  readonly triggers?: infer Triggers extends readonly unknown[];
}
  ? | IncompatibleTrigger<Triggers[number], EncounterOptions<D>>
    | IncompatibleCueResolver<Triggers[number], EncounterState<D>>
  : never;

// Collect failures before checking the definition as a whole. Rebuilding a union can let an
// invalid variant match the shape of a different variant that has no hook. The broad Definition
// used by Parameters<typeof compileEncounter> has already erased the cue's state requirement.
declare const incompatibleHooks: unique symbol;
type CheckedDefinition<D> = Definition extends D
  ? unknown
  : [IncompatibleTriggers<D>] extends [never]
    ? unknown
    : { readonly [incompatibleHooks]: IncompatibleTriggers<D> };

const textModeSchema = chatTextMode.default("exact"),
  directTextSchema = z.union([chatText, z.array(chatText).nonempty()]),
  authoredTextSchema = z.union([
    directTextSchema.transform((value) => ({ value, mode: "exact" as const })),
    z.strictObject({ logText: z.string().nonempty(), mode: textModeSchema }),
    z.strictObject({ value: directTextSchema, mode: textModeSchema }),
  ]),
  isList: <Value>(value: Value | readonly Value[]) => value is readonly Value[] = Array.isArray,
  alternatives = <Value>(value: Value | readonly Value[]): readonly Value[] =>
    isList(value) ? value : [value],
  cueIdsSchema = z.array(sessionSchemas.timelineEntryId),
  observedKinds = (kind: string) =>
    kind === "ActionEffect" ? ["Ability", "NetworkAOEAbility"] : [kind],
  zoneIdsSchema = z
    .array(
      z
        .string()
        .regex(/^[0-9a-f]{1,8}$/i)
        .transform(hexKey),
    )
    .nonempty()
    .refine((regions) => new Set(regions).size === regions.length && !regions.includes("0")),
  encounterMetadata = (definition: Definition): EncounterMetadata => {
    const zoneIds = zoneIdsSchema.parse(alternatives(definition.zoneId));
    const { id } = definition;
    if (definition.settings === undefined) {
      return { id, zoneIds };
    }
    const settings = contentSettingsSchema.parse(definition.settings);
    for (const option of settings.options) {
      optionStorageKey(id, option.id);
    }
    return { id, zoneIds, settings };
  },
  bindEncounter = (
    definition: Definition,
    compiled: CompiledContent,
    { zoneIds, settings }: EncounterMetadata,
  ): EncounterRegistration => {
    const triggers = definition.triggers ?? [],
      ids = new Set(triggers.map(({ id }) => id));
    if (ids.size !== triggers.length || triggers.some(({ id }) => id.trim() === "")) {
      throw new Error(`Encounter trigger IDs must be nonempty and unique: ${definition.id}`);
    }
    const { en: english, ko: korean } = compiled.catalogs,
      text = resolveLogText([english.logText, korean.logText]),
      { messageContract } = compiled,
      names = new Map<string, string[] | undefined>(),
      resolveName = (value: string) => {
        if (!names.has(value)) {
          names.set(value, nameValues([english, korean], value));
        }
        return names.get(value);
      },
      translatedMatch = (match: Match): Match =>
        Object.fromEntries(
          Object.entries(match).map(([field, value]) => {
            if (!timelineNameFields.has(field)) {
              return [field, value];
            }
            const values = alternatives(value).map((entry) => z.string().safeParse(entry).data),
              translated = values.map((entry) =>
                entry === undefined ? undefined : resolveName(entry),
              );
            if (translated.every((patterns) => patterns === undefined)) {
              return [field, value];
            }
            const patterns = values.flatMap(
              (entry, index) =>
                translated[index] ?? (entry === undefined ? [] : [translationRules.escape(entry)]),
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
          // Validate each filter before intersection can hide an empty or oversized alternative.
          if (common.text !== undefined) {
            directTextSchema.parse(common.text);
          }
          if (specific.text !== undefined) {
            const authoredText = authoredTextSchema.parse(specific.text);
            textMode = authoredText.mode;
            specific = {
              ...specific,
              text:
                "logText" in authoredText
                  ? directTextSchema.parse(text(authoredText.logText))
                  : authoredText.value,
            };
          }
        }
        const { phase, ...match } = triggerMatch.combine(
            translatedMatch(common),
            translatedMatch(specific),
            { eventKind, id, textMode },
          ),
          task = hooks.task,
          cancellation = sessionSchemas.taskCancellationSchema.parse(task?.cancelOn);
        return {
          ...hooks,
          task:
            cancellation === undefined
              ? task
              : {
                  ...task,
                  cancelOn:
                    "on" in cancellation
                      ? {
                          ...cancellation,
                          on: {
                            ...cancellation.on,
                            match: translatedMatch(cancellation.on.match),
                          },
                        }
                      : cancellation,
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
      for (const key of optionTextKeys(settings)) {
        if (!Object.hasOwn(english.settings, key) || !Object.hasOwn(korean.settings, key)) {
          throw new Error(`Missing content settings text: ${definition.id}/${key}`);
        }
      }
    }
    type ResetMatcher =
      | ReturnType<typeof bind>["on"]
      | z.input<typeof sessionSchemas.combatResetSchema>;
    const registration: EncounterRegistration = {
      id: definition.id,
      zoneIds,
      catalogs: compiled.catalogs,
      encounter: {
        id: definition.id,
        contentSettings: settings,
        messageContract,
        timeline: compiled.timeline,
        initialState: definition.initialState,
        rootActor: definition.rootActor,
        resetOn: definition.resetOn?.flatMap<ResetMatcher>((rule) => {
          if ("combatTransition" in rule) {
            return [rule];
          }
          return observedKinds(rule.eventKind).map(
            (kind) => bind({ match: rule.match }, kind, 0, `${definition.id}/reset`).on,
          );
        }),

        zoneId: zoneIds[0],
        mechanicRounds: triggers.flatMap((rule) => {
          if (!("events" in rule) || rule.round === undefined) {
            return [];
          }
          return [
            {
              groupId: rule.id,
              startOn: alternatives(rule.round.startOn),
              endOn: rule.round.endOn === undefined ? [] : alternatives(rule.round.endOn),
            },
          ];
        }),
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
          // The group name provides contextual typing. The handler keys determine dispatch.
          const groupRules = Object.entries(rule.events).flatMap(([eventKind, handlers]) =>
            alternatives(handlers).flatMap((handler, index) =>
              observedKinds(eventKind).map((kind) => {
                const id =
                  eventKind === "ActionEffect" ? [rule.id, eventKind, kind] : [rule.id, kind];
                return Object.assign(bind(handler, kind, order, rule.id, rule.match), {
                  id: JSON.stringify(isList(handlers) ? [...id, index] : id),
                  groupId: rule.id,
                  groupCondition: rule.condition,
                  scope: rule.scope,
                  suppressMs: handler.suppressMs ?? rule.suppressMs,
                });
              }),
            ),
          );
          if (groupRules.length === 0) {
            throw new Error(`Event group requires at least one handler: ${rule.id}`);
          }
          return groupRules;
        }),
        timelineTriggers: triggers.flatMap((rule, order) => {
          if (!("on" in rule)) {
            return [];
          }
          const { on, alert, condition } = rule,
            eventIds = new Set(cueIdsSchema.parse(alternatives(on.eventId)));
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
    return settings === undefined ? registration : { ...registration, settings };
  };

const encounterFactories = new WeakSet<EncounterFactory>();
const encounterFactorySchema = z
  .custom<EncounterFactory>()
  .refine((factory) => encounterFactories.has(factory));

const defineEncounter = <const D extends Definition>(
  definition: D & NoInfer<CheckedDefinition<D>>,
): EncounterFactory => {
  const metadata = encounterMetadata(definition);
  const prepare = Object.assign(
    (compiled: CompiledContent) => bindEncounter(definition, compiled, metadata),
    {
      metadata,
    },
  );
  encounterFactories.add(prepare);
  return prepare;
};

function compileEncounter<const D extends Definition>(
  definition: D & NoInfer<CheckedDefinition<D>>,
  timeline: string | undefined,
  sources: CatalogSources,
): EncounterRegistration {
  return bindEncounter(
    definition,
    compileContent(readCatalogs(sources), readGlobalCatalogs(), timeline),
    encounterMetadata(definition),
  );
}

export { compileEncounter, defineEncounter, encounterFactorySchema };
