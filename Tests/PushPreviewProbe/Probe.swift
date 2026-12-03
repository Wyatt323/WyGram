import AppLockState
import CryptoKit
import Foundation
import MonotonicTime
import MtProtoKit
import TelegramCore
import UIKit
import UserNotifications
import WyGramSupport

@main
final class App: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        return true
    }
}

@objc(WyGramPushPreviewProbeSceneDelegate)
final class Scene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    var checks: [String] = []
    let settings = WyGramPushPreviewSettings(displayNames: true, displayPreviews: true)
    let account = WyGramPushBridgeAccount(recordId: 17, keyId: Data(repeating: 1, count: 8), key: Data((0 ..< 256).map(UInt8.init)))

    func check(_ condition: @autoclosure () -> Bool, _ label: String) {
        precondition(condition(), label)
        self.checks.append(label)
    }

    func packet(_ payload: [String: Any]) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: payload, options: .sortedKeys)
        var length = Int32(data.count).littleEndian
        var plain = withUnsafeBytes(of: &length) { Data($0) } + data
        plain.append(Data(repeating: 99, count: 16 - plain.count % 16 + 16))
        func hash(_ value: Data) -> Data { return Data(SHA256.hash(data: value)) }
        let key = self.account.key
        let messageKey = hash(key.subdata(in: 96 ..< 128) + plain).subdata(in: 8 ..< 24)
        let a = hash(messageKey + key.subdata(in: 8 ..< 44))
        let b = hash(key.subdata(in: 48 ..< 84) + messageKey)
        let aesKey = a.subdata(in: 0 ..< 8) + b.subdata(in: 8 ..< 24) + a.subdata(in: 24 ..< 32)
        let iv = b.subdata(in: 0 ..< 8) + a.subdata(in: 8 ..< 24) + b.subdata(in: 24 ..< 32)
        let encrypted = MTAesEncrypt(plain, aesKey, iv)!
        return (self.account.keyId + messageKey + encrypted).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    func request(_ payload: [String: Any], visible: Bool = true) throws -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        let aps: [String: Any] = visible ? ["alert": ["body": "Encrypted notification"], "mutable-content": 1] : ["content-available": 1]
        content.userInfo = ["p": try self.packet(payload), "aps": aps]
        content.sound = .default
        return content
    }

    func exercise() throws {
        let payload: [String: Any] = ["aps": ["alert": ["title": "Test sender", "subtitle": "Test group", "body": "PREVIEW_REGRESSION"], "sound": "default", "thread-id": "chat-7"], "from_id": "123456", "msg_id": "7"]
        let incoming = try self.request(payload)
        let start = CFAbsoluteTimeGetCurrent()
        let result = wygramNotificationFromBridge(incoming, accounts: [self.account], previewSettings: self.settings, lockState: LockState())!
        let elapsed = CFAbsoluteTimeGetCurrent() - start
        self.check(result.title == "Test sender" && result.subtitle == "Test group", "Enabled preview displays authenticated sender and group")
        self.check(result.body == "PREVIEW_REGRESSION", "Enabled preview displays the decrypted message body")
        self.check(result.threadIdentifier == "chat-7", "Authenticated thread grouping is preserved")
        self.check(result.sound != nil, "Normal message retains notification sound")
        self.check(elapsed < 1.0, "Payload preview completes without a network request")
        self.check(result.userInfo["accountId"] as? String == "17" && result.userInfo["from_id"] as? String == "123456", "Routing selects the authenticated account and peer")
        self.check(result.userInfo["p"] as? String == incoming.userInfo["p"] as? String, "Original encrypted packet is preserved")
        let userInfoData = try JSONSerialization.data(withJSONObject: result.userInfo)
        self.check(!String(decoding: userInfoData, as: UTF8.self).contains("PREVIEW_REGRESSION"), "Plaintext is excluded from routing metadata")

        let hideNames = wygramNotificationFromBridge(incoming, accounts: [self.account], previewSettings: WyGramPushPreviewSettings(displayNames: false, displayPreviews: true), lockState: LockState())!
        self.check(hideNames.title == "WyGram" && hideNames.subtitle.isEmpty && hideNames.body == "PREVIEW_REGRESSION", "Sender privacy and body previews are independent")
        let hideBody = wygramNotificationFromBridge(incoming, accounts: [self.account], previewSettings: WyGramPushPreviewSettings(displayNames: true, displayPreviews: false), lockState: LockState())!
        self.check(hideBody.title == "Test sender" && !hideBody.body.contains("PREVIEW_REGRESSION"), "Disabled body preview keeps the chosen sender visibility")

        var boot: Int32 = 0
        let uptime = getDeviceUptimeSeconds(&boot)
        let timestamp = MonotonicTimestamp(bootTimestamp: boot, uptime: uptime)
        let lockStates: [(String, LockState?)] = [
            ("missing", nil),
            ("manual", LockState(isManuallyLocked: true)),
            ("expired", LockState(autolockTimeout: 0, applicationActivityTimestamp: timestamp)),
            ("different-boot", LockState(autolockTimeout: 60, applicationActivityTimestamp: MonotonicTimestamp(bootTimestamp: boot - 1, uptime: uptime))),
            ("missing-timestamp", LockState(autolockTimeout: 60)),
        ]
        for (name, state) in lockStates {
            let hidden = wygramNotificationFromBridge(incoming, accounts: [self.account], previewSettings: self.settings, lockState: state)!
            self.check(hidden.title == "WyGram" && hidden.subtitle.isEmpty && !hidden.body.contains("PREVIEW_REGRESSION"), "Lock state \(name) hides sender and body")
        }
        let beforeDeadline = wygramNotificationFromBridge(incoming, accounts: [self.account], previewSettings: self.settings, lockState: LockState(autolockTimeout: 300, applicationActivityTimestamp: timestamp))!
        self.check(beforeDeadline.body == "PREVIEW_REGRESSION", "Autolock uses the native monotonic deadline")
        let legacy = wygramNotificationFromBridge(incoming, accounts: [self.account], lockState: LockState())!
        self.check(legacy.title == "WyGram" && !legacy.body.contains("PREVIEW_REGRESSION"), "Old bridge records await explicit preview configuration")
        let silent = wygramNotificationFromBridge(try self.request(payload, visible: false), accounts: [self.account], previewSettings: self.settings, lockState: LockState())!
        self.check(silent.title.isEmpty && silent.subtitle.isEmpty && silent.body.isEmpty && silent.sound == nil, "Silent outer pushes remain silent")
        var mutedPayload = payload
        mutedPayload["silent"] = "1"
        let muted = wygramNotificationFromBridge(try self.request(mutedPayload), accounts: [self.account], previewSettings: self.settings, lockState: LockState())!
        self.check(muted.body == "PREVIEW_REGRESSION" && muted.sound == nil, "Silent message flag suppresses sound while preserving preview")
        for service in ["MESSAGE_DELETED", "READ_HISTORY", "MESSAGE_MUTED", "SESSION_REVOKE", "READ_REACTION"] {
            let control = wygramNotificationFromBridge(try self.request(["loc-key": service]), accounts: [self.account], previewSettings: self.settings, lockState: LockState())!
            self.check(control.title.isEmpty && control.body.isEmpty && control.sound == nil, "Service update \(service) remains silent")
        }
        let wrongAccount = WyGramPushBridgeAccount(recordId: 18, keyId: Data(repeating: 2, count: 8), key: self.account.key)
        self.check(wygramNotificationFromBridge(incoming, accounts: [wrongAccount], previewSettings: self.settings, lockState: LockState()) == nil, "Unrelated notification key cannot decrypt content")
        let corrupted = incoming.mutableCopy() as! UNMutableNotificationContent
        let encoded = try self.packet(payload)
        var bytes = Data(base64Encoded: encoded.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/") + String(repeating: "=", count: (4 - encoded.count % 4) % 4))!
        bytes[bytes.count - 1] ^= 1
        corrupted.userInfo["p"] = bytes.base64EncodedString()
        self.check(wygramNotificationFromBridge(corrupted, accounts: [self.account], previewSettings: self.settings, lockState: LockState()) == nil, "Modified ciphertext fails authentication")
        for count in [0, 8, 16, 24, 39, 41] {
            let malformed = UNMutableNotificationContent()
            malformed.userInfo = ["p": Data(repeating: 0, count: count).base64EncodedString()]
            self.check(wygramNotificationFromBridge(malformed, accounts: [self.account]) == nil, "Malformed packet size \(count) is rejected")
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try WyGramPushBridge.write(self.account, directory: directory)
        try WyGramPushBridge.writePreviewSettings(self.settings, directory: directory)
        try WyGramPushBridge.writeLockState(JSONEncoder().encode(LockState()), directory: directory)
        self.check(WyGramPushBridge.previewSettings(directory: directory) == self.settings, "Preview choices survive protected storage")
        let savedLock = WyGramPushBridge.lockStateData(directory: directory).flatMap { try? JSONDecoder().decode(LockState.self, from: $0) }
        self.check(savedLock != nil && !isAppLocked(state: savedLock!), "Stored lock snapshot uses production lock decoder")
        self.check(WyGramPushBridge.accounts(directory: directory).count == 1, "Preview metadata is excluded from account key enumeration")
        WyGramPushStatus.received(directory: directory, value: "delivered")
        self.check(WyGramPushStatus.lastProcessing(directory: directory) == nil, "Old receipt records have no invented processing duration")
        let receivedAt = Date(timeIntervalSince1970: 1796200000)
        WyGramPushStatus.received(directory: directory, value: "delivered", at: receivedAt)
        WyGramPushStatus.completed(directory: directory, receivedAt: receivedAt, duration: 0.125, result: "native")
        self.check(WyGramPushStatus.lastReceived(directory: directory) == receivedAt, "Processing report keeps the actual receipt time")
        self.check(WyGramPushStatus.lastProcessing(directory: directory)?.duration == 0.125, "Processing duration survives the shared status file")
        self.check(WyGramPushStatus.lastProcessing(directory: directory)?.result == "native", "Processing route is available to notification diagnostics")
        WyGramPushStatus.completed(directory: directory, receivedAt: receivedAt, duration: .nan, result: "native")
        self.check(WyGramPushStatus.lastProcessing(directory: directory)?.duration == 0.125, "Invalid timing cannot replace a valid receipt record")
        WyGramPushStatus.received(directory: directory, value: "delivered", at: receivedAt.addingTimeInterval(1))
        WyGramPushStatus.completed(directory: directory, receivedAt: receivedAt, duration: 1, result: "deadline")
        self.check(WyGramPushStatus.lastProcessing(directory: directory) == nil, "An older completion keeps the newer receipt diagnostics")
        try self.exerciseDelivery()
    }

    func exerciseDelivery() throws {
        self.check(WyGramNotificationDelivery.processingTimeLimit == 8.0, "Whole-request deadline starts with the existing eight-second budget")
        let fallback = UNMutableNotificationContent()
        fallback.title = "WyGram"
        fallback.body = "PRIVACY_SAFE_FALLBACK"
        let completed = DispatchSemaphore(value: 0)
        let workerStarted = DispatchSemaphore(value: 0)
        let releaseWorker = DispatchSemaphore(value: 0)
        let workerFinished = DispatchSemaphore(value: 0)
        let resultLock = NSLock()
        var reasons: [WyGramNotificationDelivery.Reason] = []
        var bodies: [String] = []
        var duration: TimeInterval = 0
        let delivery = WyGramNotificationDelivery(fallback: fallback, timeout: 0.15) { content, reason, seconds in
            resultLock.lock()
            reasons.append(reason)
            bodies.append(content.body)
            duration = seconds
            resultLock.unlock()
            completed.signal()
        }
        let snapshot = UNMutableNotificationContent()
        snapshot.body = "LOCKED_MESSAGE_SNAPSHOT"
        delivery.updateFallback(snapshot)
        snapshot.body = "MUTATED_LATER"
        DispatchQueue(label: "wygram.notification.blocked-worker").async {
            workerStarted.signal()
            releaseWorker.wait()
            delivery.finish(content: fallback, reason: .native)
            workerFinished.signal()
        }
        self.check(workerStarted.wait(timeout: .now() + 1) == .success, "Simulated database work starts before network budget setup")
        let didComplete = completed.wait(timeout: .now() + 1) == .success
        releaseWorker.signal()
        self.check(didComplete, "Independent delivery deadline fires while the native worker is blocked")
        self.check(workerFinished.wait(timeout: .now() + 1) == .success, "Blocked native worker can resume after deadline delivery")
        resultLock.lock()
        let recordedReasons = reasons
        let recordedBodies = bodies
        let recordedDuration = duration
        resultLock.unlock()
        self.check(recordedReasons == [.deadline], "Late native completion cannot deliver a second notification")
        self.check(recordedBodies == ["LOCKED_MESSAGE_SNAPSHOT"], "Deadline uses an immutable snapshot with current privacy settings")
        self.check(recordedDuration >= 0.1 && recordedDuration < 1.0, "Independent timer measures processing without the blocked queue")
        self.check(!delivery.isPending, "Finished delivery leaves no pending completion")
        delivery.updateFallback(fallback)
        delivery.finish(reason: .systemExpiry)
        self.check(completed.wait(timeout: .now() + 0.05) == .timedOut, "System expiry and later updates cannot repeat completion")

        let group = DispatchGroup()
        let raceLock = NSLock()
        var raceCompletions = 0
        for _ in 0 ..< 64 {
            let gate = WyGramNotificationDelivery(fallback: fallback, timeout: 1) { _, _, _ in
                raceLock.lock()
                raceCompletions += 1
                raceLock.unlock()
            }
            for reason in [WyGramNotificationDelivery.Reason.native, .deadline, .systemExpiry] {
                group.enter()
                DispatchQueue.global().async {
                    gate.finish(reason: reason)
                    group.leave()
                }
            }
        }
        self.check(group.wait(timeout: .now() + 2) == .success, "Concurrent native, deadline and expiry completions finish")
        raceLock.lock()
        let count = raceCompletions
        raceLock.unlock()
        self.check(count == 64, "All sixty-four completion races invoke their handler exactly once")

        var independent: [String] = []
        let first = WyGramNotificationDelivery(fallback: fallback, timeout: 1) { _, _, _ in independent.append("first") }
        let second = WyGramNotificationDelivery(fallback: fallback, timeout: 1) { _, _, _ in independent.append("second") }
        first.finish(reason: .replaced)
        self.check(second.isPending, "Finishing an older request preserves a newer request")
        second.finish(reason: .bridge)
        self.check(independent == ["first", "second"], "Consecutive requests keep independent callbacks")
    }

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        let controller = UIViewController()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        self.window = window
        do {
            try self.exercise()
            let textView = UITextView(frame: window.bounds.insetBy(dx: 20, dy: 70))
            textView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            textView.isEditable = false
            textView.font = .systemFont(ofSize: 16)
            textView.text = "Passed \(self.checks.count) notification preview checks\n\n" + self.checks.joined(separator: "\n")
            controller.view.addSubview(textView)
            let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let report: [String: Any] = ["passed": true, "checks": self.checks, "scope": "Production bridge decryptor, native lock evaluation and whole-request completion timer with synthetic authenticated MTProto packets, blocked worker and sixty-four concurrent completion races. No real account or APNs transport."]
            try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]).write(to: documents.appendingPathComponent("results.json"), options: .atomic)
        } catch {
            fatalError("Notification preview regression failed: \(error)")
        }
    }
}
