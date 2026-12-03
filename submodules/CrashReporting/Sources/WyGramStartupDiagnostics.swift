// MARK: NAGRAM — startup checkpoints contain only fixed phase names and build information.
import Darwin
import Foundation

public final class WyGramStartupDiagnostics {
    public static let shared = WyGramStartupDiagnostics()

    public enum Phase: String, Codable {
        case entryPoint
        case appDelegate
        case crashReporting
        case updater
        case window
        case metal
        case passcode
        case storage
        case storageUnavailable
        case buildConfiguration
        case signature
        case databaseKey
        case accountManager
        case sharedContext
        case scene
        case ready
        case retryRequested

        var title: String {
            switch self {
            case .entryPoint: return "进入主程序"
            case .appDelegate: return "初始化应用"
            case .crashReporting: return "初始化系统诊断"
            case .updater: return "初始化在线更新"
            case .window: return "初始化窗口"
            case .metal: return "初始化图形引擎"
            case .passcode: return "初始化密码环境"
            case .storage: return "选择账号目录"
            case .storageUnavailable: return "账号目录不可用"
            case .buildConfiguration: return "读取构建配置"
            case .signature: return "读取签名信息"
            case .databaseKey: return "读取数据库密钥"
            case .accountManager: return "初始化账号管理"
            case .sharedContext: return "初始化账号服务"
            case .scene: return "连接应用窗口"
            case .ready: return "启动完成"
            case .retryRequested: return "已选择下次重试"
            }
        }
    }

    private struct State: Codable {
        let version: String
        let system: String
        var inProgress: Bool
        var phases: [Phase]
    }

    private let directory: URL
    private let version: String
    private let lock = NSLock()
    private var state: State?
    private var recording = false
    private var presentingRecovery = false

    public var isPresentingRecovery: Bool {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.presentingRecovery
    }

    init(directory: URL = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true).appendingPathComponent("Library/Caches/WyGramStartup", isDirectory: true), version: String = "\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"))") {
        self.directory = directory
        self.version = version
    }

    /// An interrupted launch can also result from the user or system ending the process.
    /// Show its checkpoints on the next foreground launch without opening account storage.
    public func begin() -> Bool {
        self.lock.lock()
        defer { self.lock.unlock() }
        if let data = try? Data(contentsOf: self.directory.appendingPathComponent("state.json")),
           data.count <= 64 * 1024,
           let previous = try? JSONDecoder().decode(State.self, from: data),
           previous.version == self.version, previous.inProgress {
            self.state = previous
            self.recording = false
            self.presentingRecovery = true
            return true
        }
        self.state = State(version: self.version, system: ProcessInfo.processInfo.operatingSystemVersionString, inProgress: true, phases: [.entryPoint])
        self.recording = true
        self.presentingRecovery = false
        self.save()
        return false
    }

    public func record(_ phase: Phase) {
        self.lock.lock()
        defer { self.lock.unlock() }
        guard self.recording, self.state?.phases.last != phase else { return }
        self.state?.phases.append(phase)
        self.save()
    }

    public func complete() {
        self.lock.lock()
        defer { self.lock.unlock() }
        guard self.recording else { return }
        self.state?.phases.append(.ready)
        self.state?.inProgress = false
        self.recording = false
        self.save()
    }

    public func retryNextLaunch() {
        self.lock.lock()
        defer { self.lock.unlock() }
        self.state?.inProgress = false
        self.state?.phases.append(.retryRequested)
        self.save()
    }

    public func report() -> String {
        self.lock.lock()
        defer { self.lock.unlock() }
        guard let state = self.state else { return "WyGram 启动记录暂不可用" }
        return (["WyGram \(state.version)", state.system, "上次启动最后记录的阶段", state.phases.last?.title ?? "暂不可用", "", "启动经过"] + state.phases.map(\.title)).joined(separator: "\n")
    }

    private func save() {
        guard let state = self.state else { return }
        do {
            try FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(state)
            #if os(iOS)
            try data.write(to: self.directory.appendingPathComponent("state.json"), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            #else
            try data.write(to: self.directory.appendingPathComponent("state.json"), options: .atomic)
            #endif
        } catch {
            // Diagnostics must not prevent startup when the cache is unavailable.
        }
    }
}

@_cdecl("wygram_startup_begin")
public func wygramStartupBegin() -> Int32 {
    return WyGramStartupDiagnostics.shared.begin() ? 1 : 0
}

@_cdecl("wygram_startup_copy_report")
public func wygramStartupCopyReport() -> UnsafeMutablePointer<CChar>? {
    return WyGramStartupDiagnostics.shared.report().withCString { strdup($0) }
}

@_cdecl("wygram_startup_retry_next_launch")
public func wygramStartupRetryNextLaunch() {
    WyGramStartupDiagnostics.shared.retryNextLaunch()
}
