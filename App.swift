import AppKit
import SwiftUI
import Foundation

func shellQuote(_ text: String) -> String {
    "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

func appleScriptQuote(_ text: String) -> String {
    "\"" + text.replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: "\"", with: "\\\"")
        .replacingOccurrences(of: "\n", with: "\\n")
        .replacingOccurrences(of: "\r", with: "\\r") + "\""
}

struct PatchStatus: Decodable {
    let patched: Bool
    let healthy: Bool
    let state: String
    let message: String
}

struct CommandResult {
    let code: Int32
    let output: String
}

func runCommand(_ executable: String, _ arguments: [String]) -> CommandResult {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = arguments
    let output = Pipe()
    process.standardOutput = output
    process.standardError = output
    do {
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return CommandResult(code: process.terminationStatus, output: String(decoding: data, as: UTF8.self))
    } catch {
        return CommandResult(code: -1, output: error.localizedDescription)
    }
}

final class PatcherModel: ObservableObject {
    @Published var status: PatchStatus?
    @Published var checking = false
    @Published var busy = false
    @Published var progress: Double = 0
    @Published var phase = ""
    @Published var notice = ""
    @Published var details = ""
    @Published var showingDetails = false
    private var refreshTimer: Timer?
    private var progressTimer: Timer?
    private var activeObserver: NSObjectProtocol?
    private var operationDirectory: URL?

    var script: String? { Bundle.main.path(forResource: "gemini-patcher", ofType: "sh") }
    var ready: Bool { status?.patched == true && status?.healthy == true }
    var statusTitle: String {
        if checking && status == nil { return "Проверяем статус…" }
        if ready { return "Пропатчено" }
        if status?.patched == true { return "Сервис недоступен" }
        return "Не пропатчено"
    }
    var statusMessage: String { status?.message ?? "Проверка настройки Gemini на этом Mac." }

    init() {
        activeObserver = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.refresh()
        }
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in self?.refresh() }
        refresh()
    }

    deinit {
        refreshTimer?.invalidate()
        progressTimer?.invalidate()
        if let activeObserver { NotificationCenter.default.removeObserver(activeObserver) }
    }

    func refresh() {
        guard !checking, !busy else { return }
        guard let script else {
            notice = "В приложении отсутствует файл патча. Переустановите Gemini Patcher."
            return
        }
        checking = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let result = runCommand("/bin/bash", [script, "status", "--json"])
            let parsed = try? JSONDecoder().decode(PatchStatus.self, from: Data(result.output.utf8))
            DispatchQueue.main.async {
                guard let self else { return }
                self.checking = false
                if let parsed, result.code == 0 {
                    self.status = parsed
                } else {
                    self.status = nil
                    self.notice = "Не удалось проверить патч. Откройте подробности."
                    self.details = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
        }
    }

    func patch(_ action: String = "apply") {
        guard !busy, let script else { return }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("GeminiPatcher-" + UUID().uuidString, isDirectory: true)
        let log = directory.appendingPathComponent("progress.log")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            guard FileManager.default.createFile(atPath: log.path, contents: Data(), attributes: [.posixPermissions: 0o600]) else {
                throw NSError(domain: "GeminiPatcher", code: 1, userInfo: [NSLocalizedDescriptionKey: "Не удалось создать журнал операции."])
            }
        } catch {
            notice = error.localizedDescription
            return
        }
        operationDirectory = directory
        busy = true
        notice = ""
        details = ""
        progress = 0
        phase = "Ожидаем разрешение macOS…"
        progressTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in self?.readProgress(log) }
        // Both values are shell-quoted, then the entire command is AppleScript-quoted.
        // The private temporary directory prevents another account replacing the log.
        let command = "/bin/bash " + shellQuote(script) + " " + shellQuote(action) + " > " + shellQuote(log.path) + " 2>&1"
        let authorization = "do shell script " + appleScriptQuote(command) + " with administrator privileges with prompt " + appleScriptQuote("Gemini Patcher обновит маршруты Gemini и Antigravity.")
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = runCommand("/usr/bin/osascript", ["-e", authorization])
            DispatchQueue.main.async {
                guard let self else { return }
                self.readProgress(log)
                self.progressTimer?.invalidate()
                self.progressTimer = nil
                self.busy = false
                if result.code == 0 {
                    self.progress = 1
                    self.phase = action == "undo" ? "Патч снят" : "Патч применён"
                    self.notice = action == "undo" ? "Настройки восстановлены." : "Готово. Если Gemini уже открыт, закройте и откройте его заново."
                } else if result.output.contains("(-128)") || result.output.contains("User canceled") || result.output.contains("User cancelled") {
                    self.phase = "Отменено"
                    self.notice = "Установка отменена. Настройки не изменялись."
                } else {
                    self.phase = "Не удалось завершить"
                    self.notice = "Проверьте подробности и попробуйте ещё раз."
                    self.details += (self.details.isEmpty ? "" : "\n") + result.output.trimmingCharacters(in: .whitespacesAndNewlines)
                    self.showingDetails = true
                }
                self.refresh()
                // The finished log remains in memory; no persistent credentials or helpers.
                try? FileManager.default.removeItem(at: directory)
                self.operationDirectory = nil
            }
        }
    }

    private func readProgress(_ log: URL) {
        guard let text = try? String(contentsOf: log, encoding: .utf8) else { return }
        details = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for line in text.split(separator: "\n") {
            let fields = line.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false)
            if fields.count == 3, fields[0] == "STEP", let value = Double(fields[1]) {
                progress = min(1, max(0, value / 100))
                phase = String(fields[2])
            }
        }
    }

    func openGemini() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.GeminiMacOS") else {
            notice = "Gemini не найден в папке приложений."
            return
        }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
}

