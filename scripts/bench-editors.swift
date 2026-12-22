// bench-editors.swift --- how fast editors open a file, and how much memory they use.
//
//   swiftc -O -o /tmp/bench-editors scripts/bench-editors.swift
//   /tmp/bench-editors [RUNS] [FILE]
//
// Run it at the top of the repository: FILE is emacs/kiai-kernel.el unless
// you name one.
// For each editor installed in /Applications (kiAI Emacs, GNU Emacs, Visual
// Studio Code), it opens FILE RUNS times (5 by default, after one run that is
// not counted), as the Dock opens an app, with a new, empty home folder each
// time: no settings and no extensions, as just after installing.  It measures
//
//   - the time from asking macOS to open the editor to its first window
//     (on any desktop: the editor is not brought to the front, so as not
//     to take the keyboard from whoever is using the Mac),
//   - the memory of the editor and every process it started, 10 seconds
//     after the window appeared: the sum of each one's footprint, as the
//     Memory column of Activity Monitor counts it,
//   - the size of the app on disk.
//
// It prints a line per run, then the median and the range of each.  The
// editor is quit after each run.  BENCH_ONLY="GNU Emacs" measures one editor;
// BENCH_CHECK=1 also says when the window came on the screen.
// BENCH_VSCODE_EXTENSION=DIR also measures Visual Studio Code with the one
// extension in DIR installed (such as the Claude Code extension, from
// ~/.vscode/extensions): an extension that starts with VS Code is then
// running when the memory is read.
//
// Copyright (C) 2026 Auralune
// This file is not part of GNU Emacs.  GPL 3 or later: see COPYING.

import AppKit
import CoreGraphics
import Foundation

struct Editor {
    let name: String
    let app: String
    let args: (_ home: String, _ file: String) -> [String]
}

var editors = [
    Editor(name: "kiAI Emacs", app: "/Applications/kiAI Emacs.app", args: { _, f in [f] }),
    Editor(name: "GNU Emacs", app: "/Applications/Emacs.app", args: { _, f in [f] }),
    Editor(name: "Visual Studio Code", app: "/Applications/Visual Studio Code.app",
           args: { h, f in ["--user-data-dir", h + "/vscode-data", "--extensions-dir", h + "/vscode-extensions",
                            "--skip-welcome", "--skip-release-notes", "--disable-workspace-trust", "--new-window", f] }),
]
if let ext = ProcessInfo.processInfo.environment["BENCH_VSCODE_EXTENSION"] {
    let name = URL(fileURLWithPath: ext).lastPathComponent
    let label = name.hasPrefix("anthropic.claude-code") ? "Claude Code" : name
    editors.append(Editor(name: "Visual Studio Code + \(label)", app: "/Applications/Visual Studio Code.app",
                          args: { h, f in
        // A new extensions folder that holds only this extension.
        try? FileManager.default.createDirectory(atPath: h + "/vscode-extensions", withIntermediateDirectories: true)
        try? FileManager.default.copyItem(atPath: ext, toPath: h + "/vscode-extensions/" + name)
        return ["--user-data-dir", h + "/vscode-data", "--extensions-dir", h + "/vscode-extensions",
                "--skip-welcome", "--skip-release-notes", "--disable-workspace-trust", "--new-window", f] }))
}

let argv = CommandLine.arguments
let runs = argv.count > 1 ? Int(argv[1]) ?? 5 : 5
let source = argv.count > 2 ? argv[2] : FileManager.default.currentDirectoryPath + "/emacs/kiai-kernel.el"
guard FileManager.default.fileExists(atPath: source) else {
    print("No file \(source): run this at the top of the repository, or name a FILE")
    exit(2)
}

func run(_ exe: String, _ args: [String]) -> String {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: exe)
    p.arguments = args
    let out = Pipe()
    p.standardOutput = out
    p.standardError = FileHandle.nullDevice
    try? p.run()
    let data = out.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return String(decoding: data, as: UTF8.self)
}

/// ROOT and every process under it.
func tree(_ root: pid_t) -> [pid_t] {
    var children: [pid_t: [pid_t]] = [:]
    for line in run("/bin/ps", ["-A", "-o", "pid=,ppid="]).split(separator: "\n") {
        let f = line.split(separator: " ").compactMap { Int32($0) }
        if f.count == 2 { children[f[1], default: []].append(f[0]) }
    }
    var all = [root], i = 0
    while i < all.count { all += children[all[i]] ?? []; i += 1 }
    return all
}

/// Whether one of PIDS shows a window of at least 300 by 200 points: on
/// the screen, or (ON-SCREEN false) on any desktop, even one not in view.
func hasWindow(_ pids: Set<pid_t>, onScreen: Bool = false) -> Bool {
    guard let list = CGWindowListCopyWindowInfo(onScreen ? [.optionOnScreenOnly, .excludeDesktopElements] : [.optionAll],
                                                kCGNullWindowID) as? [[String: Any]] else { return false }
    return list.contains { w in
        guard let owner = w[kCGWindowOwnerPID as String] as? Int32, pids.contains(owner),
              (w[kCGWindowLayer as String] as? Int) == 0,
              ((w[kCGWindowAlpha as String] as? Double) ?? 0) > 0,
              let b = w[kCGWindowBounds as String] as? [String: Double] else { return false }
        return (b["Width"] ?? 0) >= 300 && (b["Height"] ?? 0) >= 200
    }
}

