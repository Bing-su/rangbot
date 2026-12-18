type role = | @as("tank") Tank | @as("healer") Healer | @as("dps") Dps

let combatRoleSchema = ZodSchema.enumeration([Tank, Healer, Dps])
