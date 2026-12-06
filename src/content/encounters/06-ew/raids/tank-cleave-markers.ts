import { type EncounterTriggers, callout, isYou } from "$src/content/api";

export type TankCleaveState = {
  tankCleave: TankMarkerBatch | null;
};

export type TankMarkerBatch = { startedAt: number; onSelf: boolean };
type MarkerTiming = { collectMs: number; suppressMs: number };

const cleaveTiming = { collectMs: 300, suppressMs: 5000 };

export function collectTankMarkers(
  batch: TankMarkerBatch | null,
  nowMs: number,
  onSelf: boolean,
  timing: MarkerTiming,
): TankMarkerBatch {
  if (batch === null || nowMs - batch.startedAt >= timing.suppressMs) {
    return { startedAt: nowMs, onSelf };
  }
  if (onSelf && !batch.onSelf && nowMs - batch.startedAt <= timing.collectMs) {
    return { ...batch, onSelf };
  }
  return batch;
}

export function tankCleaveMarkers(
  id: string,
  markerId: string,
): EncounterTriggers<TankCleaveState> {
  return [
    {
      id: `${id}-collect`,
      eventKind: "headMarker",
      match: { markerId },
      updateState: (context) => ({
        tankCleave: collectTankMarkers(
          context.state.tankCleave,
          context.nowMs,
          isYou(context),
          cleaveTiming,
        ),
      }),
    },
    {
      id: `${id}-warning`,
      eventKind: "headMarker",
      match: { markerId },
      delayMs: cleaveTiming.collectMs,
      suppressMs: cleaveTiming.suppressMs,
      postRun: ({ state }) => ({
        alerts: [
          callout(
            state.tankCleave?.onSelf === true ? "global.tankCleave" : "global.avoidTankCleave",
          ),
        ],
      }),
    },
  ];
}
