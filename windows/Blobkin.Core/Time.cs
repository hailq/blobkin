namespace Blobkin.Core;

/// <summary>Milliseconds since 1970, the unit used by every log Blobkin reads.</summary>
public static class Time
{
    public const double Minute = 60_000, Hour = 3_600_000, Day = 86_400_000;

    public static double Now => DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();

    /// <summary>How this computer writes the time of day.</summary>
    public static string Format { get; set; } = "HH:mm";

    /// <summary>When a jar fills up again: "14:30", or "Thu 14:30" when it is not soon.</summary>
    public static string Refill(double t, double now, TimeZoneInfo? zone = null) =>
        TimeZoneInfo.ConvertTime(DateTimeOffset.UnixEpoch.AddMilliseconds(t), zone ?? TimeZoneInfo.Local)
            .ToString(t - now < 20 * Hour ? Format : "ddd " + Format, System.Globalization.CultureInfo.InvariantCulture);
    public static string Weekday(double t, bool whole) =>
        TimeZoneInfo.ConvertTime(DateTimeOffset.UnixEpoch.AddMilliseconds(t), TimeZoneInfo.Local).ToString(whole ? "dddd" : "ddd", System.Globalization.CultureInfo.InvariantCulture);

    /// <summary>"31 December 2026"</summary>
    public static string Date(double t) => TimeZoneInfo.ConvertTime(DateTimeOffset.UnixEpoch.AddMilliseconds(t), TimeZoneInfo.Local).ToString("d MMMM yyyy", System.Globalization.CultureInfo.InvariantCulture);

    /// <summary>"2026-12-23T08:25:58.123Z" to milliseconds. Much faster than a date parser.</summary>
    internal static double? Millis(string? s)
    {
        if (s is null || s.Length < 20 || s[^1] != 'Z') return null;
        int N(int from, int count)
        {
            var n = 0;
            for (var i = from; i < from + count; i++) { if (!char.IsAsciiDigit(s[i])) return -1; n = n * 10 + s[i] - '0'; }
            return n;
        }
        int year = N(0, 4), month = N(5, 2), day = N(8, 2), hour = N(11, 2), minute = N(14, 2), second = N(17, 2);
        var fraction = s.Length >= 24 && s[19] == '.' ? N(20, 3) : 0;
        if (year < 1 || month is < 1 or > 12 || day < 1 || day > DateTime.DaysInMonth(year, month) || hour < 0 || minute < 0 || second < 0 || fraction < 0) return null;
        return (new DateTime(year, month, day, 0, 0, 0, DateTimeKind.Utc) - DateTime.UnixEpoch).TotalMilliseconds + hour * Hour + minute * Minute + second * 1000.0 + fraction;
    }

    /// <summary>Midnight at the start of a day, <paramref name="back"/> days before the day of <paramref name="now"/>.</summary>
    public static double StartOfDay(double now, int back = 0, TimeZoneInfo? zone = null)
    {
        zone ??= TimeZoneInfo.Local;
        var day = TimeZoneInfo.ConvertTime(DateTimeOffset.UnixEpoch.AddMilliseconds(now), zone).Date.AddDays(-back);
        // In some places the clock skips midnight, or shows it twice. The day starts at its first moment.
        while (zone.IsInvalidTime(day)) day = day.AddMinutes(15);
        var offset = zone.IsAmbiguousTime(day) ? zone.GetAmbiguousTimeOffsets(day).Max() : zone.GetUtcOffset(day);
        return new DateTimeOffset(day, offset).ToUnixTimeMilliseconds();
    }
}
