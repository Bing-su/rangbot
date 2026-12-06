import type { Point2 } from "$src/content/api";

import type { RubyStone } from "./topaz";

export const source = "Proto-Carbuncle";
export type State = {
  victim: { id: string; name: string } | null;
  rubyOneStones: readonly Point2[];
  rubyOneDone: boolean;
  cluster: readonly RubyStone[];
  clusterAction: string | null;
  clawHitCount: number;
};
