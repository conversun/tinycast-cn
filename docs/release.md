# Release

How a build reaches a user. The local development loop is in [development.md](development.md);
the signing identity itself is in [signing.md](signing.md).

## Packaging a DMG locally

```sh
./Scripts/build-dmg.sh            # -> build/Tinycast-<version>.dmg (version from the app bundle)
./Scripts/build-dmg.sh 0.5.7      # -> build/Tinycast-0.5.7.dmg
```

It builds a Release `Tinycast.app` signed with `Tinycast Self-Signed` and packs it with
`Scripts/make-dmg.sh`, which CI uses too. Official per-channel releases are built by CI, below.

The DMG opens as a styled install window: the Applications folder on the left, the app on the right
and an arrow between them. `make-dmg.sh` mounts a writable image, and `Scripts/dmg-layout.swift`
draws the background and writes the volume's `.DS_Store` directly, so packaging never scripts
Finder and runs the same on a headless runner. Finder picks the label colour from the pixels behind
each name, so the light pills under the labels make it draw dark text. The `.DS_Store` bookmark to
the background names the image's own volume, so the layout must happen on the mounted image, not
on the staging folder.

## Signing & Gatekeeper

Upstream CI releases are signed with the team's Developer ID, notarized and stapled, so a downloaded DMG
opens without a Gatekeeper warning. Local builds, `build-dmg.sh` included, keep signing with
`Tinycast Self-Signed` and are never notarized. Full details in [signing.md](signing.md).

CN releases keep the existing `Tinycast Self-Signed` identity and are not notarized. Homebrew clears
quarantine during installation; direct DMG downloads need the quarantine command below.

## How the in-app updater consumes a release

