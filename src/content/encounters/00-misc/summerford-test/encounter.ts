import timelineKdl from "../../../../engine/timeline-kdl";
import timelineSource from "./timeline.kdl?raw";

// Partial port of cactbot's test encounter; unimplemented test commands are not implied.
const maximumKnownJob = 43,
  logLanguageValues = (context: { readonly logLanguage: string }) => ({
    language: context.logLanguage,
  }),
  configValues = (context: { readonly options: Readonly<Record<string, string>> }) => ({
    value: context.options["summerford.testTriggerOutput"] ?? "Unset Option",
  }),
  outputValues = (
    _context: unknown,
    _event: unknown,
    player: {
      readonly job: number | undefined;
      readonly name: string | undefined;
      readonly partyIds: readonly string[] | undefined;
      readonly playerId: string | undefined;
    },
  ) => {
    const { job: currentJob } = player,
      [firstName] = (player.name ?? "???").split(" ");
    let job: number | string = "unknown";
    // The historical job table is bounded; later IDs remain unknown.
    if (
      currentJob !== undefined &&
      currentJob <= maximumKnownJob &&
      player.playerId !== undefined &&
      player.partyIds?.includes(player.playerId) === true
    ) {
      job = currentJob;
    }
    return { job, player: firstName ?? "???" };
  },
  castValues = (event: { readonly sourceId: string; readonly abilityId: string }) => ({
    messageKey: "casting",
    values: { id: event.sourceId, spellId: event.abilityId },
  }),
  testEncounter = {
    chatActions: ["cactbot test combatant cast", "cactbot 스킬 시전 테스트"].map((text) => ({
      code: "0038",
      mode: "prefix",
      setFlag: "watchCast",
      text,
    })),
    chatJumps: [
      ...["test sync2", "테스트 싱크2"].map((text) => ({
        code: "0038",
        mode: "prefix",
        offsetMs: 50_000,
        targetMs: 100_000,
        text,
        windowAfterMs: 1000,
        windowBeforeMs: 100_000,
      })),
      ...["test sync3", "테스트 싱크3"].map((text) => ({
        code: "0038",
        mode: "prefix",
        offsetMs: 118_000,
        targetMs: 103_000,
        text,
        windowAfterMs: 10_000,
        windowBeforeMs: 10_000,
      })),
      ...["test sync4", "테스트 싱크4"].map((text) => ({
        code: "0038",
        mode: "prefix",
        offsetMs: 120_000,
        targetMs: 1_000_000,
        text,
        windowAfterMs: 2500,
        windowBeforeMs: 2500,
      })),
    ],
    chatResets: [
      "You bid farewell to the striking dummy",
      "나무인형에게 작별 인사를 합니다",
    ].flatMap((text) =>
      [text, `${text}.`].map((message) => ({ code: "001D", mode: "suffix", text: message })),
    ),
    chatResyncs: [
      { code: "0038", mode: "prefix", offsetMs: 25_000, text: "test sync1", windowMs: 30_000 },
      { code: "0038", mode: "prefix", offsetMs: 25_000, text: "테스트 싱크1", windowMs: 30_000 },
    ],
    chatSync: [
      { code: "0038", offsetMs: 0, text: "testNetRegexTimeline" },
      { code: "0039", mode: "prefix", offsetMs: 0, text: "Engage!" },
      { code: "0039", mode: "prefix", offsetMs: 0, text: "전투 시작!" },
      ...["You bow courteously to the striking dummy", "나무인형에게 공손하게 인사합니다"].flatMap(
        (text) =>
          [text, `${text}.`].map((message) => ({
            code: "001D",
            mode: "suffix",
            offsetMs: 0,
            text: message,
            windowAfterMs: 1000,
          })),
      ),
    ],
    chatTriggers: [
      ...["cactbot test outputStrings", "cactbot outputStrings 테스트"].map((text) => ({
        code: "0038",
        delayMs: 0,
        messageKey: "outputStrings",
        mode: "prefix",
        resolve: outputValues,
        severity: "info",
        text,
      })),
      ...["cactbot test config", "cactbot 설정 테스트"].map((text) => ({
        code: "0038",
        delayMs: 0,
        messageKey: "configValue",
        mode: "prefix",
        resolve: configValues,
        severity: "alert",
        text,
      })),
      ...["cactbot lang", "cactbot 언어"].map((text) => ({
        code: "0038",
        delayMs: 0,
        messageKey: "logLanguage",
        mode: "prefix",
        resolve: logLanguageValues,
        severity: "info",
        text,
      })),
      ...["You clap for the striking dummy", "나무인형에게 박수를 보냅니다"].flatMap((text) =>
        [text, `${text}.`].map((message) => ({
          code: "001D",
          delayMs: 0,
          display: false,
          messageKey: "clapSpeech",
          mode: "suffix",
          sound: "powerUp",
          speechKey: "clapSpeech",
          text: message,
        })),
      ),
      ...["You poke the striking dummy", "나무인형을 쿡쿡 찌릅니다"].flatMap((text) =>
        [text, `${text}.`].map((message) => ({
          code: "001D",
          counterKey: "pokes",
          delayMs: 0,
          messageKey: "poke",
          mode: "suffix",
          severity: "info",
          text: message,
        })),
      ),
      ...[
        "You burst out laughing at the striking dummy",
        "나무인형을 보고 폭소를 터뜨립니다",
      ].flatMap((text) =>
        [text, `${text}.`].map((message) => ({
          code: "001D",
          delayMs: 0,
          messageKey: "laugh",
          mode: "suffix",
          severity: "alarm",
          speechKey: "laughSpeech",
          suppressMs: 5000,
          text: message,
        })),
      ),
      ...[
        "You psych yourself up alongside the striking dummy",
        "나무인형에게 힘을 불어넣습니다",
      ].flatMap((text) =>
        [text, `${text}.`].map((message) => ({
          code: "001D",
          delayMs: 0,
          messageKey: "psych",
          mode: "suffix",
          severity: "alert",
          speechKey: "psychSpeech",
          text: message,
        })),
      ),
      ...["cactbot test response", "cactbot 응답 테스트"].flatMap((text) =>
        [
          { messageKey: "responseOne", severity: "alarm", speechKey: "responseFour" },
          { messageKey: "responseTwo", severity: "alert" },
          { messageKey: "responseThree", severity: "info" },
        ].map(({ messageKey, severity, speechKey }) => ({
          code: "0038",
          delayMs: 0,
          messageKey,
          mode: "prefix",
          severity,
          speechKey,
          text,
        })),
      ),
      {
        code: "0038",
        delayMs: 2000,
        durationMs: 7000,
        messageKey: "triggerCountdown",
        mode: "prefix",
        severity: "info",
        text: "cactbot test trigger countdown",
      },
      {
        code: "0038",
        delayMs: 2000,
        durationMs: 7000,
        messageKey: "triggerCountdown",
        mode: "prefix",
        severity: "info",
        text: "cactbot 트리거 카운트다운 테스트",
      },
    ],
    entries: timelineKdl.read(timelineSource),
    proximityWatches: ["cactbot test watch", "cactbot 탐지 테스트"].map((text) => ({
      code: "0038",
      distance: 5,
      messageKey: "dummyClose",
      mode: "prefix",
      targetNames: { en: "Striking Dummy", ko: "나무인형" },
      text,
      timeoutMs: 50_000,
    })),
    timelineTriggers: [
      {
        beforeMs: 0,
        delayMs: 10_000,
        elapsedValueKey: "elapsed",
        entryId: "angryDummy",
        messageKey: "elapsed",
        severity: "info",
        waitMs: 3000,
      },
      { beforeMs: 0, entryId: "almagest", messageKey: "almagest", severity: "alarm" },
      { beforeMs: 3000, entryId: "death", messageKey: "death", severity: "alarm" },
      {
        beforeMs: 2000,
        entryId: "superTankbuster",
        messageKey: "superTankbuster",
        severity: "alarm",
      },
      {
        beforeMs: 2000,
        entryId: "angryDummy",
        messageKey: "stackForAngryDummy",
        severity: "info",
        speechKey: "stackSpeech",
      },
      {
        beforeMs: 1000,
        display: false,
        entryId: "longCastbar",
        messageKey: "longCastbarWarning",
        severity: "alert",
        speechKey: "longCastbarWarning",
      },
      { beforeMs: 4000, entryId: "finalSting", messageKey: "finalStingWarning", severity: "alert" },
    ],
    triggers: [
      {
        consumeFlag: true,
        delayMs: 0,
        messageKey: "casting",
        requiresFlag: "watchCast",
        resolve: castValues,
        severity: "info",
      },
    ],
    zoneId: "86",
  } as const;

export default testEncounter;
