using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Linq;
using System.Runtime.Serialization.Json;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Xml;
using Acornima;
using Jint;
using Jint.Native;
using Jint.Runtime;

namespace Rangbot.Host;

/// <summary>Bounded GameLog rules declared by the active encounter.</summary>
public sealed class ChatFilter : IDisposable
{
    private const int MaximumRules = 256;
    private const int MaximumTextLength = 256;
    private const int MaximumCodeLength = 8;
    private const int MaximumJsonLength = 65536;
    // Allow brief scheduling delays while keeping regex work bounded on ACT's callback thread.
    private static readonly TimeSpan PatternTimeout = TimeSpan.FromMilliseconds(20);
    // Allow cold JIT during rule preparation without widening the live matching budget.
    private static readonly TimeSpan CompilationTimeout = TimeSpan.FromSeconds(1);
    private readonly Rule[] rules;
    private readonly RegexPatterns? regexPatterns;

    private ChatFilter(Rule[] rules, RegexPatterns? regexPatterns)
    {
        this.rules = rules;
        this.regexPatterns = regexPatterns;
    }

    /// <summary>Releases the interpreter after the input session stops using this filter.</summary>
    public void Dispose() => regexPatterns?.Dispose();

    /// <summary>Rejects malformed, unbounded, or empty rules instead of widening the input filter.</summary>
    public static ChatFilter? Parse(string json) => Prepare(json, out _);

    internal static ChatFilter? Prepare(string json, out string failure)
    {
        failure = "ChatFilter: InvalidPayload";
        if (json is null || json.Length > MaximumJsonLength)
        {
            return null;
        }
        RegexPatterns? regexPatterns = null;
        List<Rule> rules = new();
        try
        {
            using XmlDictionaryReader reader = JsonReaderWriterFactory.CreateJsonReader(Encoding.UTF8.GetBytes(json), XmlDictionaryReaderQuotas.Max);
            reader.MoveToContent();
            if (reader.LocalName != "root" || reader.GetAttribute("type") != "array")
            {
                return null;
            }
            reader.ReadStartElement();
            while (reader.MoveToContent() == XmlNodeType.Element)
            {
                if (reader.LocalName != "item" || reader.GetAttribute("type") != "object" || rules.Count >= MaximumRules)
                {
                    return null;
                }
                Rule? rule = ReadRule(reader, ref regexPatterns);
                if (rule is null)
                {
                    failure = $"ChatFilter[{rules.Count}]: InvalidRule";
                    return null;
                }
                rules.Add(rule);
            }
            reader.ReadEndElement();
            if (reader.Read())
            {
                return null;
            }
            // A regex timeout must not suppress an independent literal match.
            ChatFilter filter = new(rules.OrderBy(rule => rule.Pattern is not null).ToArray(), regexPatterns);
            regexPatterns = null;
            failure = string.Empty;
            return filter;
        }
        catch (Exception error)
        {
            // Exception messages can contain chat text or local paths. Report only the type.
            failure = $"ChatFilter[{rules.Count}]: {error.GetBaseException().GetType().Name}";
            return null;
        }
        finally
        {
            regexPatterns?.Dispose();
        }
    }

    private static Rule? ReadRule(XmlDictionaryReader reader, ref RegexPatterns? regexPatterns)
    {
        string? code = null;
        string? mode = null;
        string? text = null;
        if (reader.IsEmptyElement)
        {
            return null;
        }
        reader.ReadStartElement();
        while (reader.MoveToContent() == XmlNodeType.Element)
        {
            string field = reader.LocalName;
            if (reader.GetAttribute("type") != "string")
            {
                return null;
            }
            string value = reader.ReadElementContentAsString();
            switch (field)
            {
                case "code" when code is null:
                    code = value;
                    break;
                case "mode" when mode is null:
                    mode = value;
                    break;
                case "text" when text is null:
                    text = value;
                    break;
                default:
                    return null;
            }
        }
        reader.ReadEndElement();
        if (!ValidCode(code) || string.IsNullOrEmpty(text) || text!.Length > MaximumTextLength
            || (mode != "exact" && mode != "prefix" && mode != "suffix" && mode != "regex"))
        {
            return null;
        }
        JsRegExp? pattern = mode == "regex" ? (regexPatterns ??= new RegexPatterns()).Compile(text) : null;
        return new Rule(code!, mode, text, pattern);
    }

