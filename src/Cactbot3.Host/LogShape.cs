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
    /// <summary>The line is a candidate player, party, ability, or head-marker record.</summary>
    NetworkEncounter,
    /// <summary>A GameLog record matching an active encounter rule.</summary>
    MatchedGameLog,
}

/// <summary>Classifies prefixes without retaining or validating log content.</summary>
public static class LogShapeClassifier
{
    /// <summary>Returns a candidate shape; the full line still requires parsing.</summary>
    public static LogShape Classify(string? line, ChatFilter? filter = null)
    {
        if (line is null)
        {
            return LogShape.Other;
        }
        if (line.StartsWith("00|", StringComparison.Ordinal))
        {
            string[] fields = line.Split('|');
            if (fields.Length == 6 && filter is not null && filter.Matches(fields[2], fields[4]))
            {
                return LogShape.MatchedGameLog;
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
        if (line.StartsWith("02|", StringComparison.Ordinal) || line.StartsWith("11|", StringComparison.Ordinal) || line.StartsWith("12|", StringComparison.Ordinal) || line.StartsWith("21|", StringComparison.Ordinal)
            || line.StartsWith("22|", StringComparison.Ordinal) || line.StartsWith("27|", StringComparison.Ordinal))
        {
            return LogShape.NetworkEncounter;
        }
        if (line.Length > 0 && line[0] == '[')
        {
            int closingBracket = line.IndexOf(']');
            const string chatPrefix = "] ChatLog 00:";
            if (closingBracket >= 0 && filter is not null && line.IndexOf(chatPrefix, StringComparison.Ordinal) == closingBracket)
            {
                int codeStart = closingBracket + chatPrefix.Length;
                int codeEnd = line.IndexOf(':', codeStart);
                int nameEnd = codeEnd < 0 ? -1 : line.IndexOf(':', codeEnd + 1);
                if (codeEnd >= 0 && nameEnd >= 0
                    && filter.Matches(line.Substring(codeStart, codeEnd - codeStart), line.Substring(nameEnd + 1)))
                {
                    return LogShape.MatchedGameLog;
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
            if (closingBracket >= 0 && (line.IndexOf("] ActionEffect 15:", StringComparison.Ordinal) == closingBracket
                || line.IndexOf("] AOEActionEffect 16:", StringComparison.Ordinal) == closingBracket
                || line.IndexOf("] PlayerStats 0C:", StringComparison.Ordinal) == closingBracket
                || line.IndexOf("] PartyList 0B:", StringComparison.Ordinal) == closingBracket
                || line.IndexOf("] TargetIcon 1B:", StringComparison.Ordinal) == closingBracket
                || line.IndexOf("] ChangePrimaryPlayer 02:", StringComparison.Ordinal) == closingBracket))
            {
                return LogShape.NetworkEncounter;
            }
        }
        return LogShape.Other;
    }
}
