import Foundation

/// The question a build without the old extension runtime asks before its cleanup deletes anything.
struct LegacyExtensionChoice: Sendable {
    enum Removal: Int, Sendable {
        case local = 1, localAndICloud
    }

    struct Rollback: Sendable {
        let release: AvailableRelease
        let diskImage: URL
    }

    private static let removalConfirmedKey = "legacyExtensionRemovalConfirmed"
    /// Native extensions are due by then, so the kept release resumes update checks.
    static let updateChecksResume = DateComponents(
        calendar: Calendar(identifier: .gregorian), timeZone: .gmt, year: 2027, month: 2, day: 1
    ).date!

    let installs: [LegacyExtensionFiles.Install]
    let rollback: Rollback?

    init?(defaults: UserDefaults, support: URL, channel: ReleaseChannel) {
        guard Self.confirmedRemoval(in: defaults) == nil, channel.updatesItself else { return nil }
        let installs = LegacyExtensionFiles.installs(in: support)
        guard !installs.isEmpty else { return nil }
        self.installs = installs
        rollback = channel == .stable ? Self.stableRollback : nil
    }

    private static var stableRollback: Rollback {
        let version = AppVersion("0.22.0-cn.1")!
        let tag = "v\(version)"
        let assets = URL(string: "https://github.com/\(ReleaseFeed.repository)/releases/download/\(tag)")!
        let release = AvailableRelease(
            version: version, tag: tag, assetURL: assets.appending(path: ReleaseFeed.archiveName(for: version)),
            assetSize: 0, signatureURL: nil, publishedAt: nil)
        return Rollback(release: release, diskImage: assets.appending(path: "Tinycast-CN-\(version).dmg"))
    }

    static func confirmedRemoval(in defaults: UserDefaults) -> Removal? {
        Removal(rawValue: defaults.integer(forKey: removalConfirmedKey))
    }

    /// Enabling sync later must never widen the choice shown in the dialog.
    static func confirmRemoval(in defaults: UserDefaults, includingICloud: Bool) {
        let removal: Removal = includingICloud ? .localAndICloud : .local
        defaults.set(removal.rawValue, forKey: removalConfirmedKey)
    }
}
