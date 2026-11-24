export function compileSignalPattern(source: string, ignoreCase = false): RegExp {
  return RegExp(`^(?:${source})(?![\\s\\S])`, ignoreCase ? "i" : "");
}
