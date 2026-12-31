using System.IO.Enumeration;
using System.Text.Json;

namespace Blobkin.Core;

/// <summary>Reads only the complete lines added to a file since the previous call.</summary>
sealed class Tail
{
    const int Chunk = 4 << 20;
    readonly Dictionary<string, long> offsets = [];

    public void Read(string file, long size, Action<ReadOnlyMemory<byte>> onLine)
    {
        var from = offsets.GetValueOrDefault(file);
        if (size < from) from = 0; // file was replaced
        if (size == from) return;
        try
        {
            using var handle = Files.Open(file);
            var buffer = new byte[(int)Math.Min(Chunk, size - from)];
            var held = 0; // the beginning of a line whose end was not read yet
            var position = from;
            while (position < size)
            {
                if (held == buffer.Length) Array.Resize(ref buffer, buffer.Length * 2);
                var n = RandomAccess.Read(handle, buffer.AsSpan(held, (int)Math.Min(buffer.Length - held, size - position)), position);
                if (n == 0) break;
                position += n;
                int filled = held + n, used = 0, look = held;
                while (buffer.AsSpan(look, filled - look).IndexOf((byte)'\n') is >= 0 and var hit)
                {
                    var end = look + hit;
                    if (end > used) onLine(buffer.AsMemory(used, end - used));
                    look = used = end + 1;
                }
                held = filled - used;
                if (used > 0) buffer.AsSpan(used, held).CopyTo(buffer);
            }
            offsets[file] = position - held;
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { } // gone or locked: next time
    }
}

static class Files
{
    /// <summary>Claude and Codex can go on writing, renaming and deleting the file.</summary>
    public static Microsoft.Win32.SafeHandles.SafeFileHandle Open(string file) =>
        File.OpenHandle(file, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);

    /// <summary>A whole small file, or null.</summary>
    public static byte[]? Contents(string file)
    {
        try
        {
            using var handle = Open(file);
            using var stream = new FileStream(handle, FileAccess.Read);
            using var all = new MemoryStream();
            stream.CopyTo(all);
            return all.ToArray();
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return null; }
    }

    /// <summary>All .jsonl files below a folder that changed after a moment, in a stable order.</summary>
    public static List<(string Path, long Size)> Logs(string folder, DateTime since = default)
    {
        var found = new List<(string Path, long Size)>();
        try
        {
            var all = new FileSystemEnumerable<string>(folder, (ref FileSystemEntry e) => e.ToFullPath(),
                new EnumerationOptions { RecurseSubdirectories = true, IgnoreInaccessible = true, AttributesToSkip = 0 })
            {
                ShouldIncludePredicate = (ref FileSystemEntry e) => !e.IsDirectory && e.FileName.EndsWith(".jsonl", StringComparison.Ordinal),
                ShouldRecursePredicate = (ref FileSystemEntry e) => (e.Attributes & FileAttributes.ReparsePoint) == 0, // no links in circles
            };
            foreach (var path in all)
            {
                // Ask the file itself: for a file somebody is writing, a Windows folder listing can show an old size.
                var info = new FileInfo(path);
                if (info.Exists && info.LastWriteTimeUtc >= since) found.Add((path, info.Length));
            }
        }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { } // no such folder
        found.Sort((a, b) => string.CompareOrdinal(a.Path, b.Path));
        return found;
    }
}

static class Json
{
    static readonly JsonDocumentOptions Deep = new() { MaxDepth = 512 };

    /// <summary>Without the invisible mark some Windows programs put at the beginning of a text file.</summary>
    public static ReadOnlyMemory<byte> Unmarked(ReadOnlyMemory<byte> text) => text.Span.StartsWith(System.Text.Encoding.UTF8.Preamble) ? text[3..] : text;

    /// <summary>A JSON object, or null for anything else.</summary>
    public static JsonDocument? Parse(ReadOnlyMemory<byte> text)
    {
        text = Unmarked(text);
        try
        {
            var d = JsonDocument.Parse(text, Deep);
            if (d.RootElement.ValueKind == JsonValueKind.Object) return d;
            d.Dispose();
        }
        catch (JsonException) { }
        return null;
    }

    static JsonElement? Get(this JsonElement? e, string key) =>
        e is { ValueKind: JsonValueKind.Object } o && o.TryGetProperty(key, out var v) ? v : null;

    public static string? Text(this JsonElement? e, string key)
    {
        if (e.Get(key) is not { ValueKind: JsonValueKind.String } v) return null;
        try { return v.GetString(); } catch (InvalidOperationException) { return null; } // broken characters
    }
    public static double Number(this JsonElement? e, string key) =>
        e.Get(key) switch { { ValueKind: JsonValueKind.Number } v when v.TryGetDouble(out var n) => n, { ValueKind: JsonValueKind.True } => 1, _ => 0 };
    /// <summary>A number, or null when there is none.</summary>
    public static double? Maybe(this JsonElement? e, string key) => e.Get(key) is { ValueKind: JsonValueKind.Number } v && v.TryGetDouble(out var n) ? n : null;
    public static IEnumerable<string> Texts(this JsonElement? e, string key) =>
        e.Get(key) is { ValueKind: JsonValueKind.Array } a ? [.. a.EnumerateArray().Where(x => x.ValueKind == JsonValueKind.String).Select(x => x.GetString()!)] : [];
    /// <summary>A small object as text.</summary>
    public static string Write(Action<Utf8JsonWriter> inside)
    {
        using var stream = new MemoryStream();
        using (var w = new Utf8JsonWriter(stream)) { w.WriteStartObject(); inside(w); w.WriteEndObject(); }
        return System.Text.Encoding.UTF8.GetString(stream.ToArray());
    }
    public static bool IsTrue(this JsonElement? e, string key) => e.Get(key) is { ValueKind: JsonValueKind.True };
    public static JsonElement? Object(this JsonElement? e, string key) => e.Get(key) is { ValueKind: JsonValueKind.Object } v ? v : null;

    public static bool Has(this ReadOnlyMemory<byte> line, ReadOnlySpan<byte> text) => line.Span.IndexOf(text) >= 0;
}
