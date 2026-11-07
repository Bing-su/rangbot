import type { ResponseDefinition } from "$src/content/authoring";

type DecisionAlert = NonNullable<ReturnType<ResponseDefinition["evaluate"]>["alerts"]>[number];
type ResponseOptions = Readonly<
  Pick<DecisionAlert, "icon" | "severity" | "durationMs" | "speechKey">
>;

const callout = (
    messageKey: string,
    severity: NonNullable<DecisionAlert["severity"]> = "alert",
    durationMs = 3000,
  ): DecisionAlert => ({ messageKey, speechKey: messageKey, severity, durationMs }),
  staticResponse = (
    messageKey: string,
    options: ResponseOptions,
    severity: NonNullable<DecisionAlert["severity"]> = "alert",
  ): ResponseDefinition => ({
    outputMessages: [messageKey, ...(options.speechKey === undefined ? [] : [options.speechKey])],
    evaluate: () => ({
      alerts: [{ ...callout(messageKey, severity), ...options }],
    }),
  }),
  aoe = (options: ResponseOptions = {}): ResponseDefinition =>
    staticResponse("global.aoe", options, "info"),
  knockback = (options: ResponseOptions = {}): ResponseDefinition =>
    staticResponse("global.knockback", options),
  leftThenRight = (options: ResponseOptions = {}): ResponseDefinition =>
    staticResponse("global.leftThenRight", options),
  rightThenLeft = (options: ResponseOptions = {}): ResponseDefinition =>
    staticResponse("global.rightThenLeft", options);

export { aoe, callout, knockback, leftThenRight, rightThenLeft };
export type { DecisionAlert, ResponseOptions };
