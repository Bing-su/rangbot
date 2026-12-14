import { z } from "zod";

const combatRoleSchema = z.enum(["tank", "healer", "dps"]);
type CombatRole = z.infer<typeof combatRoleSchema>;

export { combatRoleSchema };
export type { CombatRole };
