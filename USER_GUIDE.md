# SnapDesk User Guide

**Created by Prem**

Welcome to **SnapDesk**, a fast, private macOS screenshot, clipboard history, and visual annotation toolkit designed for macOS 14 Sonoma and later.

---

## 1. Getting Started & Permissions

SnapDesk runs cleanly in the background in your macOS menu bar (`LSUIElement`, no Dock icon when idle) with two icons: the **viewfinder** icon for captures & tools, and the **paperclip** icon for instant CopyClip-style clipboard history with rich image thumbnail previews.

- **Screen Recording Permission:** Required only when taking screenshots or guided scrolling captures. Click **Permissions…** in the SnapDesk menu to inspect status or open **System Settings → Privacy & Security → Screen Recording**.
- **Folder Access:** Requested only when you choose a Default Save Folder or open/save files.
- **Launch at Login (Automatic):** Registered automatically on launch via macOS `SMAppService` so SnapDesk starts in the background after a Mac restart (toggle anytime under **Settings & Hotkeys… → General → Startup**).

---

## 2. Capturing Screenshots & Floating Thumbnail Card

Open the SnapDesk menu bar icon or press your configured global hotkeys:

| Action | Default Shortcut | Behavior |
| :--- | :--- | :--- |
| **Capture Area** | `⌥⇧4` | Drag across any monitor to capture a custom region (`Esc` cancels). |
| **Capture Window** | `⌥⇧W` | Hover over any window and click to capture it cleanly. |
| **Capture Full Screen** | `⌥⇧3` | Captures the display under your mouse pointer. |
| **Repeat Last Area** | `⌥⇧R` | Immediately re-captures your most recent area selection. |
| **Delayed Capture** | `⌥⇧D` | Shows a `3s / 5s / 10s` countdown HUD before capturing the active display. |
| **Scrolling Capture (Guided)** | `⌥⇧S` | Select a region, then **scroll down slowly** with your trackpad or mouse wheel while SnapDesk stitches slices live. Click **Finish** when done. |
| **Screen Color Picker** | `⌥⇧C` | Opens the Color & Contrast window and launches the system screen sampler. |

### Post-Capture Workflow
- By default, SnapDesk **copies the screenshot to your clipboard automatically** and presents a sleek **Floating Thumbnail Card** with quick icons for **Edit** (pencil), **Copy**, **Save**, **OCR**, and **Pin**, plus drag-and-drop PNG export and `×` dismiss.
- The **Editor window does not open automatically** after a screenshot—click the **Edit (`pencil`)** icon on the floating card whenever you want to annotate or inspect.
- Clicking **Copy**, **Save**, **OCR**, **Edit**, or **Pin** on the floating card immediately performs the action and dismisses the card from your screen.
- Prefer jumping straight into the Editor? Enable **Open full editor immediately after capture** in **Settings & Hotkeys… → General**.

### Using `⌘⇧4` Like Shottr / Customizing Global Hotkeys
- By default SnapDesk uses **`⌥⇧4`** for Area Capture so it doesn't collide with macOS's built-in **`⌘⇧4`** screenshot tool.
- To use **`⌘⇧4`** (or **`⌘4`**) in SnapDesk: open **System Settings → Keyboard → Keyboard Shortcuts → Screenshots**, uncheck the macOS screenshot shortcuts, then open **SnapDesk → Settings & Hotkeys… → Hotkeys**, click **Capture Area**, and press **`⌘⇧4`**.

---

## 3. Editing & Annotating

Click the **Edit** (`pencil`) icon on the floating thumbnail card to open the **SnapDesk Editor**:

- **Top Toolbar:** Left actions (**Copy**, **Copy & Close**, **Save…**, **Pin**, **Clipboard History**), center icon-first tool strip, **`…`** menu (**Copy & Close**, **Resize**, **Expand Canvas**, **Add Image Overlay**, **Rulers**), **OCR**, **QR**, **Undo / Redo**, live **`#HEX` (`Tab` to copy)**, **Image size**, and **Zoom**.
- **Drawing Tools:** Select (`cursor`), Arrow, Line, Rectangle, Ellipse, Freehand, Highlighter, Text (click canvas to enter text), and **Step Numbers (`1, 2, 3…`)** with counter/reset controls in the inspector.
- **Redaction & Callouts:**
  - **Blur / Pixelate / Erase:** Drag over sensitive text, tokens, or objects. These redactions are **irreversibly flattened** into pixels upon export.
  - **Spotlight:** Highlights your selected region while dimming the rest of the image.
  - **Magnifier:** Draws a zoomed circular lens over details.
- **Wallpaper & Frame:** Enable **Wallpaper & Frame** in the right inspector to apply gradient backgrounds, padding, rounded corners, and drop shadows.
- **Keyboard Shortcuts:** `⌘Z` / `⇧⌘Z` to undo/redo, **`Tab`** to copy the live pixel `#HEX`, `⌘C` to copy edits, `⌘↩` for **Copy & Close**, and `⌘S` to save.

---

## 4. Offline Clipboard History (Separate Menu Bar Popover + Editor)

Access **Clipboard History** effortlessly from its **dedicated paperclip (`paperclip`) menu bar icon** (just like CopyClip), as well as from the **Editor toolbar** and main menu:

- **Visual Image Previews & 1-Click Copy Popover:** Click the paperclip icon in the menu bar to open a dark floating popover displaying your **Pinned (up to 5)** and **Recent (up to 15)** text snippets and **rich visual screenshot thumbnail cards**. Click any card (or press `⌘1`–`⌘9`) to copy it directly to your clipboard and close the popover.
- **Search, Pin & Open in Editor:** Filter clips live in the search bar, click the **Pin** button on any card, or open a card's **`…`** menu to **Copy**, **Open in Editor** (for screenshots), **Pin/Unpin**, or **Delete**. Use **Clear all → Search & Manage Clipboard…** for the full dedicated window.
- **Overlay in Editor:** Inside the Editor's **Clipboard History** popover, click the **Overlay** button on any stored image to stamp it onto your current screenshot.
- **Privacy:** Password-manager concealed/transient copies are ignored, stored images have metadata stripped, and all history remains 100% offline inside SnapDesk's sandboxed Application Support container.

---

## 5. Pixel Tools, OCR, QR Codes, Pinning & Exporting

- **Live Hover Color & Contrast Checker:** Move across the canvas for live `#HEX` telemetry (press **`Tab`** to copy), or use **Color Picker** / **Screen Pick** for `HEX`, `RGB`, `HSL`, and **WCAG 2.1 AA / AAA** contrast checks.
- **Pixel Rulers & Measurement:** Toggle **Pixel Rulers** in the **`…`** or Zoom menu, or drag with the **Pixel Ruler** tool to measure `W × H px`, distance, and angle.
- **OCR (`text`) & QR / Barcode:** Click **OCR** or **QR** in the Editor (or **OCR** on the floating thumbnail) to extract text/payloads on-device to your clipboard.
- **Pin Floating Window:** Click **Pin** to float a screenshot above all windows with hover opacity control and drag-and-drop.
- **Filename Templates & Default Folder:** Configure under **Settings & Hotkeys… → Export** (`{date}`, `{time}`, `{datetime}`, `{mode}`, `{width}`, `{height}`, `{n}`).
