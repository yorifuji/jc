# Junction Development

The [README](README.md) covers installation and the [user guide](docs/usage.md) covers configuration, updates, and removal. This file describes development and release procedures. `CLAUDE.md` is a relative symbolic link to `AGENTS.md`.

## Language

Use English for repository documentation, source code, code comments, workflows, commit messages, issues, and pull requests. Use English source strings for both apps. Keep the English and Japanese translations in `Resources/{en,ja}.lproj/Localizable.strings` in sync.

## Architecture

- `Dispatcher/` contains `Junction.app`, an AppKit app that receives URLs, reloads settings for each URL, and opens each link in the selected Chrome profile. It remains available without showing a Dock or menu bar icon.
- `Menu/` contains `Junction Menu.app`, a SwiftUI app that provides the menu bar menu and settings window. It detects Chrome Stable profiles from `Local State`.
- `Core/` contains `JunctionCore`, a static library that depends only on Foundation. It reads, validates, and writes configuration and routes URLs.
- `Shared/` contains the Chrome launch and history communication code used by both apps. Dispatcher keeps the 20 most recent links in memory, newest first. It returns the list or clears history on request from Menu over a Unix domain socket. Both apps verify the peer's user, location, and signature.
- The shared `Resources/AppIcon.icon` can be edited with Xcode Icon Composer. The menu bar uses the SF Symbol `arrow.triangle.branch`.

## Build and test

Both Debug and Release builds target Apple Silicon (arm64). Use Debug during development and UI checks. Since v0.18.0, Debug and Release can run side by side.

| Configuration | Dispatcher and bundle ID | Menu and bundle ID | Configuration directory under `~/Library/Application Support/` |
|---|---|---|---|
| Debug | `Junction Debug.app`<br>`dev.yorifuji.junction.debug` | `Junction Menu Debug.app`<br>`dev.yorifuji.junction.menu.debug` | `Junction Debug/config.json` |
| Release | `Junction.app`<br>`dev.yorifuji.junction` | `Junction Menu.app`<br>`dev.yorifuji.junction.menu` | `Junction/config.json` |

**General** manages the login item, history, and default browser independently of the rule editor. Keep these controls available when the configuration is missing or unreadable. **Information** reports the running apps for the same build configuration. The Dispatcher display name is **Dispatcher Debug** for Debug and **Dispatcher** for Release. In Debug, **Set Junction Debug as Default…** targets `Junction Debug.app`.

The first launch of `Junction Debug.app` creates separate settings without copying rules from the Release version. Its backup (`config.json.bak`) is also separate. Chrome profiles and URL matching are shared.

In the macOS default browser list, **Junction Debug** handles links with the Debug rules and **Junction** uses the Release rules. Keep only one installed copy of each bundle ID.

## Local commands

Run commands from the repository root on an Apple Silicon Mac with Xcode selected. Running `make` without a target is equivalent to `make test`.

| Command | What it does |
|---|---|
| `make test` | Runs unit tests for Junction and JunctionMenu in Debug. |
| `make check` | Runs Swift formatting, type-checks the installer, runs ShellCheck and actionlint, tests both schemes, builds Release apps, and creates and verifies the PKG and DMG. |
| `make install` | Tests both schemes, copies the tested Debug apps to `~/Applications`, then launches and verifies both apps. |

`make check` requires `shellcheck` and `actionlint`. It does not require signing certificates. Each command uses its own temporary directory, unregisters built apps from Launch Services, and removes temporary files at exit.

## Local development install

Use `make install` to run `~/Applications/Junction Debug.app` and `~/Applications/Junction Menu Debug.app`. This uses Xcode’s Debug signatures and requires no Developer ID certificates, PKG, or administrator privileges. Release apps are left alone.

If an existing Debug app has a different bundle ID, quit it and move it out of `~/Applications` before running `make install`. The installer refuses to overwrite it.

Save any pending edits and close rule sheets first. The command asks Menu Debug to quit before Dispatcher Debug. If Menu cannot quit, the update stops. **Restarting Dispatcher clears its in-memory history.** The command verifies the copied signatures and executables, starts both apps, and reports their paths, versions, build numbers, and PIDs. It also checks that the existing configuration and default browser are unchanged.

