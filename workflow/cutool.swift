// Claude Usage Toggle: show or hide the panel of Usage Monitor for Claude AI
// (https://github.com/gaborvidovics76/ClaudeUsageMonitor).
//
// Two ways, picked automatically for the running copy of the app:
// - It registers the claudeusagemonitor:// URL scheme (newer versions): open claudeusagemonitor://toggle in the
//   background. No click, no pointer movement, no Accessibility access needed. Following the display in use
//   is the app's own setting ("Open on the display you're using").
// - It doesn't (Mac App Store 2.9.x): its menu bar icon ignores Accessibility "press", so send a real click to
//   the icon and put the pointer back where it was. Everything below about displays and the saved icon
//   position is for this way.
//
//   cutool            toggle the panel
//   cutool refresh    look up the icon position again, save it, then toggle
//
// The display in use is the one with the frontmost window (the pointer's display if there's none).
// - The click goes to the icon in that display's menu bar. With "Displays have separate Spaces" turned off
//   only the main display has a menu bar, so the click goes there instead.
// - follow_display=1 (the default): when the panel appears on another display, move it to this one,
//   keeping its distance from the nearest corner.
// - remember_position=1 (the default): click the saved icon position straight away, then check the real
//   position after the click. If the icon moved, close anything the stray click opened (Esc), click the
//   right spot and save the new position. Off: look the position up every time.
//
// Anything printed to stdout is shown by Alfred as a notification.
// Debug timings: CU_LOG=1 (written to stderr). CU_SPANS=1 or 0 overrides the separate Spaces check (for testing).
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
let follow = (env("follow_display") ?? "1") == "1"
let dir = env("alfred_workflow_data") ?? "/tmp/claude-usage-toggle"
let cacheFile = dir + "/icon-offset"   // the icon's distance from its display's right edge, and from the top

// MARK: - helpers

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

// Displays and windows, all in global top-left coordinates (the same ones Accessibility uses).
func displays() -> [CGRect] {
    var ids = [CGDirectDisplayID](repeating: 0, count: 16)
    var n: UInt32 = 0
    CGGetActiveDisplayList(16, &ids, &n)
    return (0..<Int(n)).map { CGDisplayBounds(ids[$0]) }
}

func display(of rect: CGRect, in all: [CGRect]) -> CGRect? {
    var best: CGRect?, area: CGFloat = 0
    for d in all {
        let i = d.intersection(rect)
        if !i.isNull, i.width * i.height > area { best = d; area = i.width * i.height }
    }
    return best
}

struct Snapshot {
    var front: CGRect?      // the frontmost normal window (not Alfred's)
    var panel: CGRect?      // the Usage Monitor panel, if it's on screen
}

func snapshot(_ pid: pid_t) -> Snapshot {
    var s = Snapshot()
    guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return s }
    for w in list {
        guard let layer = w[kCGWindowLayer as String] as? Int,
              let b = w[kCGWindowBounds as String] as? [String: Any],
              let r = CGRect(dictionaryRepresentation: b as CFDictionary) else { continue }
        let owner = w[kCGWindowOwnerPID as String] as? pid_t
        if layer == 0, s.front == nil, (w[kCGWindowOwnerName as String] as? String) != "Alfred", r.width > 50, r.height > 50 { s.front = r }
        if owner == pid, layer == 3, s.panel == nil { s.panel = r }
    }
    return s
}

// Does the running copy register our URL scheme? Look for CFBundleURLSchemes in its Info.plist
// (binary or XML plists both keep key names as plain text).
func supportsURLScheme(_ pid: pid_t) -> Bool {
    var buf = [CChar](repeating: 0, count: 4096)
    guard proc_pidpath(pid, &buf, 4096) > 0 else { return false }
    let exe = String(cString: buf)                      // …/X.app/Contents/MacOS/X
    guard let r = exe.range(of: "/Contents/MacOS/", options: .backwards) else { return false }
    let plist = String(exe[..<r.lowerBound]) + "/Contents/Info.plist"
    guard let f = fopen(plist, "r") else { return false }
    defer { fclose(f) }
    var data = [UInt8](repeating: 0, count: 65536)
    let n = fread(&data, 1, data.count, f)
    let needle = Array("CFBundleURLSchemes".utf8)
    guard n >= needle.count else { return false }
    for i in 0...(n - needle.count) where data[i] == needle[0] {
        if Array(data[i..<(i + needle.count)]) == needle { return true }
    }
    return false
}

