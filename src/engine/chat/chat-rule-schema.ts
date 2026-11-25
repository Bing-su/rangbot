// These bounds match the host's input-filter contract.
import { z } from "zod";

const chatTextMode = z.enum(["exact", "prefix", "suffix"]),
  chatText = z.string().min(1).max(256),
  chatRuleSchema = z.strictObject({
    code: z
      .string()
      .min(1)
      .max(8)
      .regex(/^[0-9a-f]+$/i)
      .transform((value) => value.toUpperCase()),
    mode: chatTextMode,
    text: chatText,
  });

type ChatTextMode = z.infer<typeof chatTextMode>;

export { chatRuleSchema, chatText, chatTextMode };
export type { ChatTextMode };
