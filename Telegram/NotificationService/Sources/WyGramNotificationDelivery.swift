import Foundation
import UserNotifications

// MARK: NAGRAM — this timer runs independently of database and network queues.
final class WyGramNotificationDelivery {
    enum Reason: String {
        case native
        case bridge
        case unavailable
        case deadline
        case systemExpiry = "system_expiry"
        case replaced
    }

    static let processingTimeLimit: TimeInterval = 8.0

    private let lock = NSLock()
    private let startedAt = ProcessInfo.processInfo.systemUptime
    private var fallback: UNNotificationContent
    private var handler: ((UNNotificationContent, Reason, TimeInterval) -> Void)?
    private var timeout: DispatchWorkItem?

    init(fallback: UNNotificationContent, timeout: TimeInterval = WyGramNotificationDelivery.processingTimeLimit, handler: @escaping (UNNotificationContent, Reason, TimeInterval) -> Void) {
        self.fallback = fallback.copy() as! UNNotificationContent
        self.handler = handler
        let work = DispatchWorkItem { [weak self] in
            self?.finish(reason: .deadline)
        }
        self.timeout = work
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + timeout, execute: work)
    }

    deinit {
        self.timeout?.cancel()
    }

    var isPending: Bool {
        self.lock.lock()
        defer { self.lock.unlock() }
        return self.handler != nil
    }

    func updateFallback(_ content: UNNotificationContent) {
        let snapshot = content.copy() as! UNNotificationContent
        self.lock.lock()
        if self.handler != nil {
            self.fallback = snapshot
        }
        self.lock.unlock()
    }

    func finish(content: UNNotificationContent? = nil, reason: Reason) {
        self.lock.lock()
        let handler = self.handler
        self.handler = nil
        let fallback = self.fallback
        let timeout = self.timeout
        self.timeout = nil
        self.lock.unlock()

        timeout?.cancel()
        if let handler {
            handler(content ?? fallback, reason, ProcessInfo.processInfo.systemUptime - self.startedAt)
        }
    }
}
