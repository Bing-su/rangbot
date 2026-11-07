using System;
using System.Globalization;

#pragma warning disable CA2249 // .NET Framework 4.8 lacks Contains with a StringComparison argument.
#pragma warning disable CA1846 // Shared with the .NET Framework 4.8 host, which lacks span-based numeric parsing.

namespace Rangbot.Host;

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
    /// <summary>The line is another numbered-log candidate; source fields still require engine validation.</summary>
    NetworkEncounter,
    /// <summary>A GameLog record matching an active encounter rule.</summary>
    MatchedGameLog,
    /// <summary>A diagnostic or metadata record that does not establish game input.</summary>
    NonGameRecord,
}

/// <summary>Classifies prefixes without retaining or validating log content.</summary>
public static class LogShapeClassifier
{
    internal static bool IsPlayerStats(string line)
        => line.StartsWith("12|", StringComparison.Ordinal)
            || (line.Length > 0 && line[0] == '[' && line.IndexOf(']') > 0
                && line.IndexOf("] PlayerStats 0C:", StringComparison.Ordinal) == line.IndexOf(']'));

    internal static uint? ReadPrimaryPlayerId(string line)
    {
        char delimiter;
        int start;
        if (line.StartsWith("02|", StringComparison.Ordinal))
        {
            delimiter = '|';
            start = line.IndexOf(delimiter, 3) + 1;
        }
        else if (line.Length > 0 && line[0] == '[')
        {
            const string header = "] ChangePrimaryPlayer 02:";
            int bracket = line.IndexOf(']');
            if (bracket < 0 || line.IndexOf(header, StringComparison.Ordinal) != bracket)
            {
                return null;
            }
            delimiter = ':';
            start = bracket + header.Length;
        }
        else
        {
            return null;
        }
        int end = line.IndexOf(delimiter, start);
        return start > 0 && end > start
            && uint.TryParse(line.Substring(start, end - start), NumberStyles.AllowHexSpecifier, CultureInfo.InvariantCulture, out uint id)
            ? id : null;
    }

    // Match the pinned 56-format catalog without assigning game semantics; 00 chat remains subject to its filter.
    private static bool IsKnownType(int type) =>
        type is >= 1 and <= 4 or 11 or 12 or >= 20 and <= 43 or >= 256 and <= 274 || IsParserDiagnostic(type);

    private static bool IsParserDiagnostic(int type) => type is >= 249 and <= 254;

    private static LogShape ClassifyNumbered(int type) => type is 32 or 256 || IsParserDiagnostic(type)
        ? LogShape.NonGameRecord : LogShape.NetworkEncounter;

    /// <summary>Selects a single callback record, preferring original numbered fields over display text.</summary>
    public static string? SelectCallbackLine(string? original, string? display, ChatFilter? filter, out LogShape shape)
    {
        // Display text can omit fields and replace delimiters. Apply the chat filter to the original text when available.
        // A recognized parsed original can carry the event when there is no display copy.
        if (original is { Length: > 0 } && (original[0] != '[' || string.IsNullOrEmpty(display)))
        {
            shape = Classify(original, filter);
            if (shape != LogShape.Other || original.StartsWith("00|", StringComparison.Ordinal))
            {
                return original;
            }
        }

        shape = Classify(display, filter);
        return display;
    }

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
            // Match the same trailing-text field as the engine, including literal pipes before the checksum.
            if (fields.Length >= 6 && filter is not null && filter.Matches(fields[2], string.Join("|", fields, 4, fields.Length - 5)))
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
        int separator = line.IndexOf('|');
        if (separator > 0
            && int.TryParse(line.Substring(0, separator), NumberStyles.None, CultureInfo.InvariantCulture, out int networkType)
            && IsKnownType(networkType)
            && line.Substring(0, separator) == networkType.ToString("D2", CultureInfo.InvariantCulture))
        {
            return ClassifyNumbered(networkType);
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
            // Only inspect the header immediately after the timestamp, e.g. "] 257 101:"; never scan chat text for a code.
            bool hasHeader = closingBracket >= 0 && closingBracket + 2 < line.Length && line[closingBracket + 1] == ' ';
            int messageEnd = !hasHeader ? -1 : line.IndexOf(' ', closingBracket + 2);
            int headerEnd = messageEnd < 0 ? -1 : line.IndexOf(':', messageEnd + 1);
            if (closingBracket >= 0 && messageEnd > closingBracket + 2 && headerEnd > messageEnd + 1
                && int.TryParse(line.Substring(messageEnd + 1, headerEnd - messageEnd - 1), NumberStyles.AllowHexSpecifier, CultureInfo.InvariantCulture, out int parsedType)
                && IsKnownType(parsedType))
            {
                return ClassifyNumbered(parsedType);
            }
        }
        return LogShape.Other;
    }
}