// Open a URL without bringing the app forward (like open -g).
func openInBackground(_ s: String) -> Bool {
    guard let url = CFURLCreateWithBytes(nil, s, s.utf8.count, CFStringBuiltInEncodings.UTF8.rawValue, nil) else { return false }
    let items = [url] as CFArray                        // kept alive until LaunchServices has sent it
    var spec = LSLaunchURLSpec(appURL: nil, itemURLs: Unmanaged.passUnretained(items),
                               passThruParams: nil, launchFlags: [.dontSwitch], asyncRefCon: nil)
    let status = LSOpenFromURLSpec(&spec, nil)
    withExtendedLifetime(items) {}
    note("LSOpenFromURLSpec: \(status)")
    return status == noErr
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

func writeCache(_ offset: CGPoint) {
    mkdir(dir, 0o755)
    guard let f = fopen(cacheFile, "w") else { return }
    fputs("\(offset.x) \(offset.y)\n", f)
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

// Every display has its own menu bar with the same icons at the same distance from the right edge.
func offset(of icon: CGPoint, _ all: [CGRect]) -> CGPoint? {
    guard let d = all.first(where: { $0.contains(icon) }) else { return nil }
    return CGPoint(x: d.maxX - icon.x, y: icon.y - d.minY)
}

func point(for offset: CGPoint, on d: CGRect) -> CGPoint {
    CGPoint(x: d.maxX - offset.x, y: d.minY + min(offset.y, 12))   // 12 pt down is inside every menu bar
}

func click(_ c: CGPoint) {
    CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: c, mouseButton: .left)?.post(tap: .cghidEventTap)
    CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: c, mouseButton: .left)?.post(tap: .cghidEventTap)
}

func escape() {
    CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: true)?.post(tap: .cghidEventTap)
    CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: false)?.post(tap: .cghidEventTap)
}

// Move the panel to `target`, keeping its distance from the nearest corner of the display it's on.
func movePanel(_ pid: pid_t, from panel: CGRect, to target: CGRect, _ all: [CGRect]) {
    guard let current = display(of: panel, in: all), current != target else { return }
    let fromLeft = panel.minX - current.minX, fromRight = current.maxX - panel.maxX
    let fromTop = panel.minY - current.minY, fromBottom = current.maxY - panel.maxY
    var x = fromRight < fromLeft ? target.maxX - fromRight - panel.width : target.minX + fromLeft
    var y = fromTop < fromBottom ? target.minY + fromTop : target.maxY - fromBottom - panel.height
    x = min(max(x, target.minX), target.maxX - panel.width)
    y = min(max(y, target.minY), target.maxY - panel.height)

    let app = AXUIElementCreateApplication(pid)
    var windows: CFTypeRef?
    guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &windows) == .success,
          let list = windows as? [AXUIElement] else { return }
    for w in list {
        var p: CFTypeRef?
        var pt = CGPoint.zero
        guard AXUIElementCopyAttributeValue(w, kAXPositionAttribute as CFString, &p) == .success else { continue }
        AXValueGetValue(p as! AXValue, .cgPoint, &pt)
        if abs(pt.x - panel.minX) < 2 && abs(pt.y - panel.minY) < 2 {
            var to = CGPoint(x: x, y: y)
            if let v = AXValueCreate(.cgPoint, &to) { AXUIElementSetAttributeValue(w, kAXPositionAttribute as CFString, v) }
            note("moved panel to \(to)")
            return
        }
    }
}

