using System;
using System.Collections.Generic;
using System.Runtime.Serialization.Json;
using System.Text;
using System.Xml;

namespace Cactbot3.Host;

/// <summary>Bounded literal GameLog rules declared by the active encounter.</summary>
public sealed class ChatFilter
{
    private const int MaximumRules = 256;
    private const int MaximumTextLength = 256;
    private const int MaximumCodeLength = 8;
    private const int MaximumJsonLength = 65536;
    private readonly Rule[] rules;

    private ChatFilter(Rule[] rules) => this.rules = rules;

    /// <summary>Rejects malformed, unbounded, or empty rules instead of widening the input filter.</summary>
    public static ChatFilter? Parse(string json)
    {
        if (json is null || json.Length > MaximumJsonLength)
        {
            return null;
        }
        try
        {
            using XmlDictionaryReader reader = JsonReaderWriterFactory.CreateJsonReader(Encoding.UTF8.GetBytes(json), XmlDictionaryReaderQuotas.Max);
            reader.MoveToContent();
            if (reader.LocalName != "root" || reader.GetAttribute("type") != "array")
            {
                return null;
            }
            List<Rule> rules = new();
            reader.ReadStartElement();
            while (reader.MoveToContent() == XmlNodeType.Element)
            {
                if (reader.LocalName != "item" || reader.GetAttribute("type") != "object" || rules.Count >= MaximumRules)
                {
                    return null;
                }
                Rule? rule = ReadRule(reader);
                if (rule is null)
                {
                    return null;
                }
                rules.Add(rule);
            }
            reader.ReadEndElement();
            if (reader.Read())
            {
                return null;
            }
            return new ChatFilter(rules.ToArray());
        }
        catch (Exception)
        {
            // Invalid input must fail closed and must not activate a previous filter.
            return null;
        }
    }

    private static Rule? ReadRule(XmlDictionaryReader reader)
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
            || (mode != "exact" && mode != "prefix" && mode != "suffix"))
        {
            return null;
        }
        return new Rule(code!, mode, text);
    }

    /// <summary>Matches the same code and literal text semantics as the encounter session.</summary>
    public bool Matches(string code, string text)
    {
        foreach (Rule rule in rules)
        {
            if (string.Equals(rule.Code, code, StringComparison.OrdinalIgnoreCase)
                && (rule.Mode == "exact" && string.Equals(rule.Text, text, StringComparison.Ordinal)
                    || rule.Mode == "prefix" && text.StartsWith(rule.Text, StringComparison.Ordinal)
                    || rule.Mode == "suffix" && text.EndsWith(rule.Text!, StringComparison.Ordinal)))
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
        public Rule(string code, string mode, string text)
        {
            Code = code;
            Mode = mode;
            Text = text;
        }
        public string Code { get; }
        public string Mode { get; }
        public string Text { get; }
    }
}
