import type { Point2 } from "$src/content/api";

import type { RuneAxe } from "./magitaur/runes";
import type { MarbleState } from "./marble/state";
import type { OozeState } from "./stars/ooze";
import type { StarsTargets } from "./stars/targets";
import type { TabletState } from "./tablet/state";

export type State = {
  tablet: TabletState;
  marble: MarbleState;
  rune: RuneAxe | null;
  holyLanceAtMs: number | null;
  ooze: OozeState;
  starTargets: StarsTargets;
  starsSnowballs: { source: string; target: string }[];
  vengeful: { atMs: number; first: (Point2 & { actorId: string }) | null } | null;
  bridgeIdols: { north: string[]; south: string[] };
  sisyphusWedge: "cardinals" | "intercards" | "unknown";
};
