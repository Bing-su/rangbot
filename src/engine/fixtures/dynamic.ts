/* oxlint-disable id-length, no-magic-numbers -- Synthetic diagrams use normalized x/y coordinates. */
// Cast duration deliberately selects the example direction; it is not a game mechanic.
const resolve = (event: { castSeconds: number }) => {
    let destination = 0.2,
      messageKey = "moveLeft";
    if (event.castSeconds === 5) {
      destination = 0.8;
      messageKey = "moveRight";
    } else if (event.castSeconds !== 3) {
      return undefined;
    }
    return {
      instruction: {
        elements: [
          { kind: "marker", position: { x: 0.5, y: 0.5 }, radius: 0.16, role: "danger" },
          { kind: "marker", position: { x: destination, y: 0.3 }, radius: 0.1, role: "safe" },
          {
            kind: "path",
            points: [
              { x: 0.5, y: 0.9 },
              { x: destination, y: 0.3 },
            ],
            role: "safe",
            width: 0.03,
          },
        ],
        kind: "canvasScene",
        reference: { kind: "screen" },
      },
      messageKey,
    };
  },
  dynamic = {
    entries: [],
    syncAbilityId: "ABCD",
    syncOffsetMs: 0,
    triggers: [
      {
        abilityId: "ABCD",
        delayMs: 1000,
        messageKey: "directionUnknown",
        messageKeys: ["moveLeft", "moveRight"],
        resolve,
      },
    ],
    zoneId: "123",
  } as const;

export default dynamic;
