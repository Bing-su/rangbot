using System;

#pragma warning disable CA2249 // .NET Framework 4.8 lacks Contains with a StringComparison argument.

namespace Cactbot3.Host;

/// <summary>Prefix categories for non-persistent ACT callback diagnostics.</summary>
public enum LogShape
{
    /// <summary>The line did not match a supported prefix.</summary>
    Other,
    /// <summary>The line begins with network zone record type 01.</summary>
    NetworkZone,
    /// <summary>The line begins with network cast record type 20.</summary>
    NetworkCast,
    /// <summary>The line resembles a parsed territory record.</summary>
    ParsedZone,
    /// <summary>The line resembles a parsed cast record.</summary>
    ParsedCast,
    /// <summary>The line begins with a network player, ability, or head-marker record.</summary>
    NetworkEncounter,
    /// <summary>A specifically permitted test echo record.</summary>
    NetworkTestEcho,
}

/// <summary>Classifies prefixes without retaining or validating log content.</summary>
public static class LogShapeClassifier
{
    /// <summary>Returns a candidate shape; the full line still requires parsing.</summary>
    public static LogShape Classify(string? line)
    {
        if (line is null)
        {
            return LogShape.Other;
        }
        if (line.StartsWith("00|", StringComparison.Ordinal))
        {
            string[] fields = line.Split('|');
            if (fields.Length == 6 && fields[2] == "0038"
                && (fields[4] == "testNetRegexTimeline" || fields[4] == "cactbot test trigger countdown"
                    || fields[4] == "cactbot 트리거 카운트다운 테스트"))
            {
                return LogShape.NetworkTestEcho;
            }
            return LogShape.Other;
        }
        if (line.StartsWith("01|", StringComparison.Ordinal))
        {
            return LogShape.NetworkZone;
        }
        if (line.StartsWith("20|", StringComparison.Ordinal))
        {
            return LogShape.NetworkCast;
        }
        if (line.StartsWith("02|", StringComparison.Ordinal) || line.StartsWith("21|", StringComparison.Ordinal)
            || line.StartsWith("22|", StringComparison.Ordinal) || line.StartsWith("27|", StringComparison.Ordinal))
        {
            return LogShape.NetworkEncounter;
        }
        if (line.Length > 0 && line[0] == '[')
        {
            int closingBracket = line.IndexOf(']');
            const string echoPrefix = "] ChatLog 00:0038::";
            if (closingBracket >= 0 && line.IndexOf(echoPrefix, StringComparison.Ordinal) == closingBracket)
            {
                string text = line.Substring(closingBracket + echoPrefix.Length);
                if (text == "testNetRegexTimeline" || text == "cactbot test trigger countdown"
                    || text == "cactbot 트리거 카운트다운 테스트")
                {
                    return LogShape.NetworkTestEcho;
                }
            }
            if (closingBracket >= 0 && line.IndexOf("] Territory 01:", StringComparison.Ordinal) == closingBracket)
            {
                return LogShape.ParsedZone;
            }
            if (closingBracket >= 0 && line.IndexOf("] StartsCasting 14:", StringComparison.Ordinal) == closingBracket)
            {
                return LogShape.ParsedCast;
            }
        }
        return LogShape.Other;
    }
}
