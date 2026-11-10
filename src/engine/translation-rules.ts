type Translation = string | readonly [string, ...string[]];
type Rule = Readonly<{
  key: string;
  pattern: RegExp;
  alternatives: readonly string[];
  replacement: string;
}>;
type Conflict = Readonly<{
  input: number;
  first: string;
  second: string;
  firstAlternative: number;
  secondAlternative: number;
}>;

const escape = (text: string): string => text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"),
  wholePattern = (source: string): RegExp => {
    // Validate the authored source before wrapper brackets can accidentally complete an invalid class.
    const pattern = new RegExp(source, "i");
    return new RegExp(`^(?:${pattern.source})(?![\\s\\S])`, "i");
  },
  validateReplacement = (pattern: RegExp, replacement: string): void => {
    // The empty alternative exposes capture metadata without needing a matching game input.
    const captures = new RegExp(`(?:${pattern.source})|`, "i").exec(""),
      count = (captures?.length ?? 1) - 1;
    for (const token of replacement.matchAll(/\$(\$|&|`|'|<[^>]*>|\d{1,2})/g)) {
      const reference = token[1] ?? "";
      if (reference.startsWith("<")) {
        const name = reference.slice(1, -1);
        if (!Object.hasOwn(captures?.groups ?? {}, name)) {
          throw new Error(`Unknown replacement capture ${token[0]} in ${pattern.source}`);
        }
      } else if (/^\d/.test(reference)) {
        const index = Number(reference),
          // JavaScript reads $12 as capture 1 followed by 2 when capture 12 does not exist.
          shorter = Math.floor(index / 10);
        if (index === 0 || (index > count && (shorter === 0 || shorter > count))) {
          throw new Error(`Unknown replacement capture ${token[0]} in ${pattern.source}`);
        }
      }
    }
  },
  prepare = (
    entries: readonly (readonly [string, Translation])[],
    kind: "timeline" | "names",
    resolve: (text: string) => string = (text) => text,
  ): readonly Rule[] =>
    entries.map(([key, value]) => {
      const pattern = new RegExp(key, "gi"),
        alternatives = (typeof value === "string" ? [value] : value).map(resolve);
      for (const replacement of alternatives) {
        validateReplacement(pattern, replacement);
      }
      const replacement =
        kind === "names" && alternatives.length > 1
          ? `(?:${alternatives.map((item) => `(?:${item})`).join("|")})`
          : (alternatives[0] ?? "");
      // Name aliases execute together as one pattern; collision checks must see that grouping too.
      return {
        alternatives: kind === "names" ? [replacement] : alternatives,
        key,
        pattern,
        replacement,
      };
    }),
  apply = (source: string, rule: Rule, replacement = rule.replacement): string =>
    // replace resets the global pattern's lastIndex, including after an earlier diagnostic test.
    source.replace(rule.pattern, replacement),
  replace = (source: string, rules: readonly Rule[]) => {
    let text = source,
      matched = false;
    for (const rule of rules) {
      rule.pattern.lastIndex = 0;
      matched ||= rule.pattern.test(text);
      text = apply(text, rule);
    }
    return { matched, text };
  },
  compareOrder = (source: string, first: Rule, second: Rule) => {
    const conflicts: { firstAlternative: number; secondAlternative: number }[] = [];
    // With neither pattern present, both orders leave this state unchanged; large identity catalogs need no replacements.
    first.pattern.lastIndex = 0;
    second.pattern.lastIndex = 0;
    if (!first.pattern.test(source) && !second.pattern.test(source)) {
      return conflicts;
    }
    for (const [firstAlternative, firstValue] of first.alternatives.entries()) {
      for (const [secondAlternative, secondValue] of second.alternatives.entries()) {
        const forward = apply(apply(source, first, firstValue), second, secondValue),
          reverse = apply(apply(source, second, secondValue), first, firstValue);
        if (forward !== reverse) {
          conflicts.push({ firstAlternative, secondAlternative });
        }
      }
    }
    return conflicts;
  },
  inspect = (inputs: readonly string[], rules: readonly Rule[]): Conflict[] => {
    const conflicts: Conflict[] = [];
    for (const [input, source] of inputs.entries()) {
      const states = new Set([source]);
      let current = source;
      for (const rule of rules) {
        current = apply(current, rule);
        states.add(current);
      }
      for (const state of states) {
        for (const [firstIndex, first] of rules.entries()) {
          for (const second of rules.slice(firstIndex + 1)) {
            conflicts.push(
              ...compareOrder(state, first, second).map(
                ({ firstAlternative, secondAlternative }) => ({
                  firstAlternative,
                  secondAlternative,
                  first: first.key,
                  input,
                  second: second.key,
                }),
              ),
            );
          }
        }
      }
    }
    return conflicts;
  },
  translationRules = { escape, inspect, prepare, replace, wholePattern };

export { translationRules };
export type { Rule, Translation };