struct PatcherView: View {
    @ObservedObject var model: PatcherModel
    private let subdued = Color.white.opacity(0.55)

    var body: some View {
        VStack(spacing: 17) {
            HStack(spacing: 15) {
                if let path = Bundle.main.path(forResource: "PatcherIcon", ofType: "png"), let image = NSImage(contentsOfFile: path) {
                    Image(nsImage: image).resizable().frame(width: 65, height: 65).accessibilityHidden(true)
                } else {
                    Image(systemName: "sparkles").font(.system(size: 42)).foregroundStyle(.blue).frame(width: 65, height: 65).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Gemini Patcher").font(.system(size: 25, weight: .semibold))
                    Text("Подключение Gemini на этом Mac").font(.system(size: 12)).foregroundStyle(subdued)
                }
                Spacer(minLength: 0)
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Circle().fill(model.checking && model.status == nil ? Color.gray : (model.ready ? Color.green : Color.red)).frame(width: 9, height: 9).accessibilityHidden(true)
                    Text(model.statusTitle).font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(model.checking && model.status == nil ? subdued : (model.ready ? Color.green : Color.red))
                    Spacer()
                    Button(action: model.refresh) {
                        Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(.plain).disabled(model.busy || model.checking)
                    .help("Проверить статус").accessibilityLabel("Проверить статус")
                }
                Text(model.statusMessage).font(.system(size: 12)).foregroundStyle(subdued).fixedSize(horizontal: false, vertical: true)
            }
            .padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 15))
            .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color.white.opacity(0.07), lineWidth: 1))

            VStack(spacing: 8) {
                if model.busy {
                    if model.progress == 0 { ProgressView().progressViewStyle(.linear) }
                    else { ProgressView(value: model.progress).tint(.blue) }
                    Text(model.phase).font(.system(size: 11)).foregroundStyle(subdued)
                } else if !model.notice.isEmpty {
                    Text(model.notice).font(.system(size: 12)).foregroundStyle(subdued).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Проверяется DNS-правило и служба обхода.\nДоступность ответов Google проверяйте в Gemini.")
                        .font(.system(size: 11)).foregroundStyle(subdued).multilineTextAlignment(.center)
                }
            }.frame(minHeight: 40)

            Button(action: { model.patch() }) {
                HStack(spacing: 7) {
                    Image(systemName: "sparkles")
                    Text(model.busy ? "Применяем…" : "Пропатчить").fontWeight(.semibold)
                }.frame(maxWidth: .infinity).frame(height: 39)
            }
            .buttonStyle(.plain).background(LinearGradient(colors: [Color(red: 0.23, green: 0.42, blue: 0.96), Color(red: 0.39, green: 0.33, blue: 0.87)], startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 11))
            .disabled(model.busy || model.checking).opacity(model.busy ? 0.65 : 1)
            .accessibilityLabel("Пропатчить Gemini")

            HStack {
                Button("Открыть Gemini", action: model.openGemini).buttonStyle(.plain)
                Spacer()
                if model.status?.patched == true {
                    Button("Снять патч") { model.patch("undo") }.buttonStyle(.plain).disabled(model.busy)
                }
            }.font(.system(size: 12)).foregroundStyle(subdued)

            if !model.details.isEmpty {
                DisclosureGroup("Подробности", isExpanded: $model.showingDetails) {
                    ScrollView {
                        Text(model.details).font(.system(size: 10, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(height: 75)
                }.font(.system(size: 11)).foregroundStyle(subdued)
            }

            Spacer(minLength: 0)
            Text("gemini-patcher apply").font(.system(size: 11, design: .monospaced)).foregroundStyle(subdued).textSelection(.enabled)
        }
        .padding(25).frame(width: 440).frame(minHeight: 455)
        .foregroundStyle(.white)
        .background(LinearGradient(colors: [Color(red: 0.055, green: 0.06, blue: 0.08), .black], startPoint: .topLeading, endPoint: .bottomTrailing))
        .preferredColorScheme(.dark)
    }
}

