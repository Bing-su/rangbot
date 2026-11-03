import { z } from "zod";

import { chatRuleSchema } from "./chat-rule-schema";

// Share the host's list bound with inspectors, e.g. 257 exact echoes cannot be subscribed.
const chatRulesSchema = z.array(chatRuleSchema).max(256);

export { chatRulesSchema };
