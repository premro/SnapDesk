# SnapDesk Manual Verification Checklist

Automated unit and UI tests validate core logic, irreversible redaction, metadata stripping, stitching math, OCR/QR decoding, and UI views. Use this manual checklist to verify OS-level behaviors requiring live user interaction and hardware displays.

---

## 1. Permissions & Sandbox Verification
- [ ] Launch `SnapDesk.app` on a clean macOS user account (or after `tccutil reset ScreenCapture com.prem.SnapDesk`).
- [ ] Verify no permission prompt appears on initial launch before attempting a capture.
- [ ] Trigger **Capture Area** from the menu bar; verify SnapDesk displays its **Permissions Guide** explaining Screen Recording.
- [ ] Click **Request Access** / **Open System Settings**, grant Screen Recording, relaunch if prompted by macOS, and confirm captures succeed.
- [ ] Verify in **Activity Monitor → View → Columns → Sandbox** that `SnapDesk` reports `Yes`.
- [ ] Run `codesign -d --entitlements - SnapDesk.app` and confirm `com.apple.security.app-sandbox` is true and no network entitlements exist.

## 2. Global Hotkeys & Conflict Warnings
- [ ] Open **Settings & Hotkeys… → Hotkeys**.
- [ ] Press `⌘⇧4` in **Capture Area** recorder; confirm orange warning appears: *"Conflicts with macOS shortcut (Save picture of selected area as file)."*
- [ ] Assign the same shortcut to **Capture Area** and **Capture Window**; confirm orange duplicate warning appears.
- [ ] Click **Reset to Defaults** and switch focus to another app (e.g., TextEdit or Finder).
- [ ] Press `⌥⇧4` from the other app; confirm SnapDesk area selection overlay activates globally.
- [ ] Press `⌥⇧W` (Window), `⌥⇧3` (Full Screen), `⌥⇧R` (Repeat Last Area), `⌥⇧D` (Delayed), `⌥⇧S` (Scrolling), and `⌥⇧C` (Color Picker).

## 3. Multiple Monitors & Mixed Scaling
- [ ] Connect at least two displays (e.g., built-in Retina display + external 1080p/4K monitor, arranged left/right or above/below).
- [ ] Trigger **Capture Area**; confirm darkened overlay covers **every** display simultaneously and `Esc` dismisses all overlays.
- [ ] Drag an area on the secondary display; verify captured pixel dimensions match `(width_pt × backingScaleFactor) × (height_pt × backingScaleFactor)` and the exact region is captured without Y-axis inversion.
- [ ] Trigger **Capture Window** and move the pointer across monitors; verify cyan highlight tracks windows accurately on both displays.
- [ ] Move the mouse pointer to the secondary monitor and trigger **Capture Full Screen** and **Delayed Capture**; verify the active display under the cursor is captured.

## 4. Guided Scrolling Capture
- [ ] Open a long webpage or document (e.g., Safari or Notes).
- [ ] Trigger **Scrolling Capture (Guided)** (`⌥⇧S`) and select the scrollable content area (avoiding fixed sidebars if desired).
- [ ] Confirm the floating **Guided Scrolling Capture** HUD appears without overlapping the captured content unnecessarily.
- [ ] Scroll slowly downward with trackpad or mouse wheel; confirm slice count and pixel height increment in real time.
- [ ] Click **Finish & Edit**; verify the Editor opens with a cleanly stitched tall screenshot free of duplicate headers or cut-off lines.
- [ ] Repeat and click **Cancel**; verify stream stops cleanly and no temporary capture remains.

## 5. Extras, Thumbnail Card, Clipboard Menu & Installer Verification
- [ ] Take a capture and confirm the **Floating Thumbnail Card** appears bottom-right, drags cleanly via the card header, drags PNG out to Finder/Notes, and **dismisses immediately from screen** when clicking **Copy**, **Save**, **OCR**, **Pin**, or **Edit**.
- [ ] Inside the Editor, test **Copy (`⌘C`)** vs **Copy & Close (`⌘↩`)**, **Step Numbers (`1, 2, 3…`)**, hover over pixels to see the live **`#HEX`** readout update, and press **`Tab`** to copy `#HEX`.
- [ ] Click the dedicated **paperclip (`paperclip`) Clipboard icon** in the macOS menu bar: click any item (or press `⌘1`–`⌘9`) to copy it to the clipboard and close the menu, test **Pin / Unpin Item** (max 5 pinned, 15 recent), test **Open Image in Editor**, and verify password-manager concealed copies are ignored.
- [ ] Pin a screenshot from the Editor (**Pin**); verify floating window stays on top across Spaces, hover opacity slider works, and dragging out drops a PNG into Finder.
- [ ] Configure a **Default Save Folder** in Settings → Export, click **Save…** in Editor, quit and relaunch SnapDesk, and verify saving again writes directly to that folder using the configured filename template.
- [ ] Toggle **Launch SnapDesk at Login** in Settings → General and confirm SnapDesk appears in **System Settings → General → Login Items**.
- [ ] Open `SnapDesk.pkg`, verify the Installer Welcome screen displays **"Created by Prem"**, install to `/Applications`, and launch SnapDesk.