`make install` does not change login items or import rules from Release.

## Test scope

The [CI workflow](.github/workflows/ci.yml) runs `make test` on pushes to `main` and pull requests targeting `main`.

Use unit tests for rules and configuration logic. Keep UI interaction checks focused on behavior that requires the running app, such as display and focus.

- `JunctionCoreTests` cover URL matching, JSON validation, saving, and restoration.
- `JunctionTests` cover batch routing order, aggregated failures, history retention and clearing, app registration, background startup, and creating initial settings in a temporary directory.
- `JunctionMenuTests` cover profile detection, Chrome launch arguments, rule editing, URL candidates and insertion position, previews, history relative-time labels, settings state, login items, and version parsing. They do not launch Chrome or change login items.

## UI verification

Follow [the manual UI verification guide](docs/ui-testing.md) to check the menu and settings with test configuration and Chrome profiles.

To check an installed Debug build, open a test link directly with Dispatcher. The second command uses macOS default-browser routing. Compare the results only when **Junction Debug** is the default. Both commands open a real link.

```sh
open -a "$HOME/Applications/Junction Debug.app" 'https://example.com/'
open 'https://example.com/'
```

Test matching and non-matching rules both when Chrome is closed and when a different profile is already open. In the newly opened Chrome tab, open `chrome://version` and compare the end of **Profile Path**.

## Creating a GitHub Release

Both jobs run `scripts/build.sh build` to test and build the apps in `build/DerivedData`. Only the publishing job uses the `release` environment and has write access to repository contents. Only its signing step receives the Apple credentials.

Open [Release Actions](https://github.com/yorifuji/jc/actions/workflows/release.yml), select **Run workflow**, and run it from `main`. The `publish` input controls whether a release is published.

Before a release, update `MARKETING_VERSION` (`X.Y.Z`) and `CURRENT_PROJECT_VERSION` in [App.xcconfig](App.xcconfig) for both apps. The Git tag and release title are both `vX.Y.Z`.

Put version-specific upgrade instructions in `docs/releases/vX.Y.Z.md`. When the file exists, the workflow prepends it to GitHub’s automatically generated release notes.

- **Publish unchecked (default).** Runs unit tests for both schemes, Release builds, and PKG and DMG creation and verification. It also checks that the PKG `must-close` list includes both app bundle IDs. This job has read-only access and needs no environment or signing credentials. Build products are discarded. Run `make check` locally for the same package check.
- **Publish checked.** Signs both apps, the PKG, and the DMG, then submits the DMG to Apple for notarization. After stapling and validating the ticket, the workflow copies `Junction.dmg` to `Junction-vX.Y.Z.dmg` and generates one build provenance attestation for both files. It verifies both files against the bundle, workflow, and `main` commit before creating the tag and publishing the release. Existing tags are never overwritten.

### Initial signing setup

Before the first signed release, create the `release` environment under **Settings** → **Environments**. Under **Deployment branches and tags**, choose **Selected branches and tags** and add only the branch `main`. Keep all five signing secrets in that environment. Repository secrets with the same names would still be available to other workflows.

1. Issue Developer ID Application and Developer ID Installer certificates for the same team using the [Apple Developer account](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/). In Keychain Access, select the two certificates with their private keys and export them together to one password-protected `.p12`.
2. Create an App Store Connect team API key for notarization under **Users and Access** > **Integrations**. Download the `.p8` and note the Key ID and Issuer ID.
3. From the repository root, check the target with `gh repo view`. Keep both files outside the repository and substitute their paths below. Enter the export password and API identifiers at the prompts.

```sh
base64 -i /path/to/DeveloperID.p12 | gh secret set --env release DEVELOPER_ID_P12_BASE64
gh secret set --env release DEVELOPER_ID_PASSWORD
gh secret set --env release ASC_PRIVATE_KEY < /path/to/AuthKey_XXXXXXXXXX.p8
gh secret set --env release ASC_KEY_ID
gh secret set --env release ASC_ISSUER_ID
gh secret list --env release
```

Check the five names in the list. Signing uses a temporary keychain on the runner.
