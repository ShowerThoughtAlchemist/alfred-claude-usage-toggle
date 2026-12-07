// Claude Usage Toggle: show or hide the panel of Usage Monitor for Claude AI
// (https://github.com/gaborvidovics76/ClaudeUsageMonitor).
//
// That app has no hotkey or URL scheme, and its menu bar icon ignores Accessibility "press", so this
// sends a real click to the icon and puts the pointer back where it was.
//
//   cutool            toggle the panel
//   cutool refresh    look up the icon position again, save it, then toggle
//
// Setting remember_position=1 (the default): click the saved position straight away, then check the
// real position after the click. If the icon moved, close anything the stray click opened (Esc),
// click the right spot and save the new position. Off: look the position up every time.
//
// Anything printed to stdout is shown by Alfred as a notification.
// Debug timings: CU_LOG=1 (written to stderr).
import Darwin
import ApplicationServices

let appBundleID = "hu.dinorr.claudeusagemonitor"
let appProcess = "ClaudeUsageMonitor"
let appStoreURL = "macappstore://apps.apple.com/app/id6820559262"

let t0 = mach_absolute_time()
var tb = mach_timebase_info()
mach_timebase_info(&tb)
func ms() -> Double { Double((mach_absolute_time() - t0) * UInt64(tb.numer) / UInt64(tb.denom)) / 1e6 }
let log = getenv("CU_LOG") != nil
func note(_ s: String) { if log { fputs("\(Double(Int(ms() * 100)) / 100)ms " + s + "\n", stderr) } }
func env(_ k: String) -> String? { getenv(k).map { String(cString: $0) } }
func say(_ s: String) { print(s) }

let refresh = CommandLine.arguments.dropFirst().joined().lowercased().filter { $0 != " " }.hasPrefix("r")
let remember = (env("remember_position") ?? "1") == "1"
let dir = env("alfred_workflow_data") ?? "/tmp/claude-usage-toggle"
let cacheFile = dir + "/icon-position"

// Run a program and wait for it. Returns its exit status.
@discardableResult
func run(_ argv: [String]) -> Int32 {
    var child: pid_t = 0
    var args: [UnsafeMutablePointer<CChar>?] = []
    for a in argv { args.append(strdup(a)) }
    args.append(nil)
    guard posix_spawn(&child, argv[0], nil, nil, args, environ) == 0 else { return -1 }
    var status: Int32 = 0
    waitpid(child, &status, 0)
    return (status >> 8) & 0xff
}

func findPid(_ name: String) -> pid_t? {
    let n = proc_listallpids(nil, 0)
    var pids = [pid_t](repeating: 0, count: Int(n) + 64)
    let got = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
    var buf = [CChar](repeating: 0, count: 256)
    for p in pids.prefix(Int(got)) where p > 0 {
        if proc_name(p, &buf, 256) > 0, String(cString: buf) == name { return p }
    }
    return nil
}

func readCache() -> CGPoint? {
    guard let f = fopen(cacheFile, "r") else { return nil }
    defer { fclose(f) }
    var buf = [CChar](repeating: 0, count: 64)
    guard fgets(&buf, 64, f) != nil else { return nil }
    let parts = String(cString: buf).split(whereSeparator: { $0 == " " || $0 == "\n" })
    guard parts.count == 2, let x = Double(parts[0]), let y = Double(parts[1]) else { return nil }
    return CGPoint(x: x, y: y)
}

func writeCache(_ c: CGPoint) {
    mkdir(dir, 0o755)
    guard let f = fopen(cacheFile, "w") else { return }
    fputs("\(c.x) \(c.y)\n", f)
    fclose(f)
}

func iconCentre(_ pid: pid_t) -> CGPoint? {
    let app = AXUIElementCreateApplication(pid)
    var extras: CFTypeRef?, kids: CFTypeRef?, p: CFTypeRef?, s: CFTypeRef?
    guard AXUIElementCopyAttributeValue(app, "AXExtrasMenuBar" as CFString, &extras) == .success,
          AXUIElementCopyAttributeValue(extras as! AXUIElement, kAXChildrenAttribute as CFString, &kids) == .success,
          let item = (kids as? [AXUIElement])?.first,
          AXUIElementCopyAttributeValue(item, kAXPositionAttribute as CFString, &p) == .success,
          AXUIElementCopyAttributeValue(item, kAXSizeAttribute as CFString, &s) == .success
    else { return nil }
    var pt = CGPoint.zero, sz = CGSize.zero
    AXValueGetValue(p as! AXValue, .cgPoint, &pt)
    AXValueGetValue(s as! AXValue, .cgSize, &sz)
    return CGPoint(x: pt.x + sz.width / 2, y: pt.y + sz.height / 2)
}

func click(_ c: CGPoint) {
    CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: c, mouseButton: .left)?.post(tap: .cghidEventTap)
    CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: c, mouseButton: .left)?.post(tap: .cghidEventTap)
}

func escape() {
    CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: true)?.post(tap: .cghidEventTap)
    CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: false)?.post(tap: .cghidEventTap)
}

// Not running: open it (its panel shows on launch). Not installed: open its App Store page.
guard let pid = findPid(appProcess) else {
    if run(["/usr/bin/open", "-b", appBundleID]) != 0 {
        say("Usage Monitor for Claude AI isn't installed. Opening its App Store page.")
        run(["/usr/bin/open", appStoreURL])
    }
    exit(0)
}

guard AXIsProcessTrusted() else {
    say("Alfred needs Accessibility access: System Settings › Privacy & Security › Accessibility › turn on Alfred.")
    exit(1)
}

let notFound = "Can't find the Usage Monitor icon in the menu bar. If you've hidden menu bar icons (e.g. with Bartender or Ice), let it show, then try again."

// Fast path: saved position, click first, check after.
if remember && !refresh, let saved = readCache() {
    let old = CGEvent(source: nil)?.location ?? saved
    click(saved)
    CGWarpMouseCursorPosition(old)
    note("clicked saved position \(saved)")
    guard let real = iconCentre(pid) else { say(notFound); exit(1) }
    if abs(real.x - saved.x) > 2 || abs(real.y - saved.y) > 2 {
        escape() // close anything the stray click opened
        usleep(20000)
        click(real)
        CGWarpMouseCursorPosition(old)
        writeCache(real)
        note("icon had moved to \(real): clicked again and saved")
    }
    exit(0)
}

// Look-up path: find the icon and read the pointer position at the same time.
var old = CGPoint.zero
var cursorThread = pthread_t(bitPattern: 0)
pthread_create(&cursorThread, nil, { _ in
    old = CGEvent(source: nil)?.location ?? .zero
    return nil
}, nil)
guard let c = iconCentre(pid) else { say(notFound); exit(1) }
pthread_join(cursorThread!, nil)
click(c)
CGWarpMouseCursorPosition(old)
note("clicked \(c)")
if remember || refresh { writeCache(c) }
