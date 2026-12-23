---
name: macos-ui-testing
description: Operate native macOS app interfaces to reproduce behavior and verify changes. Use for SwiftUI or AppKit windows, menu bar apps, text entry, dragging, and visual layout checks. Web pages and iOS simulators are out of scope.
---

# Verifying macOS app interfaces

Before interacting, identify the input, expected change, and where to check it. Read the initial state, then compare it with the observed result. When multiple routes can lead to the same destination, verify both the destination and which route was selected.

## Choose evidence for the question

| Check | How to verify |
|---|---|
| Input, selection, result, navigation | Re-read values, selection state, and windows through Accessibility (AX). If updates take time, set a deadline and wait for the result. |
| Clicks, shortcuts, dragging | Use the actual input path. Verify the responding control, destination, and resulting row order. |
| Alignment, clipping, overlap, highlighting | Capture and inspect the target window. When comparing, keep its size, scale, data, and scroll position consistent. |
| Saving, restart, external integration | Verify where the requested effect appears, such as the test data destination, the screen after reload, or the state of an integrated app. |

## Keep the target scoped

- Prefer the project's run instructions and existing verification tools. For display-only checks, read state without editing. Use sample data and a test destination for edits, and confirm the target before interacting.
- Separate processes may still share defaults, login items, Keychain, or external services. Confirm that the request covers any change or transmission of real data.
- When production and test builds share a bundle ID, verify the actual app path and PID. Read the PID again after restarting. A menu bar app can be running without any windows.

## Use AX from Swift

Use the [included helper](scripts/ax.swift) from this skill directory with an already-running app. Paths, PIDs, roles, identifiers, and values below are examples. Adapt them to the target and the `tree` output.

```sh
app="/path/to/Example.app"
xcrun swift scripts/ax.swift "$app"                    # Running PID matching this path
pid=12345
xcrun swift scripts/ax.swift "$app" "$pid" tree       # Window roles and identifiers
xcrun swift scripts/ax.swift "$app" "$pid" read AXStaticText id=result
xcrun swift scripts/ax.swift "$app" "$pid" set AXTextField id=entry 'sample text'
xcrun swift scripts/ax.swift "$app" "$pid" press AXButton 'label=Apply'
xcrun swift scripts/ax.swift "$app" "$pid" expect AXStaticText id=result 'Result sample text'
```

- `id=` exactly matches `AXIdentifier`. `label=` exactly matches `AXTitle` or `AXDescription`. Use `only` when there is just one element with that role. Narrow the target if multiple elements match. When there is no unique ID, use a temporary script to select one using its parent, such as the edit button in the row containing a particular name.
- `read` prints the target's `AXValue`. `expect` retries reads until an exact match, then fails on timeout. For example, check a string-valued label with `expect AXStaticText any 'Operation complete'`. If the same text appears in multiple locations, identify the relevant location.
- Inspect the status item through `"$pid" --status tree` to read `AXExtrasMenuBar`. If it is the only item, open it with `"$pid" --status press AXMenuBarItem only`, then inspect the open panel with a regular `tree`. If focus changes close it, read its open state immediately before continuing with the panel. For a regular `tree`, when `AXWindows` is empty the helper checks `AXFocusedWindow` from the same PID. If the panel is missing, read `--status tree` again. If neither tree exposes it, inspect an image or use an app-specific method.
- `"$pid" windows` returns on-screen window IDs and sizes for that PID. Identify the target, then capture only that window with `screencapture -x -o -l "$window_id" "$work/window.png"`. Keep sensitive data out of input and screenshots.

## Actual input paths and failure handling

`press` invokes `AXPress`. `set` changes the text input's `AXValue`. To test pointer hit-testing or keyboard events, use a tool that sends actual input or a temporary Swift script using `CGEvent`.

- Calculate click and drag coordinates from `AXPosition` and `AXSize`. Immediately verify element ownership at both ends with `AXUIElementCopyElementAtPosition` and `AXUIElementGetPid`. Stop if another window overlaps. A drag sends press, movement through intermediate points, and release. Never leave a button pressed.
- Check focus before sending keys. When possible, send events with `postToPid`. After a timeout, inspect dialogs and changed values before deciding whether to retry. Never blindly repeat a save or submission.
- If permission is unavailable, check Accessibility and Screen Recording permissions for the app running the verification. Mark unavailable observations as unverified and state what other evidence supports the result.

Close test processes and remove temporary files. In reports, distinguish actions, expected and observed values, screenshot observations, and anything left unverified.