/// The sum of the footprints of PIDS, in MB.
func footprint(_ pids: [pid_t]) -> Double {
    var total = 0.0
    for pid in pids {
        let out = run("/usr/bin/footprint", ["-f", "bytes", "-p", String(pid)])
        if let r = out.range(of: #"phys_footprint: (\d+) B"#, options: .regularExpression),
           let n = Double(out[r].split(separator: " ")[1]) { total += n }
    }
    return total / 1_048_576
}

func median(_ xs: [Double]) -> Double {
    let s = xs.sorted()
    return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
}

func once(_ e: Editor) -> (Double, Double)? {
    // A short path: VS Code puts a socket in it, and a socket's path is at
    // most 104 bytes.
    let home = "/tmp/kb-" + UUID().uuidString.prefix(8)
    try? FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true)
    let file = home + "/" + URL(fileURLWithPath: source).lastPathComponent
    try? FileManager.default.copyItem(atPath: source, toPath: file)
    // Opened as the Dock or the Finder opens an app (LaunchServices), but
    // left behind the app in front, so as not to take the keyboard from
    // whoever is using the Mac.
    let cfg = NSWorkspace.OpenConfiguration()
    cfg.arguments = e.args(home, file)
    cfg.environment = ["HOME": home]
    cfg.createsNewApplicationInstance = true
    cfg.activates = false
    let done = DispatchSemaphore(value: 0)
    var app: NSRunningApplication? = nil
    let t0 = Date()
    NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: e.app), configuration: cfg) { a, err in
        if let err = err { print("  could not open \(e.app): \(err.localizedDescription)") }
        app = a
        done.signal()
    }
    done.wait()
    guard let a = app else { return nil }
    let pid = a.processIdentifier
    var shown: Double? = nil, seen: Double? = nil
    let check = ProcessInfo.processInfo.environment["BENCH_CHECK"] != nil
    while Date().timeIntervalSince(t0) < 60 {
        let ps = Set(tree(pid))
        if shown == nil && hasWindow(ps) { shown = Date().timeIntervalSince(t0) }
        if check && seen == nil && hasWindow(ps, onScreen: true) { seen = Date().timeIntervalSince(t0) }
        if shown != nil && (!check || seen != nil || Date().timeIntervalSince(t0) > 5) { break }
        usleep(5_000)
    }
    if check {
        print(String(format: "  window on any desktop %.0f ms, on the screen %@", (shown ?? -1) * 1000,
                     seen.map { String(format: "%.0f ms", $0 * 1000) } ?? "never"))
    }
    var mb = 0.0
    if shown != nil {
        sleep(10)
        mb = footprint(tree(pid))
    }
    let pids = tree(pid)
    if homeOf(pid) != home { print("  the editor did not get the new home folder") }
    a.terminate()
    let t1 = Date()
    while !a.isTerminated && Date().timeIntervalSince(t1) < 10 { usleep(100_000) }
    for p in pids.reversed() where kill(p, 0) == 0 { kill(p, SIGKILL) }
    try? FileManager.default.removeItem(atPath: home)
    sleep(2)
    guard let s = shown else { print("  no window within 60 s"); return nil }
    return (s * 1000, mb)
}

/// The HOME that process PID runs with, as `ps -E' shows it.
func homeOf(_ pid: pid_t) -> String? {
    let out = run("/bin/ps", ["-E", "-ww", "-o", "command=", "-p", String(pid)])
    guard let r = out.range(of: #" HOME=[^ ]+"#, options: .regularExpression) else { return nil }
    return String(out[r].dropFirst(6))
}

print("Mac: \(run("/usr/sbin/sysctl", ["-n", "hw.model"]).trimmingCharacters(in: .whitespacesAndNewlines)), "
      + "\(ProcessInfo.processInfo.physicalMemory / 1_073_741_824) GB, macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
print("File: \(URL(fileURLWithPath: source).lastPathComponent), \(runs) runs after 1 not counted\n")
var rows: [String] = []
let only = ProcessInfo.processInfo.environment["BENCH_ONLY"]
for e in editors where only == nil || e.name == only {
    guard let b = Bundle(path: e.app) else { print("\(e.name): not installed\n"); continue }
    let version = b.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    let size = Double(run("/usr/bin/du", ["-sk", e.app]).split(separator: "\t").first.flatMap { Double($0) } ?? 0) / 1024
    print("\(e.name) \(version)")
    _ = once(e)
    var ms: [Double] = [], mem: [Double] = []
    for i in 1...runs {
        if let (t, m) = once(e) {
            ms.append(t); mem.append(m)
            print(String(format: "  run %d: first window %.0f ms, memory %.0f MB", i, t, m))
        }
    }
    if !ms.isEmpty {
        rows.append(String(format: "| %@ %@ | %.0f ms (%.0f–%.0f) | %.0f MB (%.0f–%.0f) | %.0f MB |", e.name, version,
                           median(ms), ms.min()!, ms.max()!, median(mem), mem.min()!, mem.max()!, size))
    }
    print("")
}
print("| Editor | First window: median (range) | Memory after 10 s: median (range) | App on disk |")
print("|---|---|---|---|")
rows.forEach { print($0) }
