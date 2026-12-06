import type { GladiatorState } from "./gladiator";
import type { ShadowState } from "./shadowcaster";
import type { SilkieState } from "./silkie";

export type State = { silkie: SilkieState; gladiator: GladiatorState; shadow: ShadowState };
