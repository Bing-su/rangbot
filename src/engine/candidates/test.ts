// Partial port of cactbot's test encounter; unimplemented test commands are not implied.
const testEncounter = {
  chatSync: [{ code: "0038", offsetMs: 0, text: "testNetRegexTimeline" }],
  chatTriggers: [
    {
      code: "0038",
      delayMs: 2000,
      messageKey: "triggerCountdown",
      text: "cactbot test trigger countdown",
    },
    {
      code: "0038",
      delayMs: 2000,
      messageKey: "triggerCountdown",
      text: "cactbot 트리거 카운트다운 테스트",
    },
  ],
  entries: [
    { id: "angryDummy", offsetMs: 6000 },
    { id: "longCastbar", offsetMs: 10_000 },
    { id: "finalSting", offsetMs: 15_000 },
    { id: "dummyStandsStill", offsetMs: 30_000 },
  ],
  zoneId: "86",
} as const;

export default testEncounter;
