// These bounds match the host's input-filter contract.
import { z } from "zod";

const chatRuleSchema = z.strictObject({
  code: z
    .string()
    .min(1)
    .max(8)
    .regex(/^[0-9a-f]+$/i)
    .transform((value) => value.toUpperCase()),
  mode: z.enum(["exact", "prefix", "suffix"]),
  text: z.string().min(1).max(256),
});

type ChatTextMode = z.infer<typeof chatRuleSchema.shape.mode>;

export { chatRuleSchema };
export type { ChatTextMode };