    /// <summary>Matches a chat code and its declared text rule.</summary>
    public bool Matches(string code, string text)
    {
        Stopwatch? regexElapsed = null;
        foreach (Rule rule in rules)
        {
            if (!string.Equals(rule.Code, code, StringComparison.OrdinalIgnoreCase))
            {
                continue;
            }
            if (rule.Pattern is { } pattern)
            {
                // Limit the whole batch as well as each match so many near-timeouts cannot stall ACT.
                regexElapsed ??= Stopwatch.StartNew();
                TimeSpan remaining = PatternTimeout - regexElapsed.Elapsed;
                if (remaining <= TimeSpan.Zero)
                {
                    return false;
                }
                try
                {
                    bool? matched = regexPatterns!.TryMatch(pattern, text);
                    if (matched is true)
                    {
                        return true;
                    }
                    if (matched is null)
                    {
                        return false;
                    }
                }
                catch (Exception error) when (error is RegexMatchTimeoutException or JavaScriptException)
                {
                    return false;
                }
                continue;
            }
            if (rule.Mode == "exact" && string.Equals(rule.Text, text, StringComparison.Ordinal)
                || rule.Mode == "prefix" && text.StartsWith(rule.Text, StringComparison.Ordinal)
                || rule.Mode == "suffix" && text.EndsWith(rule.Text!, StringComparison.Ordinal))
            {
                return true;
            }
        }
        return false;
    }

    private static bool ValidCode(string? code)
    {
        if (code is null || code.Length == 0 || code.Length > MaximumCodeLength)
        {
            return false;
        }
        foreach (char value in code)
        {
            if (!((value >= '0' && value <= '9') || (value >= 'a' && value <= 'f') || (value >= 'A' && value <= 'F')))
            {
                return false;
            }
        }
        return true;
    }

    private sealed class Rule
    {
        public Rule(string code, string mode, string text, JsRegExp? pattern)
        {
            Code = code;
            Mode = mode;
            Text = text;
            Pattern = pattern;
        }
        public string Code { get; }
        public string Mode { get; }
        public string Text { get; }
        public JsRegExp? Pattern { get; }
    }

    private sealed class RegexPatterns : IDisposable
    {
        private readonly object gate = new();
        private readonly Engine engine;
        private readonly JsValue factory;
        private readonly JsValue matcher;
        private bool disposed;

        internal RegexPatterns()
        {
            // Building a new subscription must not contend with the active filter in the ACT callback.
            engine = new Engine(options => options.Constraints.RegexTimeout = PatternTimeout);
            try
            {
                factory = engine.Evaluate("""
                    pattern => {
                        // Validate the raw expression before applying the full-field wrapper.
                        new RegExp(pattern);
                        // Jint's custom engine misses case folding for the legacy identity escape \k.
                        // It denotes a literal k only when the pattern has no named capture.
                        const tokens = pattern.match(/\[(?:\\[\s\S]|[^\\\]])*\]|\\[\s\S]|\(\?<(?![=!])/g);
                        const source = tokens?.includes("(?<") ? pattern
                            : pattern.replace(/\\[\s\S]/g, escape => escape === "\\k" ? "k" : escape);
                        // With no outer flags, -i preserves case sensitivity and selects Jint's own engine.
                        return new RegExp("^(?-i:" + source + ")(?![\\s\\S])");
                    }
                    """, parsingOptions: new ScriptParsingOptions { RegexTimeout = CompilationTimeout });
                matcher = engine.Evaluate("(regex, text) => regex.test(text)");
            }
            catch
            {
                engine.Dispose();
                throw;
            }
        }

        internal JsRegExp Compile(string text)
        {
            JsRegExp pattern = (JsRegExp)engine.Invoke(factory, text);
            // Warm the matcher before ACT's batch clock starts; cold JIT must not consume the first emote's budget.
            engine.Invoke(matcher, pattern, string.Empty);
            // Drop the preparation timeout carried by Jint; matches use the live matching budget.
            pattern.ParseResult = RegExpParseResult.ForSuccess(pattern.ParseResult.ConversionResult);
            return pattern;
        }

        internal bool? TryMatch(JsRegExp pattern, string text)
        {
            if (!Monitor.TryEnter(gate))
            {
                return null;
            }
            try
            {
                return disposed ? null : engine.Invoke(matcher, pattern, text).AsBoolean();
            }
            finally
            {
                Monitor.Exit(gate);
            }
        }

        public void Dispose()
        {
            lock (gate)
            {
                disposed = true;
                engine.Dispose();
            }
        }
    }
}