This section describes upstream packaging and version rules. The CN fork's separate feed,
bundle identifiers and fork revisions are described under [Chinese fork](#chinese-fork).

Both channels publish three assets from one Apple silicon build. People and Homebrew install
`Tinycast-<version>.dmg`. The updater downloads `Tinycast-<version>.zip` and checks its signature
in `Tinycast-<version>.zip.sig`. The workflow uses `ditto -c -k --keepParent --sequesterRsrc` to
preserve the app’s code signature.

The updater checks three things before offering a release.

- **The zip name matches the version.** For example, `v0.3.0-beta.2` needs `Tinycast-0.3.0-beta.2.zip`.
- **The tag parses as `vMAJOR.MINOR.PATCH` or `vMAJOR.MINOR.PATCH-beta.N`,** and agrees with the
  `prerelease` flag. A tag of any other shape is treated as mis-published and skipped.
- **It is not a draft.**

**Every cask declares `auto_updates true`.** That is Homebrew's flag for an app that manages its own
version, and it is what keeps `brew update && brew upgrade` from fighting an app that updated itself:
brew never reports Tinycast outdated, never re-downloads it, and never rolls a self-updated copy back.
Removing that line would reintroduce exactly those three problems. See
[features/updates.md](features/updates.md).

## Pull request review

There is no CI workflow and no automated reviewer, so the whole bar in
[testing.md](testing.md#definition-of-done) is run locally before a PR is opened.

## Releasing

### Chinese fork

`sync-upstream-release.yml` checks the upstream tag and the corresponding CN release on Ubuntu.
Only a missing CN release requests a Mac for merging and testing. A successful merge triggers
`release-cn.yml` with the verified commit.

For manual releases, dispatch `release-cn.yml` with a fresh CN version, the upstream tag,
an exact verified source commit, `prerelease=false`, and a Chinese `release_notes` changelog.
Supply a fresh Chinese changelog for each release, including any changes pulled from upstream
after the named stable tag.
The source may include newer upstream `main` commits; the release tag always points to the
verified fork commit.

The workflow runs on `xcode-27` with released Xcode 27 (Swift 6.4), checks localization, runs the
`xcodebuild test` suites and builds a signed Universal app. It
checks both architectures in the app and its three helpers, and verifies signatures. From that
same signed app it packages both `Tinycast-CN-<version>.dmg` for manual/Homebrew installation
and `Tinycast-CN-Universal-<version>.zip` for the updater, using
`ditto -c -k --keepParent --sequesterRsrc`. Before either asset is uploaded or published,
the ZIP is expanded into scratch storage, its signature is verified again, and both `arm64`
and `x86_64` slices are checked in all four binaries. The stable trust check also verifies that the
published `v0.22.0-cn.1` rollback app has the same valid signing leaf as the new build.

Use the Apple silicon runner even though it also builds Intel slices. The `macos-26-intel`
hosted image can hang in IconServices while rasterizing system icons; its tests must not be skipped.

CN versions are `<triple>-cn.N` for stable builds or `<triple>-beta.N-cn.N` for beta builds.
The final `cn.N` is a fork revision, not a prerelease indicator: `0.11.19-cn.2` is a stable
successor to `0.11.19-cn.1`. The upstream version and beta sequence sort first, then the numeric
CN revision. Stable releases use `prerelease=false` and `com.conversun.tinycast-cn`; beta releases
use `prerelease=true` and `com.conversun.tinycast-cn.beta`. Each Dictation helper derives its
`.dictation` identifier through `TINYCAST_BUNDLE_IDENTIFIER`. The CN-only updater uses the fork's
release feed and does not update upstream bundle identifiers.

The release body puts the supplied Chinese changelog and GitHub-generated merge records
(compared with the previous non-draft release in the same stable/beta channel) above
`<!-- tinycast:install -->`. Homebrew and quarantine instructions remain below it, so the
update window shows changes rather than installation commands. Both dispatch and reusable
workflow callers must supply `release_notes`.

After ZIP validation and release publication, stable runs update `conversun/homebrew-tinycast-cn`
when `HOMEBREW_TAP_DEPLOY_KEY` is available; prereleases never bump the cask. The deploy key
still grants access only to the tap. The cask's version and SHA-256 match the **DMG**, not the
ZIP, and the bump sets `auto_updates true` so ordinary Homebrew upgrades do not overwrite a
self-updated app. Without the key, the workflow warns and leaves the tap unchanged.

An older CN installation that does not recognize the CN channel/version format cannot bootstrap
this updater by itself. Install the updater-capable DMG manually, or use
`brew update && brew upgrade --cask --greedy tinycast-cn` for that initial upgrade, including
a cask marked `auto_updates true`. Subsequent CN updates use the validated ZIP in-app;
beta users must install the beta DMG initially because the tap tracks only stable releases.

### Upstream channels

`.github/workflows/release.yml` builds and publishes the release on GitHub Actions.
Choose **Actions** → **Release** → **Run workflow** and set the channel and version.

- **channel**: `beta` or `stable`. Each builds a distinct app (`Tinycast Beta.app` / `Tinycast.app`)
  with its own bundle id, alongside the local `Tinycast Dev.app`. A new beta dispatch adds
  `-beta.N` using the Actions run number. A retry keeps that number. Stable ships the version as-is.
- **version**: base semver, e.g. `0.2.0`.

The workflow requests GitHub's `xcode-27` runner first and selects a released Xcode 27. It checks
the remote for an existing tag or release before signing and rechecks the tag before publication.
It publishes the DMG, zip and signature under
`v<full-version>` at the original commit. Beta is marked as a prerelease. On success
it also announces the release on Discord. A stable run also dispatches the Website workflow, because
the site reads the latest version and the [changelog](https://tinycast.dev/changelog/) from GitHub at
build time.

The workflow verifies that the app, `ClipboardTextHelper`, `FileIndexHelper` and `Tinycast Dictation`
each contain only arm64 code and target macOS 26.0. The app’s `LSMinimumSystemVersion` must
also be `26.0`.

The job runs in the `release` environment, which holds the signing and notary secrets and deploys
from `main` only ([signing.md](signing.md#2-the-release-secrets)). After `verify-signature.sh`,
`Scripts/package-release.sh` packs and signs the DMG, submits it once with `notarytool --wait`, and
staples the ticket to the DMG and to the app before zipping it, so the updater's zip is stapled too.
Any status but `Accepted` prints Apple's log and stops the run before anything is published.
`Scripts/sign-update.swift` then signs the zip, and fails the run if the built app trusts a different
update key. `Scripts/check-update-path.sh` runs just before notarizing, and fails the run unless the
last release on the channel would install this build ([signing.md](signing.md#update-trust)).

Before building, the job installs the channel's profile from `Config/Profiles/` and runs
`Scripts/check-cloudkit-schema.sh`, which stops the run unless the channel's container has every
field of `Config/CloudKit/schema.ckdb` in Production. A Developer ID build reaches only Production,
where a missing field fails every save. `cktool` can't write Production, so a schema change ships in
two steps before the release: `./Scripts/deploy-cloudkit-schema.sh iCloud.<bundle id>` imports it
into Development, then **Deploy Schema Changes** in the CloudKit Console takes it to Production
([icloud-sync.md](features/icloud-sync.md#cloudkit)).

Channel builds set `TINYCAST_PRODUCT_NAME` and `TINYCAST_BUNDLE_IDENTIFIER`. Only the app target uses
the channel name. A global `PRODUCT_NAME` override makes both Swift packages emit the same object file.
The Dictation helper derives its own identifier with a `.dictation` suffix. Signature verification
checks that its bundle and signing identifiers agree and remain distinct from the main app.

### Automatic macOS fallback

The [fallback workflow](../.github/workflows/macos-fallback.yml) runs from `main`. Enable it separately
in each repository.

1. Connect the repository to [Groundbox](https://groundbox.dev/docs/ci) and check its macOS capacity.
2. In **Actions → macOS fallback → Run workflow**, select `main`. Run once on `xcode-27` and once
   on `groundbox-macos` at the same commit. Check pickup time, the Xcode 27 build number, release
   tools and unsigned build. These checks have read-only access and skip the release environment.
3. Once the provider is trusted with [release credentials](signing.md#2-the-release-secrets), set
   the **repository variable** `MACOS_FALLBACK` to `groundbox-macos` under **Settings → Secrets and
   variables → Actions → Variables**. Remove it to disable automatic fallback.

GitHub keeps the job until a Mac starts it or GitHub reports that it failed to acquire a runner.
A late pickup runs on GitHub. The fallback never cancels a queued job.

Only a failed first attempt with GitHub's runner acquisition error, no assigned runner and zero
steps qualifies for a single [retry of the same run](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/re-run-workflows-and-jobs).
The retry keeps the original commit and build number. A manual cancellation, a failed build or
missing evidence stops recovery. Manual retries use GitHub.

### Release notes

For upstream releases, `Scripts/release-notes.sh` composes the release body, and CI runs it just
before `gh release create`.
It is safe to run by hand against any tag; it only reads:

```sh
CHANNEL=beta TAG=v0.9.13-beta.61 ./Scripts/release-notes.sh /tmp/body.md /tmp/discord.md
```

The changelog itself comes from GitHub's own release-notes API, which lists every merged PR with its
author and number, so contributors are credited without anyone maintaining a `CHANGELOG.md`, and
without Conventional Commits. **Nothing is ever committed to this repo**: the tag is created
server-side by `gh release create`, and no release, bot or version-bump commit exists.

Two details the script exists for:

- **The previous tag is picked per channel.** Beta and stable tags interleave on `main` (the same
  commit can carry both), so "the previous release" is only ever right within one channel. A stable
  release therefore spans every beta since the last stable.
- **The body is split by `<!-- tinycast:install -->`.** Everything above it is the changelog;
  everything below is the install text, which only a download page needs. The website's changelog
  cuts at that marker in `website/src/lib/changelog.ts`. Full PR URLs are shortened to `#304`, which
  still autolinks on the web.

The Discord announcement carries the same changelog, truncated to fit Discord's component limit, and
pings `@everyone`.

### Homebrew casks

`tinycast` and `tinycast@beta` are in [homebrew/cask](https://github.com/Homebrew/homebrew-cask),
where Homebrew's autobump bot bumps each one after a release.
