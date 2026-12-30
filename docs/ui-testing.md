# Manual UI testing for Junction Menu

If you use Codex, invoke [`$macos-ui-testing`](../.agents/skills/macos-ui-testing/SKILL.md) to identify the app process, inspect UI values, click or drag controls, and capture screenshots.

## Operating Junction Menu

- Target the `Junction Menu Debug.app` in the temporary directory created by the setup script below.
- Find **Junction Menu Debug** in the status items with `--status tree`. Open the menu, then read the regular `tree`. Click **Settings** (`press AXButton label=Settings`) to open the window. If another tab opens, select **Rules** (`press AXRadioButton label=Rules`).
- **URL to test** is an `AXTextField`. The result is an `AXStaticText`. If the result has no identifier, use the expected values in the table below with `expect AXStaticText any`. These checks require the running app and are not part of `xcodebuild test`.
- If `press` on a history row (`AXMenuButton`) does not open its choices, click the row and inspect the `AXMenuItem` elements with `tree`.

## Check the menu and settings tabs

1. The menu is 440 pt wide. **Junction Debug** is not truncated, and the profile count appears beside the **Profiles** heading. Profile icons and elapsed times have a 6 pt inset from their headings and align on the left. Dispatcher status, a link to **Rules**, the registered rule count, and HTTP/HTTPS status are not shown. **Reload** and ⌘R refresh the menu.
   - To check profile images, add `"gaia_picture_file_name":"avatar.png"` to both profiles in the test `Local State`, and place `avatar.png` only in `Profile 1`. Click **Reload**. Both same-name rows should have images, one a person icon and one a circular picture. The default checkmark remains.
   - Close the menu and replace the image with an empty file of the same name. Reopen the menu. Both rows should show person icons without manually reloading.
   - Check that same-name profiles with different accounts show their account names. Give both the same account name and reload. Verify that the directory distinguishes the rows in Profiles and History. Right-click a row and choose **Copy Directory Name**.
2. Under **Settings** > **Rules**, the test configuration should show **2 of 2 enabled**. The **Profile** and **Directory** columns align, and the **Enabled** switch is left of the edit button. Default choices are **UI Test - Default** and **UI Test - Profile 1**. Under **Information**, check the version, build, PID, and location. Under **General**, check **Default Browser**. If the Release app is the default, the Debug app shows **Not set**. Unit tests cover cases where just HTTP or HTTPS is not set.
3. While the Release Dispatcher is running, **Dispatcher Debug** shows **Not running** under **Information** until `Junction Debug.app` is started. Close and reopen the Settings window from the menu. It returns to **Information**.
4. Under **General**, the login item and **Default Browser** each have an **Open System Settings** link with the same external-link icon. The two accessibility labels are identical. Click the lower link in the browser section by position and check **Default web browser** under **Desktop & Dock**. Return without changing it and verify the displayed default-browser status.
5. **Set Junction Debug as Default…** appears only if a scheme is not configured. **Open System Settings** remains available when configured. The default browser is not isolated by the test home, so do not change it during normal UI testing. Unit tests cover the target app and cancellation.

## Expected results

With the test configuration, enter `https://example.com/team/repo` in **URL Test** and read the result field's `AXValue`.

| Operation | Result `AXValue` |
|---|---|
| Enable both rules | `UI Test, Profile 1, Matched rule 1, example.com/team/*` |
| Disable the first rule | `UI Test, Default, Matched rule 2, example.com` |
| Disable both rules | `UI Test, Default, No match (default)` |

The table uses the English UI. When testing in Japanese, use the localized labels and the Japanese comma (U+3001) between fields in combined Accessibility values. With only the second rule enabled, verify that the count still shows two rules in total and one enabled.

Using `AXPress` on the **Enabled** switch may produce an `AttributeGraph: cycle detected` warning. Check whether a regular click reproduces it as well, and verify the switch value and routing result.

