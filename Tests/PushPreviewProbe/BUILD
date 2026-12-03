load("@build_bazel_rules_apple//apple:ios.bzl", "ios_application")
load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

swift_library(
    name = "ProbeCode",
    module_name = "PushPreviewProbe",
    testonly = True,
    srcs = [
        "Probe.swift",
        "//Telegram/NotificationService:Sources/WyGramPushBridgeNotification.swift",
        "//Telegram/NotificationService:Sources/WyGramNotificationDelivery.swift",
    ],
    deps = [
        "//Nagram/WyGramSupport:WyGramSupport",
        "//submodules/AppLockState:AppLockState",
        "//submodules/MonotonicTime:MonotonicTime",
        "//submodules/MtProtoKit:MtProtoKit",
        "//submodules/TelegramCore:TelegramCore",
    ],
)

ios_application(
    name = "PushPreviewProbe",
    testonly = True,
    bundle_id = "xyz.nextalone.wygram.pushpreviewprobe",
    families = ["iphone"],
    minimum_os_version = "15.0",
    infoplists = ["Info.plist"],
    deps = [":ProbeCode"],
)
