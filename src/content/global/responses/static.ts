import type { ResponseDefinition } from "$src/content/authoring";

type DecisionAlert = NonNullable<ReturnType<ResponseDefinition["evaluate"]>["alerts"]>[number];
type ResponseOptions = Readonly<
  Pick<
    DecisionAlert,
    "icon" | "severity" | "durationMs" | "expiresAtMs" | "countdownMs" | "speechKey"
  >
>;

const callout = (
    messageKey: string,
    options: Readonly<Omit<DecisionAlert, "messageKey">> = {},
  ): DecisionAlert => ({
    messageKey,
    speechKey: messageKey,
    severity: "alert",
    ...(options.expiresAtMs === undefined ? { durationMs: 3000 } : {}),
    ...options,
  }),
  staticResponse = (
    messageKey: string,
    options: ResponseOptions,
    severity: NonNullable<DecisionAlert["severity"]> = "alert",
  ): ResponseDefinition => ({
    evaluate: () => ({
      alerts: [callout(messageKey, { severity, ...options })],
    }),
  }),
  aoe = (options: ResponseOptions = {}): ResponseDefinition =>
    staticResponse("global.aoe", options, "info"),
  bigAoe = (options: ResponseOptions = {}): ResponseDefinition =>
    staticResponse("global.bigAoe", options, "info"),
  spread = (options: ResponseOptions = {}): ResponseDefinition =>
    staticResponse("global.spread", options, "info"),
  goLeft = (options: ResponseOptions = {}): ResponseDefinition =>
    staticResponse("global.goLeft", options),
  goRight = (options: ResponseOptions = {}): ResponseDefinition =>
    staticResponse("global.goRight", options),
  getBehind = (options: ResponseOptions = {}): ResponseDefinition =>
    staticResponse("global.getBehind", options),
  stopMoving = (options: ResponseOptions = {}): ResponseDefinition =>
    staticResponse("global.stopMoving", options, "alarm"),
  knockback = (options: ResponseOptions = {}): ResponseDefinition =>
    staticResponse("global.knockback", options),
  leftThenRight = (options: ResponseOptions = {}): ResponseDefinition =>
    staticResponse("global.leftThenRight", options),
  rightThenLeft = (options: ResponseOptions = {}): ResponseDefinition =>
    staticResponse("global.rightThenLeft", options);

export {
  aoe,
  bigAoe,
  spread,
  goLeft,
  goRight,
  getBehind,
  stopMoving,
  callout,
  knockback,
  leftThenRight,
  rightThenLeft,
};
export type { DecisionAlert, ResponseOptions };
