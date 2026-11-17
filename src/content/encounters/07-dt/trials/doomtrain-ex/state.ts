import type { Direction16 } from "$src/content/api";
import type { Cardinal, HailMoves } from "$src/content/encounters/07-dt/trials/doomtrain-geometry";

export type Phase = "car1" | "car2" | "adds" | "car3" | "car4" | "car5" | "car6";

export type State = {
  phase: Phase;
  stored: "pairs" | "spread" | null;
  turretSide: "east" | "west" | null;
  car2Count: number;
  car6Count: number;
  psychokinesisCount: number;
  train: { id: string; speed: "slow" | "fast" } | null;
  trainDirection: Direction16 | null;
  cleaveOnMe: boolean;
  hailActorId: string | null;
  findingHailActor: boolean;
  hailLanding: Cardinal;
  hailMoves: HailMoves;
  hailArmed: boolean;
};
