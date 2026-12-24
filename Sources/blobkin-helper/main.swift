import Foundation
import BlobkinNotes

// Started by Claude Code. Whatever happens it exits with 0, so it can never get in Claude's way.
//   blobkin-helper hook     notes what state a session is in, prints nothing
//   blobkin-helper status   notes the plan limits, prints a short status line
//   blobkin-helper pass     notes the plan limits, hands its input on to the person's own status line
let input = FileHandle.standardInput.readDataToEndOfFile()
// It lives in <Blobkin's folder>/bin and writes next to that.
let folder = ((Bundle.main.executablePath! as NSString).deletingLastPathComponent as NSString).deletingLastPathComponent
let notes = Notes(folder: folder)

switch CommandLine.arguments.dropFirst().first {
case "hook": notes.event(input, projectFolder: ProcessInfo.processInfo.environment["CLAUDE_PROJECT_DIR"])
case "status": print(notes.status(input))
case "pass":
    notes.status(input)
    signal(SIGPIPE, SIG_IGN)
    try? FileHandle.standardOutput.write(contentsOf: input)
default: break
}