final class ApplicationDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow?
    var model: PatcherModel?
    func applicationDidFinishLaunching(_ notification: Notification) {
        let model = PatcherModel()
        self.model = model
        let content = NSHostingView(rootView: PatcherView(model: model))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 480), styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "Gemini Patcher"
        window.titlebarAppearsTransparent = true
        window.backgroundColor = .black
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = content
        window.center()
        window.makeKeyAndOrderFront(nil)
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        window?.makeKeyAndOrderFront(nil)
        model?.refresh()
        return true
    }
}

@main
struct GeminiPatcherMain {
    static func main() {
        if CommandLine.arguments.contains("--self-check") {
            assert(shellQuote("a'b") == "'a'\\''b'")
            assert(shellQuote("a\n$(x) `y`") == "'a\n$(x) `y`'")
            assert(appleScriptQuote("a\"b\\c\nd") == "\"a\\\"b\\\\c\\nd\"")
            let hostilePath = "a'b\n$HOME $(printf injected) `printf injected` \"quoted\"\\suffix"
            let shellRoundTrip = runCommand("/bin/sh", ["-c", "printf %s " + shellQuote(hostilePath)])
            assert(shellRoundTrip.code == 0 && shellRoundTrip.output == hostilePath)
            let appleRoundTrip = runCommand("/usr/bin/osascript", ["-e", "return " + appleScriptQuote(hostilePath)])
            assert(appleRoundTrip.code == 0 && appleRoundTrip.output == hostilePath + "\n")
            let sample = #"{"patched":true,"healthy":false,"state":"relay_down","message":"Проверка"}"#
            let state = try! JSONDecoder().decode(PatchStatus.self, from: Data(sample.utf8))
            assert(state.patched && !state.healthy && state.state == "relay_down")
            print("Gemini Patcher self-check: OK")
            return
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let mainMenu = NSMenu()
        let applicationItem = NSMenuItem()
        mainMenu.addItem(applicationItem)
        let applicationMenu = NSMenu(title: "Gemini Patcher")
        applicationMenu.addItem(withTitle: "О Gemini Patcher", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        applicationMenu.addItem(.separator())
        applicationMenu.addItem(withTitle: "Завершить Gemini Patcher", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        applicationItem.submenu = applicationMenu
        app.mainMenu = mainMenu
        let delegate = ApplicationDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
