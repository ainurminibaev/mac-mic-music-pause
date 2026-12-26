// Pauses the current media player while any app records from the
// microphone, and resumes it afterwards. Only what this service paused is resumed.
// It reads which process uses audio input; it never opens the microphone itself.
// A menu bar app without a Dock icon. Apps to ignore:
//   defaults write io.github.ainurminibaev.mac-mic-music-pause IgnoredApps -array com.example.app
//   --list   print processes using audio and exit
import AppKit
import CoreAudio
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)

// Numeric selectors: older Command Line Tools SDKs lack the macOS 14 names.
func fourcc(_ s: String) -> UInt32 { s.utf8.reduce(0) { $0 << 8 | UInt32($1) } }
let processList = fourcc("prs#"), processPID = fourcc("ppid"), processBundle = fourcc("pbid")
let processInput = fourcc("piri"), processOutput = fourcc("piro")
let system = AudioObjectID(kAudioObjectSystemObject)

func address(_ selector: UInt32) -> AudioObjectPropertyAddress {
  AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: 0)
}
func number(_ object: AudioObjectID, _ selector: UInt32) -> UInt32 {
  var a = address(selector), value: UInt32 = 0, size = UInt32(4)
  return AudioObjectGetPropertyData(object, &a, 0, nil, &size, &value) == noErr ? value : 0
}
func bundle(_ object: AudioObjectID) -> String {
  var a = address(processBundle), value: Unmanaged<CFString>?
  var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
  guard AudioObjectGetPropertyData(object, &a, 0, nil, &size, &value) == noErr else { return "" }
  return (value?.takeRetainedValue() as String?) ?? ""
}
func processes() -> [AudioObjectID] {
  var a = address(processList), size: UInt32 = 0
  guard AudioObjectGetPropertyDataSize(system, &a, 0, nil, &size) == noErr, size > 0 else { return [] }
  var ids = [AudioObjectID](repeating: 0, count: Int(size) / 4)
  guard AudioObjectGetPropertyData(system, &a, 0, nil, &size, &ids) == noErr else { return [] }
  return Array(ids.prefix(Int(size) / 4))
}

if CommandLine.arguments.contains("--list") {
  for p in processes() {
    print(number(p, processPID), bundle(p), "in=\(number(p, processInput))", "out=\(number(p, processOutput))")
  }
  exit(0)
}
// The system's own "Hey Siri" listening is not a recording.
let ignoredApps = ["com.apple.CoreSpeech", "com.apple.corespeechd"]
  + (UserDefaults.standard.stringArray(forKey: "IgnoredApps") ?? [])
let russian = Locale.preferredLanguages.first?.hasPrefix("ru") ?? false
func text(_ en: String, _ ru: String) -> String { russian ? ru : en }
// Opened by hand while the login item already runs: keep the first copy.
let me = NSRunningApplication.current
if let id = Bundle.main.bundleIdentifier,
   NSRunningApplication.runningApplications(withBundleIdentifier: id).contains(where: { $0 != me }) { exit(0) }

let tool = ["/opt/homebrew/bin/media-control", "/usr/local/bin/media-control"]
  .first { FileManager.default.isExecutableFile(atPath: $0) } ?? "/opt/homebrew/bin/media-control"
@discardableResult func media(_ command: String) -> Data {
  let task = Process(), pipe = Pipe()
  task.executableURL = URL(fileURLWithPath: tool)
  task.arguments = [command]
  task.standardOutput = pipe
  do { try task.run() } catch { print("media-control failed: \(error.localizedDescription)"); return Data() }
  let timeout = DispatchWorkItem { task.terminate() }
  DispatchQueue.global().asyncAfter(deadline: .now() + 5, execute: timeout)
  let data = pipe.fileHandleForReading.readDataToEndOfFile()
  task.waitUntilExit()
  timeout.cancel()
  return data
}
func player() -> (app: String, playing: Bool)? {
  guard let info = (try? JSONSerialization.jsonObject(with: media("get"))) as? [String: Any],
        let app = info["bundleIdentifier"] as? String else { return nil }
  return (app, info["playing"] as? Bool ?? false)
}

