// QA helper: dump or drive the app's accessibility tree.
// Usage: swift Scripts/qa-ax.swift dump [PID]         prints the AX tree of all windows
//        swift Scripts/qa-ax.swift press "TITLE"     presses the first button whose title/description matches
//        swift Scripts/qa-ax.swift pressrole ROLE N  presses the Nth element of ROLE
import AppKit
import ApplicationServices

let args = CommandLine.arguments
guard args.count >= 2 else { print("usage"); exit(1) }
let pid: pid_t = {
    if let p = NSRunningApplication.runningApplications(withBundleIdentifier: "com.notchreader.app").first { return p.processIdentifier }
    print("app not running"); exit(1)
}()
let app = AXUIElementCreateApplication(pid)

func attr(_ e: AXUIElement, _ name: String) -> Any? {
    var v: AnyObject?
    AXUIElementCopyAttributeValue(e, name as CFString, &v)
    return v
}
func str(_ e: AXUIElement, _ name: String) -> String { (attr(e, name) as? String) ?? "" }
func children(_ e: AXUIElement) -> [AXUIElement] { (attr(e, kAXChildrenAttribute) as? [AXUIElement]) ?? [] }
func pos(_ e: AXUIElement) -> String {
    guard let v = attr(e, kAXPositionAttribute), let s = attr(e, kAXSizeAttribute) else { return "" }
    var p = CGPoint.zero, sz = CGSize.zero
    AXValueGetValue(v as! AXValue, .cgPoint, &p); AXValueGetValue(s as! AXValue, .cgSize, &sz)
    return "@(\(Int(p.x)),\(Int(p.y)) \(Int(sz.width))x\(Int(sz.height)))"
}
var found: [(AXUIElement, String, String)] = []
func walk(_ e: AXUIElement, _ depth: Int) {
    let role = str(e, kAXRoleAttribute)
    let title = str(e, kAXTitleAttribute)
    let desc = str(e, kAXDescriptionAttribute)
    let value = (attr(e, kAXValueAttribute) as? String).map { String($0.prefix(60)).replacingOccurrences(of: "\n", with: "⏎") } ?? ""
    let sel = (attr(e, kAXSelectedAttribute) as? Bool) == true ? " SELECTED" : ""
    found.append((e, role, title + "|" + desc))
    if args[1] == "dump" {
        print(String(repeating: "  ", count: depth) + "\(role) '\(title)' d='\(desc)' v='\(value)'\(sel) \(pos(e))")
    }
    for c in children(e) { walk(c, depth + 1) }
}
let windows = (attr(app, kAXWindowsAttribute) as? [AXUIElement]) ?? []
print("windows: \(windows.count)")
for w in windows { walk(w, 0) }
if args[1] == "press", args.count >= 3 {
    let want = args[2].lowercased()
    if let hit = found.first(where: { ($0.1 == "AXButton" || $0.1 == "AXStaticText" || $0.1 == "AXRow" || $0.1 == "AXCell") && $0.2.lowercased().contains(want) }) {
        print("press \(hit.1) \(hit.2): \(AXUIElementPerformAction(hit.0, kAXPressAction as CFString).rawValue)")
    } else { print("no match for \(want)") }
}
if args[1] == "pressrole", args.count >= 4, let n = Int(args[3]) {
    let hits = found.filter { $0.1 == args[2] }
    if n < hits.count {
        print("press \(hits[n].1) \(hits[n].2): \(AXUIElementPerformAction(hits[n].0, kAXPressAction as CFString).rawValue)")
    } else { print("only \(hits.count) of \(args[2])") }
}
if args[1] == "settext", args.count >= 3 {
    if let hit = found.first(where: { $0.1 == "AXTextArea" }) {
        print("settext: \(AXUIElementSetAttributeValue(hit.0, kAXValueAttribute as CFString, args[2] as CFTypeRef).rawValue)")
    }
}
