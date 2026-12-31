using System.Text;
using Blobkin.Core;

// Started by Claude Code. Whatever happens it ends with 0 and complains to nobody, so it can never get in Claude's way.
//   blobkin-helper hook     notes what state a session is in, prints nothing
//   blobkin-helper status   notes the plan limits, prints a short status line
//   blobkin-helper pass     notes the plan limits, hands its input on to the person's own status line
try
{
    using var all = new MemoryStream();
    using (var from = Console.OpenStandardInput()) from.CopyTo(all);
    var input = all.GetBuffer().AsMemory(0, (int)all.Length);
    if (input.Span.StartsWith(Encoding.UTF8.Preamble)) input = input[3..]; // PowerShell can add this mark

    using var to = Console.OpenStandardOutput();
    // Hand it on first: nothing that goes wrong here may cost someone their own status line.
    if (args is ["pass", ..]) try { to.Write(Notes.Plain(input.Span)); to.Flush(); to.Dispose(); } catch (IOException) { }

    // It lives in <Blobkin's folder>/bin and writes next to that.
    var notes = new Notes(Path.GetDirectoryName(Path.GetDirectoryName(Environment.ProcessPath))!);
    if (args is ["status" or "pass", ..])
    {
        var line = "";
        try { line = notes.Status(input, Time.Now); }
        finally { if (args[0] == "status") to.Write(Encoding.UTF8.GetBytes(line + "\n")); }
    }
    else notes.Event(input, Environment.GetEnvironmentVariable("CLAUDE_PROJECT_DIR"), Time.Now); // "hook", which an old Claude Code may leave out
}
catch (Exception) { }
return 0;
