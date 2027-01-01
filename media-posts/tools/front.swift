// Brings the app with the process ID in the argument to the front. Exits with 1 if it did not get there in 3 s.
// Needs the Accessibility permission if macOS refuses the plain request.
import AppKit
import ApplicationServices
let pid = pid_t(CommandLine.arguments[1])!
for _ in 1...15 {
  NSRunningApplication(processIdentifier: pid)?.activate(options: [.activateAllWindows])
  AXUIElementSetAttributeValue(AXUIElementCreateApplication(pid), kAXFrontmostAttribute as CFString, kCFBooleanTrue)
  RunLoop.current.run(until: Date().addingTimeInterval(0.2))
  if NSWorkspace.shared.frontmostApplication?.processIdentifier == pid { exit(0) }
}
exit(1)
