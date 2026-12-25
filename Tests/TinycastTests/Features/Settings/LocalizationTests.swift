import Foundation
import Testing

@testable import Tinycast

extension SettingsSuite {
    @Suite("Localization")
    struct LocalizationTests {
        @Test(arguments: ["Localizable", "InfoPlist"])
        func stringCatalogCompiles(_ name: String) async throws {
            let root = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { url, _ in
                url.deletingLastPathComponent()
            }
            let catalog = root.appending(path: "Tinycast/Resources/\(name).xcstrings")
            let scratch = try ScratchDirectory("localization")
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
            process.arguments = ["xcstringstool", "compile", catalog.path, "--output-directory", scratch.url.path]
            let status: Int32 = try await withCheckedThrowingContinuation { continuation in
                process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
            try #require(status == 0, "\(name) catalog failed to compile")
            let output = scratch.url.appending(path: "zh-Hans.lproj/\(name).strings")
            #expect(FileManager.default.fileExists(atPath: output.path))
        }

        @Test(arguments: [
            "Navigate back or close window",
            "A .tinycast file exported from Tinycast.",
            "Settings & Shortcuts",
            "Snippets",
            "Launcher Learning",
            "Keep your Raycast extensions?",
            "Coming Soon",
            "You’ll be able to run native extensions from the launcher.",
            "No earlier beta is available. Quit to leave your extensions untouched.",
            "Create Window Layout",
            "No external providers ready",
            "Turn on Apple Intelligence, or add a provider above.",
            "Save an arrangement, then restore it with one shortcut.",
            "Copies from these apps aren't recorded.",
            "Repeating a half keeps the same frame.",
            "Hyper Key",
            "Connecting…",
            "Stopped",
            "Type @slug to address one server. A chat asks before its first tool call.",
            "Conversations stay on this Mac, outside settings backups.",
            "Sent before every message, after Tinycast's own. Both are billed each turn.",
            "Battery",
            "Headphones"
        ])
        func interfaceTextHasASimplifiedChineseTranslation(_ key: String) throws {
            let bundle = try simplifiedChineseBundle()
            #expect(bundle.localizedString(forKey: key, value: key, table: nil) != key)
        }

        @Test(arguments: [
            ("No layout matches “%@”.", "设计", "没有与“设计”匹配的布局。"),
            ("%@ · not connected", "Studio Display", "Studio Display · 未连接")
        ])
        func simplifiedChineseFormatsInterpolateText(_ key: String, _ argument: String, _ expected: String) throws {
            let bundle = try simplifiedChineseBundle()
            let format = bundle.localizedString(forKey: key, value: key, table: nil)
            #expect(String(format: format, argument) == expected)
        }

        @Test func simplifiedChineseFormatsTheAPIConnectionCount() throws {
            let bundle = try simplifiedChineseBundle()
            let format = bundle.localizedString(forKey: "%lld API connections", value: nil, table: nil)
            #expect(String.localizedStringWithFormat(format, 3) == "3 个 API 连接")
        }

        @Test(arguments: [
            "NSAppleEventsUsageDescription", "NSBluetoothAlwaysUsageDescription",
            "NSCalendarsFullAccessUsageDescription", "NSCameraUsageDescription",
            "NSMicrophoneUsageDescription", "NSRemindersFullAccessUsageDescription",
            "Tinycast Backup"
        ])
        func infoPlistTextHasASimplifiedChineseTranslation(_ key: String) throws {
            let bundle = try simplifiedChineseBundle()
            #expect(bundle.localizedString(forKey: key, value: key, table: "InfoPlist") != key)
        }

        private func simplifiedChineseBundle() throws -> Bundle {
            let resources = try #require(Bundle.tinycast.resourceURL)
            let url = resources.appending(path: "zh-Hans.lproj", directoryHint: .isDirectory)
            return try #require(Bundle(url: url), "Chinese localization bundle is missing")
        }
    }
}
