import { registry } from "$src/content/registry";
import { alertPresentation } from "$src/engine/alert-presentation";
import { router } from "$src/engine/encounter-router";

const scenes = ["automatic", "unselected", "loop", "overlap", "diagrams", "speech"] as const;
type Scene = (typeof scenes)[number];

const create = (scene: Scene) => {
    const registered = registry.find(({ id }) => id === "summerford");
    if (registered === undefined) {
      throw new Error("Summerford content is unavailable");
    }
    const { id, encounter, zoneIds } = registered;
    let state = router.create([{ id, encounter, zoneIds }], "summerford-demo", {
        logLanguage: "en",
      }),
      alerts: Parameters<typeof alertPresentation.apply>[0] = [],
      sequence = 0,
      cursor = 0;
    const commands = [
        { at: 0, text: "rangbot start" },
        { at: 0, text: "rangbot overlay" },
        { at: 500, text: "rangbot audio" },
        { at: 2000, text: "rangbot sync" },
        ...(scene === "speech" ? [{ at: 3000, text: "rangbot speech" }] : []),
        ...(scene === "speech" ? [{ at: 3500, text: "rangbot audio" }] : []),
        { at: 4500, text: "rangbot reaction" },
        ...(scene === "unselected"
          ? []
          : [
              { at: 4500, text: "rangbot left" },
              { at: 7000, text: "rangbot merge" },
            ]),
        { at: 10_000, text: "rangbot cycle" },
        { at: 14_000, text: "rangbot exit" },
        { at: 17_000, text: "rangbot complete" },
        ...(scene === "diagrams"
          ? [
              { at: 18_000, text: "rangbot grid" },
              { at: 22_000, text: "rangbot sector" },
              { at: 26_000, text: "rangbot path" },
            ]
          : []),
        { at: 30_000, text: "rangbot finish" },
      ],
      step = (elapsedMs: number, text?: string) => {
        sequence += 1;
        const common = { sourceId: "summerford-demo", sequence, elapsedMs },
          input =
            text === undefined
              ? { ...common, kind: "tick" }
              : {
                  ...common,
                  kind: "log",
                  imported: false,
                  line: `[12:00:00.000] ChatLog 00:0038::${text}`,
                },
          result = router.step(state, input),
          presented = alertPresentation.apply(alerts, result.state.session.alertChanges);
        state = result.state;
        alerts = [
          ...presented.visible,
          ...state.session.alerts.filter((alert) => alert.display !== false),
        ].filter((alert) => elapsedMs < alert.dueMs + (alert.durationMs ?? 4000));
        return [...state.session.alerts, ...presented.announce];
      };
    sequence += 1;
    state = router.step(state, {
      sourceId: "summerford-demo",
      sequence,
      elapsedMs: 0,
      kind: "zoneSnapshot",
      zoneId: "86",
    }).state;
    return {
      registered,
      advance: (elapsedMs: number) => {
        const announcements: ReturnType<typeof step> = [];
        while (cursor < commands.length) {
          const command = commands[cursor];
          if (command === undefined || command.at > elapsedMs) {
            break;
          }
          announcements.push(...step(command.at, command.text));
          cursor += 1;
        }
        announcements.push(...step(elapsedMs));
        return { state, alerts, announcements };
      },
    };
  },
  checkpoints = {
    automatic: 0,
    unselected: 9500,
    loop: 3000,
    overlap: 5000,
    diagrams: 18_000,
    speech: 2500,
  } satisfies Record<Scene, number>,
  summerfordDemo = { create, scenes, checkpoints, durationMs: 30_000 };

export { summerfordDemo };
