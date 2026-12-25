import CryptoKit
import Foundation
import Security
import Testing

@testable import Tinycast

extension UpdatesSuite {
    @Suite("Releases")
    struct UpdatesTests {
        @Test(arguments: [
            ("0.2.1", "0.2.1", false), ("v0.2.1", "0.2.1", false),
            (" 0.2.1 ", "0.2.1", false), ("0.2.0-beta.42", "0.2.0-beta.42", true),
            ("0.2.0-beta.1", "0.2.0-beta.1", true),
            ("0.11.19-cn.1", "0.11.19-cn.1", false),
            ("v0.11.19-cn.2", "0.11.19-cn.2", false),
            ("v0.11.19-beta.1-cn.2", "0.11.19-beta.1-cn.2", true)
        ])
        func parsesAndNormalizesReleaseAndBetaTags(
            _ text: String, _ description: String, _ prerelease: Bool
        ) throws {
            let version = try #require(AppVersion(text))
            #expect(version.description == description)
            #expect(version.isPrerelease == prerelease)
        }

        @Test func readsTheBetaCounter() throws {
            let version = try #require(AppVersion("0.2.0-beta.42"))
            #expect(version.beta == 42)
        }

        @Test(arguments: [
            "0.2", "0.2.1.3", "0.2.x", "0.2.-1", "0.2.0-alpha.1",
            "0.2.0-beta", "0.2.0-beta.x", "", "nightly",
            "0.11.19-cn", "0.11.19-cn.x", "0.11.19-cn.-1", "0.11.19-cn.1-beta.2",
            "0.11.19-cn.1-cn.2", "0.11.19-beta.1-cn.2-extra", "0.11.19-cn.1.2"
        ])
        func rejectsInvalidTags(_ tag: String) {
            #expect(AppVersion(tag) == nil)
        }

        @Test(arguments: [
            ("1.10.0", "1.9.0"), ("2.0.0", "1.99.99"), ("0.2.1", "0.2.0"),
            ("1.0.0", "1.0.0-beta.5"), ("0.2.0-beta.10", "0.2.0-beta.9"), ("0.3.0-beta.1", "0.2.9"),
            ("0.11.19-cn.2", "0.11.19-cn.1"), ("0.11.20-cn.1", "0.11.19-cn.2"),
            ("0.11.19-cn.10", "0.11.19-cn.9"),
            ("0.11.19-beta.10-cn.1", "0.11.19-beta.9-cn.99"),
            ("0.11.19-cn.1", "0.11.19-beta.99-cn.99")
        ])
        func ordersVersionsByNumericPrecedence(_ later: String, _ earlier: String) throws {
            let newer = try #require(AppVersion(later))
            let older = try #require(AppVersion(earlier))
            #expect(newer > older)
        }

        @Test(arguments: [
            ("0.2.1", "0.2.1", true), ("0.2.0-beta.1", "0.2.0", false),
            ("0.11.19-cn.1", "0.11.19-cn.2", false), ("0.11.19-cn.1", "v0.11.19-cn.1", true)
        ])
        func equalityIncludesBetaCountersAndCNRevisions(_ lhs: String, _ rhs: String, _ equal: Bool) throws {
            let first = try #require(AppVersion(lhs))
            let second = try #require(AppVersion(rhs))
            #expect((first == second) == equal)
        }

        @Test(arguments: ["0.2.0-beta.7", "0.11.19-cn.2", "0.11.19-beta.1-cn.2"])
        func cachesVersionsAsReadableJSONStrings(_ description: String) throws {
            let version = try #require(AppVersion(description))
            let data = try JSONEncoder().encode(version)
            #expect(try JSONDecoder().decode(AppVersion.self, from: data) == version)
            let text = try #require(String(bytes: data, encoding: .utf8))
            #expect(text == "\"\(description)\"")
        }

