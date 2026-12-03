load("@build_bazel_rules_swift//swift:swift.bzl", "swift_library")

# MARK: NAGRAM — WyGram's existing account-local feature pages and fixed artwork.
swift_library(
    name = "WyGramUI",
    module_name = "WyGramUI",
    srcs = glob(["Sources/**/*.swift"]),
    copts = ["-warnings-as-errors"],
    deps = [
        "//submodules/Display",
        "//Nagram/Settings:NagramSettings",
        "//submodules/LegacyUI",
        "//submodules/AccountContext",
        "//submodules/TelegramCore",
        "//submodules/TelegramPresentationData",
        "//submodules/PresentationDataUtils",
        "//submodules/SSignalKit/SwiftSignalKit",
        "//Nagram/WyGramSupport:WyGramSupport",
        "//Nagram/WGAppUpdate",
    ],
    visibility = ["//visibility:public"],
)

filegroup(
    name = "Assets",
    srcs = glob(["Images.xcassets/**/*"]),
    visibility = ["//visibility:public"],
)