let queue = DispatchQueue(label: "mac-mic-music-pause")
var recording = false { didSet { let now = recording; DispatchQueue.main.async { show(recording: now) } } }
var paused: String?, pendingStop: DispatchWorkItem?
var watched = Set<AudioObjectID>()

func recorder() -> String? {
  for p in processes() where number(p, processInput) != 0 {
    let id = bundle(p)
    if !ignoredApps.contains(where: { id == $0 || id.hasPrefix($0 + ".") }) {
      return id.isEmpty ? "pid \(number(p, processPID))" : id
    }
  }
  return nil
}
func check() {
  let current = processes()
  watched.formIntersection(current)
  for p in current where watched.insert(p).inserted {
    var a = address(processInput)
    AudioObjectAddPropertyListenerBlock(p, &a, queue) { _, _ in check() }
  }
  if let source = recorder() {
    pendingStop?.cancel(); pendingStop = nil
    guard !recording else { return }
    recording = true
    if let now = player(), now.playing {
      media("pause")
      paused = now.app
      print("\(source) uses the microphone: paused \(now.app)")
    } else { print("\(source) uses the microphone: nothing playing") }
  } else if recording, pendingStop == nil {
    // A short wait, so that a device switch does not blip the music.
    let stop = DispatchWorkItem {
      pendingStop = nil
      guard recorder() == nil else { return }
      recording = false
      defer { paused = nil }
      guard let app = paused else { print("recording ended"); return }
      if let now = player(), now.app == app, !now.playing {
        media("play")
        print("recording ended: resumed \(app)")
      } else { print("recording ended: player changed, left alone") }
    }
    pendingStop = stop
    queue.asyncAfter(deadline: .now() + 0.5, execute: stop)
  }
}

final class Menu: NSObject {
  @objc func quit() { NSApp.terminate(nil) }
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let target = Menu()
// A new item goes to the far left, where a full menu bar hides it. On the first
// launch ask for a place near the clock; later the user's own placement is kept.
let positionKey = "NSStatusItem Preferred Position main"
if UserDefaults.standard.object(forKey: positionKey) == nil {
  UserDefaults.standard.set(300, forKey: positionKey)
}
let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
item.autosaveName = "main"
let state = NSMenuItem(title: "", action: nil, keyEquivalent: "")
func show(recording: Bool) {
  let name = recording ? "pause.circle.fill" : "music.note"
  let image = NSImage(systemSymbolName: name, accessibilityDescription: "Mic Music Pause")
  image?.isTemplate = true
  item.button?.image = image
  if image == nil { item.button?.title = recording ? "Ⅱ" : "♪" }
  state.title = recording
    ? text("Microphone in use — music paused", "Микрофон включён — музыка на паузе")
    : text("Mic Music Pause: waiting for the microphone", "Mic Music Pause: жду включения микрофона")
}
let menu = NSMenu()
menu.addItem(state)
menu.addItem(.separator())
let quit = NSMenuItem(title: text("Quit Mic Music Pause", "Завершить Mic Music Pause"), action: #selector(Menu.quit), keyEquivalent: "q")
quit.target = target
menu.addItem(quit)
item.menu = menu
show(recording: false)
queue.async {
  var a = address(processList)
  AudioObjectAddPropertyListenerBlock(system, &a, queue) { _, _ in check() }
  check()
}
// Safety net for a missed notification.
let timer = DispatchSource.makeTimerSource(queue: queue)
timer.schedule(deadline: .now() + 2, repeating: 2, leeway: .milliseconds(500))
timer.setEventHandler { check() }
timer.resume()
print("started, ignoring: \(ignoredApps.joined(separator: ", "))")
app.run()
