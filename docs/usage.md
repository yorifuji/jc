# Junction user guide

[Overview](../README.md) · [Quick start](#quick-start) · [Patterns](#configuration-and-patterns) · [History](#reopen-links-from-history-or-add-a-rule) · [Privacy](#privacy-and-local-data) · [Troubleshooting](#troubleshooting) · [Uninstall](#uninstall)

Junction routes HTTP and HTTPS links received from other apps to a Google Chrome profile on Apple Silicon Macs running macOS 14 or later.

Both apps follow the macOS language preference. They support English and Japanese and use English as the fallback.

## Install

| App | Purpose |
|---|---|
| `Junction.app` (Dispatcher) | Required. Receives links as the macOS default browser and opens them in Chrome. |
| `Junction Menu.app` | Optional. Reopen links from the menu bar, and manage and test rules. |

1. Open each Chrome profile you plan to use at least once in Google Chrome Stable.
2. Download either `Junction.dmg` or `Junction-vX.Y.Z.dmg` from [GitHub Releases](https://github.com/yorifuji/jc/releases). Both files are identical. Open the DMG and run `Junction.pkg` to install both apps in Applications.

## Quick start

1. The installer opens Junction Menu. Click the branch icon in the menu bar, then open **Settings** (slider icon) at the top right and select **Rules**. If the icon is missing, open `Junction Menu.app` from Applications. If profiles share a display name, distinguish them by directory names such as `Default` or `Profile 3`.
2. On first use, **Rules** starts with Chrome's `Default` profile and an empty rule list. Choose the profile you normally use under **Default**. Paste a link into **URL Test**, then choose a pattern and destination with **Add from This URL**.
3. Check a matching URL and a non-matching URL. Click **Save** (⌘S) to create your configuration. You can also save the initial settings as they are.
4. Under **General**, click **Set Junction as Default…**. If macOS asks, select Junction, then confirm that **Default Browser** shows **Set**. Skip this step if it is already configured.
5. Open a link from an external app such as Mail and confirm that it reaches the intended profile.

Junction handles links macOS passes to its default browser. It does not handle regular page navigation inside a browser or links that another app explicitly opens in Chrome. Local HTML and XHTML documents received by Junction use the default profile.

## Configuration and patterns

Use **Settings** → **Rules** or edit `~/Library/Application Support/Junction/config.json` in a text editor. Find a profile directory under **Rules** > **Default**, or open `chrome://version` in Chrome and check the end of **Profile Path**.

In the [screenshots](../README.md), **Work** uses `Profile 1`, **Open Source** uses `Profile 2`, and **Personal** uses `Default`. This example covers the first three rules. Replace the organization and directory names with values from your Mac.

```json
{
  "defaultProfile": "Default",
  "rules": [
    { "pattern": "github.com/example-org/*", "profile": "Profile 1" },
    { "pattern": "github.com", "profile": "Profile 2" },
    { "pattern": "*.slack.com", "profile": "Profile 1" }
  ]
}
```

Junction checks enabled rules from top to bottom and uses the first match. Put a path-specific rule above a rule for the whole host to prioritize an organization. The default profile handles all unmatched links.

| Pattern | Matches |
|---|---|
| `github.com/example-org/*` | `/example-org` and its repositories and pull requests |
| `github.com` | Every page on the `github.com` host |
| `*.slack.com` | Subdomains such as `app.slack.com` and `a.b.slack.com` |

The top-level keys are `defaultProfile` and `rules`. Each rule uses `pattern`, `profile`, and optional `enabled`. An unknown key stops loading, with the key name and its location. For example, correct `"enable": false` to `"enabled": false`.

Host matching is case-insensitive and path matching is case-sensitive. Internationalized domains in Unicode, Punycode, and percent-encoded form are treated as the same host. `*.slack.com` does not match `slack.com` itself. Ports, queries, and fragments do not affect matching. Chrome receives the original URL. Explicit ports must be in the range `0` to `65535`. Path segments in rules cannot contain whitespace, control or formatting characters, or encoded separators such as `%2F`.

## Open profiles from the menu bar

Click the branch icon in the menu bar to see Chrome profiles. The default profile has a checkmark and the **Default** label. Profiles with the same name show a unique account name when available. Otherwise, the directory appears under the shared name. Lists with six or more profiles can be scrolled.

The left side of each row shows an account picture Chrome has saved on this Mac. A person icon appears if no picture is available or it cannot be read. Junction does not download pictures.

Click a row in **Profiles** to open a blank tab (`about:blank`) in a window for that profile. If there is no window for that profile, Junction opens a new one. To copy a directory name, right-click the row and choose **Copy Directory Name**. Clicking a profile does not change the default or any rules.

The menu refreshes on open or with **Reload** (⌘R).

**Quit Junction** (⌘Q in the menu) quits Junction Menu and asks the Dispatcher in the same folder to quit. This clears its in-memory history. Canceling the prompt for unsaved rules keeps both apps running.

Quitting leaves the default browser setting unchanged. If Junction is still the default, macOS starts Dispatcher again for the next external link. Open `Junction Menu.app` to bring back the menu bar icon.

## Reopen links from history or add a rule

Keep both apps in the same folder. **History** shows the 20 most recent HTTP and HTTPS links received by Dispatcher, newest first. Scroll for older links and hover over a shortened URL to see the full text. Relative times refresh when the menu opens or reloads. Click a row to choose an action.

- **Open with Profile** reopens that link in the selected profile. Rules, the default profile, and history stay unchanged. Profiles with the same name are distinguished by account name or directory.
- **Add Rule…** opens **Rules** with patterns derived from the selected URL. Choose the pattern and profile, then click **Save** to apply it. If the rules file is unavailable, restore it before adding a rule.

**Record History is on by default.** Dispatcher keeps received URLs as-is in memory. URLs may include queries, fragments, or credentials, so be careful while screen sharing. Browser navigation and local documents are not included. Failed routing attempts are included.

Open **Settings** > **General** to manage history, even if the rules file is missing or damaged.

- Choose **Clear History…** and confirm with **Clear** to remove the current entries and keep recording.
- Turn off **Record History** to clear history and stop recording. This also hides history in the menu and the History button in URL Test. The change applies immediately. Only the toggle is saved on this Mac. Neither the history nor the toggle is included in `config.json` or exports.
- If history cannot be loaded, check that Dispatcher is running under **Settings** > **Information**. Link routing and URL Test work without history.

## Settings window

Open **Settings** from the menu or press ⌘, while the menu is open. The window starts on **Rules** and remembers the last tab until you quit the menu app.

| Tab | What you can do |
|---|---|
| **Rules** | Set the default profile, edit and reorder rules, and test a URL you enter or select from **History**. |
| **General** | Manage the login item, record or clear history, and check or change the default browser. |
| **Information** | Check the status, version, build number, PID, and location of each app. Reopen the tab to refresh. |

When you return to **Rules** or bring Settings back to the front, Junction refreshes Chrome profiles and reads external changes to the configuration if you have no unsaved edits. Switching tabs preserves edits, import or restore previews, and the test URL. Closing the window or quitting prompts you to discard unsaved edits. Closing or reloading clears the test URL.

### Login and default browser

Under **General**, turn on **Open Junction Menu at login** to start the menu at the next login. If macOS requests approval, click **Open System Settings** in that section and allow Junction Menu under **Login Items**. Routing also works with the login item off.

**Default Browser** shows **Set** or **Not set**. If HTTP and HTTPS differ, Junction identifies the unconfigured scheme. **Set Junction as Default…** targets the copy of `Junction.app` beside Junction Menu.

To stop routing links through Junction, click **Open System Settings** under **Default Browser** and choose another browser under **Desktop & Dock** > **Default web browser**. Junction refreshes the status when you return. macOS manages the login item and default browser separately from your rules.

## Edit rules

In **Rules**, use the **Directory** column to distinguish profiles with the same name. The **Default** picker shows `Profile Name - Directory`. Rule editors show the directory first and include the account name when it distinguishes profiles with the same name.

- **Add Rule** (⌘N) lets you enter a pattern and choose a detected Chrome profile. Omit `https://`. For a path, end the pattern with `/*`, such as `github.com/example-org/*`.
- Click the pencil button to edit a rule. Use a row's **…** menu or right-click to **Move Up**, **Move Down**, or **Delete…**. Deletion requires confirmation.
- Drag rows up or down to change priority. The first matching enabled rule wins.
- Turn off the **Enabled** switch to exclude a rule from routing without deleting it. Turn it on again to restore the same position.
- Change the destination for unmatched links using **Default** below the list.

When enabled rules share a pattern, or an earlier rule covers the full scope of a later one, a warning appears under the affected URL pattern, such as **Duplicates rule 1** or **Rule 1 matches first**. For example, move `github.com/example-org/*` above `github.com` to apply it to that organization. Warnings do not change ordering, and the rules can still be saved.

Switch changes immediately update the enabled count, warnings, and URL Test. Routing uses the changes after you click **Save**. If all rules are disabled, Junction uses the default profile.

Disabled rules are saved as `"enabled": false` in settings, exports, and backups. Rules without `enabled` are enabled.

Paste an HTTP or HTTPS URL into **URL Test** to evaluate the current rules, including unsaved changes. It shows the destination and the matched rule number and pattern, and scrolls to that row. With the [example configuration](#configuration-and-patterns), `https://github.com/example-org/app` shows Work for rule 1. Other GitHub repositories show Open Source for rule 2. An unmatched URL such as `https://example.org/` uses Personal. Testing is local. Chrome does not launch, and the input URL is not added to history. Selecting a link from **History** also tests your current edits.

**Click Save (⌘S) to write changes to `config.json`.** Dispatcher does not need to restart. If a rule or default is changed externally while editing, Junction prevents overwriting the file and displays a warning. Click **Reload** (⌘R) to discard unsaved changes and load the latest settings and profiles.

**Not detected** means the directory is absent from the list of visible Chrome profiles. Hidden or temporary profiles are excluded from that list. Dispatcher checks the exact directory name, including capitalization, and requires a regular `Preferences` file. A saved rule can still open an unlisted profile that passes these checks. If the checks fail, Junction reports an error and does not open the link in a different profile.

### Add a rule from a tested URL

1. Select a URL from **History** in URL Test, or enter one directly. For example, test `https://github.com/example-org/app?tab=files#section`, then click **Add from This URL**.
2. Choose `github.com` for GitHub, `github.com/example-org/*` for an organization, or `github.com/example-org/app/*` for a repository. The narrowest candidate is selected initially. Ports, credentials, queries, and fragments are excluded.
3. Review **Current test result**, choose a **Profile for the new rule**, and click the add button. The default profile is initially selected. If an existing enabled rule covers the selected scope, the button states the position, such as **Add Above Rule 1**, and inserts the new rule before it. Otherwise, the new rule is appended. Existing rule order is preserved.
4. The URL Test result updates. Verify the destination and click **Save**.

Suggestions stop at the first path segment that a rule cannot represent. For very deep paths, Junction offers up to 32 choices, keeping the host, the first 30 path levels, and the most specific valid path. The selected path is included in configuration and exports after saving. Consider the saved range when a URL includes invitation codes or other sensitive values.

If the same pattern already exists, Junction shows the rule number and prevents adding it from a URL. Edit the existing rule, or enable it if it is disabled. Manually created rules continue to be appended.

## Import, export, and restore

Use the **Configuration File** menu in the **Rules** tab.

| Action | Behavior |
|---|---|
| **Import…** | Validates a JSON file and loads the full default and rule set into the editor. It does not merge with existing rules. |
| **Export…** | Exports the saved settings. The suggested filename is `junction-config-YYYYMMDD.json`. Unsaved edits are excluded. |
| **Restore Previous Settings** | Loads the previous backup into the editor. Unavailable without a backup. |
| **Show Configuration File in Finder** | Selects the active `config.json` in Finder. |

Imports and restores do not affect routing until you click **Save** (⌘S). If there are unsaved changes, Junction validates the selected settings before prompting you to discard. Canceling file selection or loading invalid settings preserves the current edits.

Review the destination in URL Test before saving. Configuration stores Chrome directory names. A `Profile 3` on another Mac may refer to a different account. Undetected profiles show a warning.

When Junction Menu saves settings, it keeps one generation of the previous configuration at `~/Library/Application Support/Junction/config.json.bak`. Editing the file in a text editor does not update the backup. If configuration is damaged or missing, restore or import it from the menu at the top right. Existing backups are preserved during recovery.

### If the configuration is missing

- **A backup exists.** Junction pauses routing. In Junction Menu, use **Rules** > **Configuration File** > **Restore Previous Settings**, verify the destinations, then save. Links received while routing was paused are not resent automatically. Reopen them after restoring.
- **Neither configuration nor backup exists.** Open **Settings** → **Rules** to edit or import settings. Junction Menu creates the file only when you click **Save**. If you open Junction directly or send it a link first, Dispatcher creates the file with `Default` and no rules. Save your settings before opening work links.
- **The JSON is damaged or has an unknown key.** Junction does not rewrite the file. Fix it directly or restore a valid backup or export. If a recovery file is also unreadable, select another valid file.

## Update the apps

Check the [release notes](https://github.com/yorifuji/jc/releases) for any steps specific to your version before installing.

1. Save any unsaved changes under **Rules**. Consider using **Configuration File** > **Export…** to keep a copy elsewhere, including before your first save.
2. Open `Junction.pkg` in the new DMG. Avoid opening external links during installation.
3. If the installer asks you to quit Junction or Junction Menu, choose **Close Applications and Install**. Your configuration remains in place.
4. Junction Menu opens after installation. Click the branch icon in the menu bar and open **Settings**. Confirm the default browser under **General** and test a URL under **Rules**. When Junction is the default browser, macOS opens Dispatcher the next time you open an external link.

## Troubleshooting

| Issue | Check |
|---|---|
| Junction is missing from default browser choices | Open `Junction.app` directly from Applications once, then reopen System Settings' browser choices. `Junction Menu.app` is not a browser choice. |
| URL Test works, but links do not route correctly | Check for unsaved changes under **Rules**, **Set** status under **General**, and whether the source app uses the default browser. |
| A link opens in the wrong account | Check the matched rule in URL Test. In the opened Chrome window, open `chrome://version` in a new tab and compare the end of **Profile Path** with the rule's directory. Check path capitalization and whether the hostname includes `www`. |
| An old version appears after updating | Check the PID and location under **Information**. Look for another app copy or a process that was not restarted after the update. |
| Some links in a batch do not open | Junction opens links that succeeded first and reports failures together. Fix the destination profile and retry the failed links. |

## Privacy and local data

Junction reads profile names, directories and account details from Chrome Stable's local `Local State` file and uses pictures already stored in the profile folders. It checks for a `Preferences` file before launching a profile. No Chrome extension, Accessibility permission, or analytics service is involved.

- **Links.** Junction passes the original URL to Chrome as a launch argument. Other local tools that inspect process arguments may be able to see it. Chrome and the websites you visit have their own history and data policies.
- **History.** By default, Dispatcher holds up to 20 complete URLs in memory and shares them with Junction Menu locally. Junction never writes this list to its rules, backups, or exports. Disable **Record History** in **General** to clear the list and stop recording. This preference is stored separately on your Mac.
- **Rules.** `~/Library/Application Support/Junction/config.json` stores the default profile and routing rules. `config.json.bak` can contain the previous version. A URL path saved as a rule may contain a private repository name or invitation code. Check rules and exported JSON before sharing them.

## Uninstall

1. In **Settings** → **General**, click **Open System Settings** under **Default Browser**. Choose another browser under **Desktop & Dock** → **Default web browser**.
2. Turn off **Open Junction Menu at login** in **General**.
3. Choose **Quit Junction** from the menu bar to stop both apps and clear in-memory history.
4. Move `Junction.app` and `Junction Menu.app` from Applications to the Trash.
5. To delete your saved rules, default profile selection, and backup, remove `~/Library/Application Support/Junction`. Keep this folder if you plan to reinstall. Remove any exported JSON files separately if you no longer need them.

Leave Chrome's profile folders in place. Removing Junction does not require deleting Chrome data.
