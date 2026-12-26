<p align="center">
  <img src="docs/images/icon.png" width="96" alt="">
</p>

<h1 align="center">Junction</h1>
<p align="center"><strong>Route links to the right profile.</strong></p>

<p align="center">
  <a href="https://github.com/yorifuji/jc/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/yorifuji/jc/actions/workflows/ci.yml/badge.svg?branch=main"></a>
  <a href="https://github.com/yorifuji/jc/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/yorifuji/jc?color=087bff"></a>
  <img alt="macOS 14+ on Apple Silicon" src="https://img.shields.io/badge/macOS-14%2B%20%C2%B7%20Apple%20Silicon-353535">
  <a href="LICENSE"><img alt="MIT License" src="https://img.shields.io/badge/license-MIT-238636"></a>
</p>

Junction is a macOS app that opens links from Mail, Slack, and other apps in the Google Chrome profile you choose. For example, open your company's GitHub repositories in **Work**, other GitHub projects in **Open Source**, and unmatched links in **Personal**.

**[Download for macOS](https://github.com/yorifuji/jc/releases/latest/download/Junction.dmg)** · [Releases](https://github.com/yorifuji/jc/releases) · [User guide](docs/usage.md) · [Build from source](AGENTS.md#local-commands)

<p align="center">
  <img src="docs/images/rules.png" width="760" alt="The GitHub organization rule matches first and opens the sample URL in Work. The broader GitHub rule uses Open Source.">
</p>

## How it works

Set Junction as your default browser. It checks enabled rules from top to bottom, then opens the original URL in Chrome using the first matching profile.

The order matters when two rules could match the same link.

| URL pattern | Chrome profile |
|---|---|
| `github.com/example-org/*` | Work |
| `github.com` | Open Source |
| `*.slack.com` | Work |
| No match | Personal |

**URL Test** previews a match without opening Chrome. From the menu bar, open a new tab in any profile, reopen a recent link in another profile, or turn that link into a rule. [Learn how patterns work](docs/usage.md#configuration-and-patterns).

<details>
<summary>See the menu bar and General settings</summary>

<p align="center">
  <img src="docs/images/menu.png" width="440" alt="Junction menu with three Chrome profiles and four recently received links">
</p>
<p align="center">
  <img src="docs/images/general.png" width="760" alt="General settings for opening the menu at login, recording history, and selecting the default browser">
</p>

</details>

## Get started

You need an Apple Silicon Mac with macOS 14 or later and Google Chrome Stable. Open each Chrome profile at least once so Junction can detect it. The interface supports English and Japanese.

1. Download the signed and notarized [`Junction.dmg`](https://github.com/yorifuji/jc/releases/latest/download/Junction.dmg), open it, and run `Junction.pkg`. [GitHub Releases](https://github.com/yorifuji/jc/releases/latest) also provides an identical copy named `Junction_vX.Y.Z.dmg`.
2. In Applications, open **Junction** once. It runs in the background and initially sends unmatched links to Chrome's `Default` profile.
3. The installer opens **Junction Menu**. Click the branch icon in the menu bar, then go to **Settings** → **Rules**. Choose a default profile, add a rule, test a URL, and click **Save**.
4. In **General**, choose **Set Junction as Default…** and confirm the change in macOS. Open a link from another app to try it.

Junction only receives links sent to the macOS default browser. It cannot redirect navigation inside Chrome or links opened explicitly in another browser. See the [user guide](docs/usage.md) for [updates](docs/usage.md#update-the-apps), [troubleshooting](docs/usage.md#troubleshooting), and [removal](docs/usage.md#uninstall).

<details>
<summary>Verify a download with GitHub CLI (optional)</summary>

Starting with v0.28.0, both DMGs have a build provenance attestation. In the download folder, run the following commands with [GitHub CLI](https://cli.github.com/). Set `tag` to the release you downloaded and `dmg` to the filename on your Mac.

```sh
tag=v0.30.0
dmg=Junction.dmg
sha=$(gh release verify-asset "$tag" "$dmg" --repo yorifuji/jc \
  --format json --jq '.verificationResult.statement.subject[].digest.sha1 // empty') &&
gh attestation verify "$dmg" --repo yorifuji/jc \
  --source-digest "${sha:?Missing release commit}" --source-ref refs/heads/main \
  --signer-workflow yorifuji/jc/.github/workflows/release.yml
```

The first check verifies the DMG against the signed release and reads its commit SHA. The second checks that the [release workflow](.github/workflows/release.yml) attested to the same DMG at that commit on `main`. If either check fails, stop before installing.

</details>

## Privacy

Junction reads local Chrome profile details and matches rules on your Mac. It stores your rules in `~/Library/Application Support/Junction/config.json`. It has no analytics or telemetry and needs no Chrome extension or Accessibility permission.

**History is on by default.** Junction keeps up to 20 full URLs in memory until Dispatcher quits. They can include private queries, fragments, or credentials. Turn off **Record History** in **General** to clear the list and stop recording. [What Junction stores](docs/usage.md#privacy-and-local-data).

## Development

Junction uses Swift, AppKit, and SwiftUI with no third-party packages. With Xcode selected, run `make test` for unit tests or `make install` to run the Debug apps from `~/Applications`. See the [development guide](AGENTS.md) for build requirements, `make check`, and release instructions.

## License

[MIT](LICENSE)