The last two cases use the same destination, so also check the matched rule number. To check the Chrome profile selected by an installed Debug build, follow [Dispatcher verification](../AGENTS.md#ui-verification).

Re-enable both rules. Use the first row's **…** menu and choose **Move Down**. The second row should show **Rule 1 matches first**, and the result should change to `Default`. Choose **Move Up** to restore the original order.

## Add a rule from a URL

Enable both rules in the test configuration and enter `https://example.com/team/repo?tab=files#section`.

1. Click **Add from This URL**. **Current test result** should be `Profile 1`. **Profile for the new rule** initially selects `Default`. The selected candidate is `example.com/team/repo/*` and omits the query and fragment.
2. Select `example.com/team/*`. A duplicate warning for Rule 1 appears, and **Add** becomes disabled.
3. Select `example.com/team/repo/*` again, choose `Default`, and click **Add Above Rule 1**. The entered URL remains unchanged. The result becomes `UI Test, Default, Matched rule 1, example.com/team/repo/*`.
4. The test `config.json` still contains two rules before saving. Click **Save**, reload, and verify there are three rules with the original two in their original order.

## Create a rule from history

Follow these steps only with both Debug apps running under the temporary home created below. Do not change the default browser.

1. Start Dispatcher with `--sample-history` as shown below. It adds only the supplied sample URLs to history and does not open Chrome. Keep the test `Preferences` files unchanged.
2. Confirm that the menu-bar **History** has no clear button. Click the whitespace at the right side of the top row. Its options should list **Open with Profile**, **UI Test (Default)**, **UI Test (Profile 1)**, and then **Add Rule…**.
3. Choose **Add Rule…**. The **Rules** tab opens. URL Test contains the full URL, including its query and fragment. The candidate `example.com/team/repo/*` is selected. Click **Cancel** and confirm the configuration file is unchanged.
4. In **URL Test**, open **History** and select the other row. Its URL goes into the field without opening the add-rule sheet. Check that no recording switch or clear action appears in **Rules**. Switch to **General**, click **Clear History…**, and choose **Cancel** in the inline prompt. Both entries and the test URL remain. Repeat and choose **Clear**. Check for **History cleared.** and an empty history in **Rules**.
5. Seed sample history again and turn off **Record History** under **General**. Without saving any rules, verify that history disappears from the menu and the History button disappears from URL Test. Turn recording on again and verify that history remains empty.

## Check history controls during recovery

With both Debug apps running, save a copy of the temporary `config.json`. Replace its contents with `{` and click **Reload** under **Rules**. Verify **Couldn’t Load Settings**. Clear the sample history under **General** and check that the file still contains only `{`. Restore the copy, reload, and check **No history yet.** under **Rules** > **History**.

Repeat with only `config.json.bak` present. Turn recording off under **General**. Verify the backup is unchanged and Junction Menu has not created a new configuration. Restore the test file and reload. The History button should be hidden until you turn recording on again. The old entries must stay gone.

## Check Quit Junction

Use only the temporary Debug apps. Note both PIDs under **Information**. With an unsaved rule change, choose **Quit Junction Debug** from the menu. Choose **Cancel** and check that both PIDs, the edited rule and sample history remain. Repeat and choose **Discard Changes**. Verify both processes exit and the saved file stays unchanged. The button can disappear during the accessibility action, so confirm the result by PID.

A Dispatcher under another path must stay running. With no matching Dispatcher, the menu should still quit. An external quit request to Menu alone should leave Dispatcher running so `make install` can stop and relaunch each process separately.

## Check first launch

Use a fresh temporary home from the setup below. Skip the step that writes `config.json` and leave Dispatcher closed. Open **Settings** → **Rules**. Verify that the list is empty, **Default** shows **UI Test - Default**, and **Save** is enabled. Close the window without editing. There should be no discard prompt and no configuration file.

Reopen **Rules**, add a rule for `example.com` using `Profile 1`, and check the match in **URL Test**. Click **Save** and reload. Verify that the rule persists and only `config.json` exists in the configuration directory.

## Check recovery messaging

In the temporary directory created by the setup below, move `config.json` to `config.json.bak` and reload settings. The recovery notice appears. Choose **Configuration File** > **Restore Previous Settings** and check the pre-save settings. Unknown-key validation and routing while settings are missing are covered by unit tests.

<details>
<summary>Launch a test Junction Menu separately from the installed app</summary>

The temporary apps share bundle IDs with those installed by `make install`. Target the test paths and PIDs explicitly. The temporary home isolates files but does not isolate system login items or default-browser registration.

Run from the repository root. This creates a test `config.json` and Chrome `Local State`, then launches Debug under a temporary home. Profile detection also needs a `Preferences` file in each directory. Coverage output is kept in the temporary directory.

```sh
(
  set -e
  work=$(mktemp -d /private/tmp/jc-ui.XXXXXX)
  echo "Test directory: $work"
  support="$work/home/Library/Application Support"
  chrome="$support/Google/Chrome"
  mkdir -p "$support/Junction Debug" "$chrome/Default" "$chrome/Profile 1"
  echo '{}' > "$chrome/Default/Preferences"
  echo '{}' > "$chrome/Profile 1/Preferences"
  cat > "$chrome/Local State" <<'JSON'
{"profile":{"info_cache":{"Default":{"name":"UI Test"},"Profile 1":{"name":"UI Test"}}}}
JSON
  cat > "$support/Junction Debug/config.json" <<'JSON'
{"defaultProfile":"Default","rules":[
  {"pattern":"example.com/team/*","profile":"Profile 1"},
  {"pattern":"example.com","profile":"Default"}
]}
JSON
  for scheme in Junction JunctionMenu; do
    xcodebuild -quiet -project Junction.xcodeproj -scheme "$scheme" \
      -configuration Debug -destination 'platform=macOS,arch=arm64' \
      -derivedDataPath "$work/DerivedData" build
  done
  open -n -g --env "CFFIXED_USER_HOME=$work/home" --env "LLVM_PROFILE_FILE=$work/%p.profraw" --stderr "$work/menu.log" \
    "$work/DerivedData/Build/Products/Debug/Junction Menu Debug.app" \
    --args -AppleLanguages '(en)'
)
```

Before editing, verify that the menu shows two **UI Test** profiles and that **Information** reports the Junction Menu Debug location under the test directory. Do not change login items or the default browser.

To also test Dispatcher, use the printed temporary directory as `work` and the same temporary home. Open **Information** again and verify **Dispatcher Debug** is **Running** and its PID and location match the test app.

```sh
open -n -g --env "CFFIXED_USER_HOME=$work/home" --env "LLVM_PROFILE_FILE=$work/%p.profraw" \
  "$work/DerivedData/Build/Products/Debug/Junction Debug.app" \
  --args --sample-history 'https://example.org/guide' 'https://example.com/team/repo?tab=files#section'
```

The `--sample-history` flag works only at Debug startup. URLs are added in argument order, so the final URL appears first. Arguments are visible in the process list, so use sample URLs only. To start with empty history, omit arguments after `--args`. The history-recording setting is respected during testing.

For Dispatcher, keep `--sample-history` as the first argument after `--args`. Its parser treats every remaining argument as a sample URL. To test in Japanese, launch Junction Menu again with `--args -AppleLanguages '(ja)'`. Do not add language arguments to the Dispatcher sample-history command.

URLs received after launch and links reopened from a profile are passed to Chrome as usual. Keep history-only checks separate from real routing checks.

After testing, use **Information** to verify the location and PID, quit only the test apps, and remove the temporary directory.

</details>