        @Test func aCorruptCachedVersionFailsToDecode() {
            #expect(throws: DecodingError.self) {
                _ = try JSONDecoder().decode(AppVersion.self, from: Data(#""junk""#.utf8))
            }
        }

        @Test(arguments: [
            (String?.some("com.conversun.tinycast-cn"), ReleaseChannel.stable, true),
            ("com.conversun.tinycast-cn.beta", .beta, true),
            ("com.abueammar.tinycast", .development, false),
            ("com.abueammar.tinycast.beta", .development, false),
            ("com.abueammar.tinycast.dev", .development, false),
            (String?.none, .development, false)
        ])
        func bundleIdentitySelectsWhetherAndHowTheAppUpdates(
            _ bundleID: String?, _ expected: ReleaseChannel, _ updates: Bool
        ) {
            let channel = ReleaseChannel(bundleID: bundleID)
            #expect(channel == expected)
            #expect(channel.updatesItself == updates)
        }

        @Test func theReleaseFeedUsesTheChineseForkRepository() {
            #expect(ReleaseFeed.repository == "conversun/tinycast-cn")
        }

        @Test(arguments: [
            (ReleaseChannel.stable, false, true), (.stable, true, false),
            (.beta, true, true), (.beta, false, false),
            (.development, true, false), (.development, false, false)
        ])
        func channelsAcceptOnlyTheirOwnReleases(
            _ channel: ReleaseChannel, _ prerelease: Bool, _ accepts: Bool
        ) {
            #expect(channel.accepts(prerelease: prerelease) == accepts)
        }

        @Test func theLatestStableReleaseKeepsItsPublishedMetadata() throws {
            let expected = try #require(AppVersion("0.3.0-cn.2"))
            let release = try #require(ReleaseFeed.newest(from: channelFeed, channel: .stable))
            #expect(release.version == expected)
            #expect(release.tag == "v0.3.0-cn.2")
            #expect(release.assetSize == 1024)
            #expect(release.assetURL.lastPathComponent == "Tinycast-CN-Universal-0.3.0-cn.2.zip")
            #expect(release.publishedAt != nil)
        }

        @Test func betaTakesTheNewestPrerelease() throws {
            let expected = try #require(AppVersion("0.4.0-beta.2-cn.1"))
            let release = try #require(ReleaseFeed.newest(from: channelFeed, channel: .beta))
            #expect(release.version == expected)
            #expect(release.assetURL.lastPathComponent == "Tinycast-CN-Universal-0.4.0-beta.2-cn.1.zip")
        }

        @Test func developmentNeverGetsAnOfferEvenWhenTheFeedHasReleases() throws {
            #expect(try ReleaseFeed.newest(from: channelFeed, channel: .development) == nil)
        }

        @Test(arguments: [Data(), Data("not json".utf8), Data("[]".utf8)])
        func invalidOrEmptyReleaseFeedsHaveNoOffer(_ body: Data) {
            #expect(ReleaseFeed.newest(from: body, channel: .stable) == nil)
        }

        @Test(arguments: [
            Release(tag: "v0.3.0-cn.1", draft: true),
            Release(tag: "v0.3.0-cn.1", assets: []),
            Release(tag: "v0.3.0-cn.1", assets: ["Tinycast-CN-0.3.0-cn.1.dmg"]),
            Release(tag: "v0.3.0-cn.1", assets: ["Tinycast-CN-0.3.0-cn.1.zip"]),
            Release(tag: "v0.3.0-cn.1", assets: ["Tinycast-Universal-0.3.0-cn.1.zip"]),
            Release(tag: "v0.3.0-cn.1", assets: ["Tinycast-CN-Universal-0.3.0-cn.2.zip"]),
            Release(tag: "nightly")
        ])
        private func theFeedSkipsUninstallableReleases(_ release: Release) throws {
            let body = try JSONEncoder().encode([release])
            #expect(ReleaseFeed.newest(from: body, channel: .stable) == nil)
        }

        @Test(arguments: [(ReleaseChannel.stable, "v0.3.0", false), (.beta, "v0.4.0-beta.1", true)])
        func theFeedSkipsPlainUpstreamTags(_ channel: ReleaseChannel, _ tag: String, _ prerelease: Bool) throws {
            let body = try JSONEncoder().encode([Release(tag: tag, prerelease: prerelease)])
            #expect(ReleaseFeed.newest(from: body, channel: channel) == nil)
        }

        @Test(arguments: [
            (ReleaseChannel.stable, "v0.4.0-beta.1-cn.1", false),
            (.beta, "v0.3.0-cn.1", true)
        ])
        func theFeedRejectsTagsThatDisagreeWithThePrereleaseFlag(
            _ channel: ReleaseChannel, _ tag: String, _ prerelease: Bool
        ) throws {
            let body = try JSONEncoder().encode([Release(tag: tag, prerelease: prerelease)])
            #expect(ReleaseFeed.newest(from: body, channel: channel) == nil)
        }

        @Test func aBadEntryDoesNotHideAnInstallableRelease() throws {
            let body = try JSONEncoder().encode([Release(tag: "v0.3.0-cn.1"), Release(tag: "junk")])
            let expected = try #require(AppVersion("0.3.0-cn.1"))
            let release = try #require(ReleaseFeed.newest(from: body, channel: .stable))
            #expect(release.version == expected)
        }

        @Test(arguments: [
            (String?.some("0.3.0-cn.1"), "0.2.0-cn.1", true), ("0.2.0-cn.1", "0.2.0-cn.1", false),
            (String?.none, "0.2.0-cn.1", false), ("0.3.0-cn.1", "0.4.0-cn.1", false),
            ("0.11.19-cn.2", "0.11.19-cn.1", true), ("0.11.19-cn.2", "0.11.19-cn.2", false)
        ])
        func onlyAReleaseNewerThanTheRunningVersionIsOffered(
            _ candidate: String?, _ installed: String, _ offered: Bool
        ) throws {
            let running = try #require(AppVersion(installed))
            let latest = try candidate.map { text in
                let version = try #require(AppVersion(text))
                let url = try #require(URL(string: "https://example.invalid/a.zip"))
                return AvailableRelease(
                    version: version, tag: "v\(text)", assetURL: url, assetSize: 1,
                    signatureURL: nil, publishedAt: nil)
            }
            let offer = ReleaseFeed.offer(latest, running: running)
            if offered {
                let release = try #require(offer)
                #expect(release.version == latest?.version)
            } else {
                #expect(offer == nil)
            }
        }

        @Test func aMixedReleaseUsesTheMatchingCNUniversalZipAndItsOwnSignature() throws {
            let body = try feedWithAssets([
                "Tinycast-CN-1.0.0-cn.1.dmg",
                "Tinycast-CN-1.0.0-cn.1.zip", "Tinycast-CN-1.0.0-cn.1.zip.sig",
                "Tinycast-CN-Universal-1.0.0-cn.2.zip", "Tinycast-CN-Universal-1.0.0-cn.2.zip.sig",
                "Tinycast-CN-Universal-1.0.0-cn.1.zip", "Tinycast-CN-Universal-1.0.0-cn.1.zip.sig"
            ])
            let release = try #require(ReleaseFeed.newest(from: body, channel: .stable))
            #expect(release.assetURL.lastPathComponent == "Tinycast-CN-Universal-1.0.0-cn.1.zip")
            #expect(release.signatureURL?.lastPathComponent == "Tinycast-CN-Universal-1.0.0-cn.1.zip.sig")
        }

        @Test func anUnsignedZipCanStillBeOfferedForIdentityVerification() throws {
            let body = try feedWithAssets([
                "Tinycast-CN-Universal-1.0.0-cn.1.zip", "Tinycast-CN-1.0.0-cn.1.zip.sig"
            ])
            let release = try #require(ReleaseFeed.newest(from: body, channel: .stable))
            #expect(release.signatureURL == nil)
        }

        @Test(arguments: [nil, Data([1, 2, 3])] as [Data?])
        func aSignedBundleRequiresTheMatchingCertificate(_ certificate: Data?) throws {
            let executable = try #require(Bundle.main.executableURL)
            #expect(BundleSignature.trustedHash(of: executable, runningCertificate: certificate) == nil)
            #expect(BundleSignature.trustedHash(of: Self.calculator, runningCertificate: certificate) == nil)
        }

        @Test func anIntactBundleWithTheMatchingCertificateIsTrusted() throws {
            let certificate = try Self.signingCertificate(of: Self.calculator)
            #expect(BundleSignature.trustedHash(of: Self.calculator, runningCertificate: certificate) != nil)
        }

        @Test func anAppleSystemAppDoesNotMatchTheRunningAppCertificate() {
            #expect(BundleSignature.trustedHash(of: Self.calculator) == nil)
        }

        @Test func theMatchingCertificateDoesNotAuthorizeTamperedCode() throws {
            let scratch = try ScratchDirectory("update-signing")
            let executable = URL(filePath: "/usr/bin/true")
            let copy = scratch.url.appending(path: "signed-true")
            var bytes = try Data(contentsOf: executable)
            try bytes.write(to: copy)
            let certificate = try Self.signingCertificate(of: executable)
            try #require(BundleSignature.trustedHash(of: copy, runningCertificate: certificate) != nil)

            let dependency = try #require(bytes.range(of: Data("/usr/lib/libSystem.B.dylib".utf8)))
            bytes[dependency.lowerBound] = UInt8(ascii: ".")
            try bytes.write(to: copy, options: .atomic)
            #expect(try Self.signingCertificate(of: copy) == certificate)
            #expect(BundleSignature.trustedHash(of: copy, runningCertificate: certificate) == nil)
        }

        private static let releasedApp = ProcessInfo.processInfo.environment["TINYCAST_TEST_RELEASED_APP"]

        // Release CI points this at the app expanded from the updater ZIP, before it is published.
        @Test(.enabled(if: releasedApp != nil))
        func theReleasedAppIsTrustedOnlyByItsOwnCertificate() throws {
            let app = URL(filePath: try #require(Self.releasedApp), directoryHint: .isDirectory)
            let certificate = try Self.signingCertificate(of: app)
            #expect(BundleSignature.trustedHash(of: app, runningCertificate: certificate) != nil)
            #expect(BundleSignature.trustedHash(of: app, runningCertificate: Data([1, 2, 3])) == nil)

            let bundle = try #require(Bundle(url: app))
            if bundle.bundleIdentifier == "com.conversun.tinycast-cn" {
                let path = try #require(ProcessInfo.processInfo.environment["TINYCAST_TEST_ROLLBACK_APP"])
                let rollback = URL(filePath: path, directoryHint: .isDirectory)
                let previous = try #require(Bundle(url: rollback))
                #expect(previous.bundleIdentifier == bundle.bundleIdentifier)
                #expect(previous.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == "0.22.0-cn.1")
                #expect(BundleSignature.trustedHash(of: rollback, runningCertificate: certificate) != nil)
            }
        }

        @Test func aMissingBundleCannotBeTrusted() throws {
            let scratch = try ScratchDirectory("update-signing")
            let missing = scratch.url.appending(path: "missing.app", directoryHint: .isDirectory)
            #expect(BundleSignature.trustedHash(of: missing) == nil)
        }

        private enum SignatureInput: Sendable {
            case matching, trailingNewline, tamperedArchive, differentKey, invalidBase64
        }

        @Test(arguments: [
            (SignatureInput.matching, true), (.trailingNewline, true),
            (.tamperedArchive, false), (.differentKey, false), (.invalidBase64, false)
        ])
        private func anUpdateSignatureMustMatchTheArchiveAndKey(
            _ input: SignatureInput, _ trusted: Bool
        ) throws {
            let key = Curve25519.Signing.PrivateKey()
            let archive = Data("an update archive".utf8)
            let signature = Data(try key.signature(for: archive).base64EncodedString().utf8)
            let bytes = input == .tamperedArchive ? Data("a tampered archive".utf8) : archive
            let publicKey = input == .differentKey ? Curve25519.Signing.PrivateKey().publicKey : key.publicKey
            let signatureFile =
                switch input {
                case .trailingNewline: signature + Data("\n".utf8)
                case .invalidBase64: Data("not base64".utf8)
                default: signature
                }
            #expect(UpdateSignature.isSigned(bytes, by: signatureFile, key: publicKey) == trusted)
        }

        @Test func anIdleAppCanBeInterrupted() {
            #expect(UpdateReadiness.evaluate(UpdateActivity()) == nil)
        }

        private static let activities:
            [(WritableKeyPath<UpdateActivity, Bool> & Sendable, UpdateReadiness.Blocker)] = [
                (\.isPaletteVisible, .paletteOpen), (\.isShowingDialog, .dialogOpen),
                (\.isRecordingHotKey, .recordingHotKey), (\.isUninstalling, .uninstalling),
                (\.isExpandingSnippet, .expandingSnippet)
            ]

        @Test(arguments: activities)
        func aBusyAppReportsTheActivityBlockingInterruption(
            _ flag: WritableKeyPath<UpdateActivity, Bool> & Sendable, _ blocker: UpdateReadiness.Blocker
        ) {
            var activity = UpdateActivity()
            activity[keyPath: flag] = true
            #expect(UpdateReadiness.evaluate(activity) == blocker)
        }

        @Test func theMostCostlyInterruptionWinsWhenSeveralAreActive() {
            var activity = UpdateActivity()
            activity.isPaletteVisible = true
            activity.isShowingDialog = true
            activity.isExpandingSnippet = true
            #expect(UpdateReadiness.evaluate(activity) == .expandingSnippet)
        }

        private struct Release: Encodable, Sendable {
            struct Asset: Encodable, Sendable {
                let name: String
                let size = 1024
                let downloadURL: String

                init(name: String) {
                    self.name = name
                    downloadURL = "https://example.invalid/\(name)"
                }

                private enum CodingKeys: String, CodingKey {
                    case name, size
                    case downloadURL = "browser_download_url"
                }
            }

            let tag: String
            var prerelease = false
            var draft = false
            var assets: [Asset]
            let publishedAt = "2026-01-05T12:00:00Z"

            init(tag: String, prerelease: Bool = false, draft: Bool = false, assets: [String]? = nil) {
                self.tag = tag
                self.prerelease = prerelease
                self.draft = draft
                self.assets = (assets ?? ["Tinycast-CN-Universal-\(tag.dropFirst()).zip"]).map(Asset.init(name:))
            }

            private enum CodingKeys: String, CodingKey {
                case tag = "tag_name"
                case prerelease, draft, assets
                case publishedAt = "published_at"
            }
        }

        private var channelFeed: Data {
            get throws {
                try JSONEncoder().encode([
                    Release(tag: "v0.2.0-cn.1"), Release(tag: "v0.3.0-cn.2"), Release(tag: "v0.3.0-cn.1"),
                    Release(tag: "v0.5.0"), Release(tag: "v0.5.0-cn.1", prerelease: true),
                    Release(tag: "v0.4.0-beta.1-cn.9", prerelease: true),
                    Release(tag: "v0.4.0-beta.2-cn.1", prerelease: true),
                    Release(tag: "v0.4.0-beta.2", prerelease: true)
                ])
            }
        }

        private func feedWithAssets(_ assets: [String]) throws -> Data {
            try JSONEncoder().encode([Release(tag: "v1.0.0-cn.1", assets: assets)])
        }

        private static let calculator = URL(
            filePath: "/System/Applications/Calculator.app", directoryHint: .isDirectory)

        private static func signingCertificate(of url: URL) throws -> Data {
            var code: SecStaticCode?
            try #require(SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess)
            let staticCode = try #require(code)
            var information: CFDictionary?
            let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
            try #require(SecCodeCopySigningInformation(staticCode, flags, &information) == errSecSuccess)
            let dictionary = try #require(information as? [String: Any])
            let certificates = try #require(dictionary[kSecCodeInfoCertificates as String] as? [SecCertificate])
            let leaf = try #require(certificates.first)
            return SecCertificateCopyData(leaf) as Data
        }
    }
}