// Wait (briefly) for the panel to appear after a click that should show it.
func waitForPanel(_ pid: pid_t) -> CGRect? {
    for _ in 0..<40 {
        if let p = snapshot(pid).panel { return p }
        usleep(5000)
    }
    return nil
}

// MARK: - main

// Not running: open it (its panel shows on launch). Not installed: open its App Store page.
guard let pid = findPid(appProcess) else {
    if run(["/usr/bin/open", "-b", appBundleID]) != 0 {
        say("Usage Monitor for Claude AI isn't installed. Opening its App Store page.")
        run(["/usr/bin/open", appStoreURL])
    }
    exit(0)
}

// URL scheme way: no click and no Accessibility needed.
if supportsURLScheme(pid) {
    if openInBackground("claudeusagemonitor://toggle") { exit(0) }
    note("URL open failed, falling back to the click")
}

// Checked only when something fails: the check itself takes 20-30 ms.
func fail() -> Never {
    if !AXIsProcessTrusted() {
        say("Alfred needs Accessibility access: System Settings › Privacy & Security › Accessibility › turn on Alfred.")
    } else {
        say("Can't find the Usage Monitor icon in the menu bar. If you've hidden menu bar icons (e.g. with Bartender or Ice), let it show, then try again.")
    }
    exit(1)
}

// The pointer position and the window snapshot don't depend on the icon lookup, so read them on a
// second thread while the main thread asks Accessibility where the icon is. Without following, the
// display in use is the pointer's.
var old = CGPoint.zero
var before = Snapshot()
var snapshotPid: pid_t = pid           // a global, so the thread's C function pointer captures nothing
var helper = pthread_t(bitPattern: 0)
pthread_create(&helper, nil, { _ in
    if follow { before = snapshot(snapshotPid) }   // the window list costs ~25 ms, so only when following
    old = CGEvent(source: nil)?.location ?? .zero
    return nil
}, nil)

let saved = (remember && !refresh) ? readCache() : nil
var lookedUp: CGPoint?
if saved == nil {
    guard let c = iconCentre(pid) else { pthread_join(helper!, nil); fail() }
    lookedUp = c
}
pthread_join(helper!, nil)

let all = displays()
let active = (follow ? before.front : nil).flatMap { display(of: $0, in: all) } ?? all.first(where: { $0.contains(old) }) ?? all[0]
guard let off = saved ?? lookedUp.flatMap({ offset(of: $0, all) }) else { fail() }

// The display whose menu bar gets the click. Normally every display has a menu bar, so it's the display in
// use. With "Displays have separate Spaces" off, one desktop spans all displays and only the main display
// (the one at 0,0) has a menu bar.
let spans = env("CU_SPANS").map { $0 == "1" }
    ?? CFPreferencesGetAppBooleanValue("spans-displays" as CFString, "com.apple.spaces" as CFString, nil)
let menuDisplay = spans ? (all.first(where: { $0.origin == .zero }) ?? all[0]) : active

let target = point(for: off, on: menuDisplay)
click(target)
CGWarpMouseCursorPosition(old)
note("clicked \(target) on display \(menuDisplay), display in use \(active), spans \(spans)")

if let s = saved {
    // Check the real position now that the click is done; correct it if the icon has moved.
    guard let real = iconCentre(pid), let realOff = offset(of: real, all) else { fail() }
    if abs(realOff.x - s.x) > 2 {
        escape()                       // close anything the stray click opened
        usleep(20000)
        click(point(for: realOff, on: menuDisplay))
        usleep(30000)                  // let the click land first, or the pointer can be left on the icon
        CGWarpMouseCursorPosition(old)
        writeCache(realOff)
        note("icon had moved: clicked again and saved")
    }
} else if remember || refresh {
    writeCache(off)
}

// Follow the display in use: only when this click showed the panel and it opened somewhere else.
if follow && before.panel == nil && all.count > 1, let panel = waitForPanel(pid) {
    movePanel(pid, from: panel, to: active, all)
}
