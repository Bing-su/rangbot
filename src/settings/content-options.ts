import type { Immutable } from "immer";
import { z } from "zod";

import { triggerOptionKey } from "./trigger-options";

const identifier = z
  .string()
  .regex(/^[A-Za-z0-9_-]+$/)
  .max(64);
const textKey = z.string().nonempty();
const choiceSchema = z.strictObject({
  value: identifier,
  labelKey: textKey,
  descriptionKey: textKey.optional(),
  unavailableReasonKey: textKey.optional(),
});
const optionFields = {
  id: identifier,
  labelKey: textKey,
  descriptionKey: textKey.optional(),
  groupId: identifier.optional(),
  unavailableReasonKey: textKey.optional(),
};
const optionSchema = z.discriminatedUnion("kind", [
  z.strictObject({
    ...optionFields,
    kind: z.literal("select"),
    defaultValue: identifier,
    choices: z.array(choiceSchema).nonempty(),
  }),
  z.strictObject({ ...optionFields, kind: z.literal("boolean"), defaultValue: z.boolean() }),
]);
export const contentSettingsSchema = z
  .strictObject({
    titleKey: textKey,
    groups: z
      .array(
        z.strictObject({ id: identifier, labelKey: textKey, descriptionKey: textKey.optional() }),
      )
      .default([]),
    options: z.array(optionSchema).nonempty().max(64),
  })
  .superRefine((settings, context) => {
    const groups = settings.groups.map((group) => group.id);
    const options = settings.options.map((option) => option.id);
    if (new Set(groups).size !== groups.length || new Set(options).size !== options.length) {
      context.addIssue({ code: "custom", message: "Content option and group IDs must be unique" });
    }
    for (const option of settings.options) {
      if (option.groupId !== undefined && !groups.includes(option.groupId)) {
        context.addIssue({ code: "custom", message: `Unknown option group: ${option.groupId}` });
      }
      if (option.kind === "select") {
        const values = option.choices.map((choice) => choice.value);
        if (new Set(values).size !== values.length || !values.includes(option.defaultValue)) {
          context.addIssue({
            code: "custom",
            message: `Invalid option choices/default: ${option.id}`,
          });
        }
      }
    }
  });

export type ContentSettings = z.output<typeof contentSettingsSchema>;
export type ContentSettingsDefinition = Immutable<z.input<typeof contentSettingsSchema>>;
export type ContentOption = ContentSettings["options"][number];
export type ContentOptions = Readonly<Record<string, string | boolean | undefined>>;
// oxlint-disable-next-line typescript/no-generated-empty-object-type -- Hooks without a settings declaration cannot assume any option keys.
export type NoContentOptions = Record<never, never>;

export function optionStorageKey(encounterId: string, optionId: string): string {
  return triggerOptionKey.parse(`${encounterId}.${optionId}`);
}

export function optionTextKeys(settings: ContentSettings): string[] {
  const keys = [settings.titleKey];
  for (const group of settings.groups) {
    keys.push(group.labelKey);
    if (group.descriptionKey !== undefined) {
      keys.push(group.descriptionKey);
    }
  }
  for (const option of settings.options) {
    keys.push(option.labelKey);
    for (const key of [option.descriptionKey, option.unavailableReasonKey]) {
      if (key !== undefined) {
        keys.push(key);
      }
    }
    if (option.kind === "select") {
      for (const choice of option.choices) {
        keys.push(choice.labelKey);
        keys.push(
          ...[choice.descriptionKey, choice.unavailableReasonKey].filter(
            (key): key is string => key !== undefined,
          ),
        );
      }
    }
  }
  return keys;
}

export function optionValue(option: ContentOption, value: string | undefined): string {
  if (value === undefined) {
    return String(option.defaultValue);
  }
  const valid =
    option.kind === "boolean"
      ? value === "true" || value === "false"
      : option.choices.some((choice) => choice.value === value);
  if (!valid) {
    throw new Error(`Invalid content option: ${option.id}=${value}`);
  }
  return value;
}

const emptyOptions: ContentOptions = Object.freeze({});

export function resolveContentOptions(
  encounterId: string,
  settings: ContentSettings | undefined,
  values: Readonly<Record<string, string>>,
): ContentOptions {
  if (settings === undefined) {
    return emptyOptions;
  }
  return Object.freeze(
    Object.fromEntries(
      settings.options.map((option) => {
        const value = optionValue(option, values[optionStorageKey(encounterId, option.id)]);
        return [option.id, option.kind === "boolean" ? value === "true" : value];
      }),
    ),
  );
}

type OptionDefinitions = ContentSettingsDefinition["options"];
type OptionDefinition = OptionDefinitions[number];

type GuaranteedId<Id extends string, Candidates = Id> = Id extends Candidates
  ? string extends Id
    ? never
    : [Candidates] extends [Id]
      ? Id
      : never
  : never;

// Fixed tuple positions can guarantee an ID even next to a variable-length spread.
type GuaranteedIds<
  Options extends OptionDefinitions,
  Ids extends string = never,
> = Options extends readonly [
  infer First extends OptionDefinition,
  ...infer Rest extends OptionDefinitions,
]
  ? GuaranteedIds<Rest, Ids | GuaranteedId<First["id"]>>
  : Options extends readonly [
        ...infer Rest extends OptionDefinitions,
        infer Last extends OptionDefinition,
      ]
    ? GuaranteedIds<Rest, Ids | GuaranteedId<Last["id"]>>
    : Ids;

type OptionValues<Options extends OptionDefinitions> = {
  readonly [Option in Options[number] as Option["id"]]: Option extends { kind: "boolean" }
    ? boolean
    : Option extends { choices: readonly { value: infer Value extends string }[] }
      ? Value
      : never;
};

// Keep alternative option lists separate so each branch supplies only its own options.
type ValuesForOptions<Options extends OptionDefinitions> = Options extends OptionDefinitions
  ? Partial<OptionValues<Options>> & Pick<OptionValues<Options>, GuaranteedIds<Options>>
  : never;

export type ContentOptionValues<Definition extends ContentSettingsDefinition> = ValuesForOptions<
  Definition["options"]
>;
