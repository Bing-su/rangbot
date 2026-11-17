import type { ActorReference } from "$src/content/api";

type Element = "wind" | "earth" | "ice";
type Phase = "p1" | Element | "p2";
type Laser = { actor: ActorReference; x: number; y: number };
type LaserLink = { sourceId: string; name: string; target: ActorReference; offset: -1 | 1 };
type Coronation = {
  links: readonly LaserLink[];
  samples: readonly Laser[];
  scanning: boolean;
  announced: boolean;
};
type State = {
  phase: Phase;
  windKnockback: "left" | "right" | null;
  gravity: "tower" | "spread" | "cone";
  authoritySpread: boolean;
  clockwise: Element | null;
  counterclockwise: Element | null;
  coronation: Coronation;
};

function emptyCoronation(scanning = false): Coronation {
  return { links: [], samples: [], scanning, announced: false };
}

export {
  type Coronation,
  type Element,
  type Laser,
  type LaserLink,
  type Phase,
  type State,
  emptyCoronation,
};
