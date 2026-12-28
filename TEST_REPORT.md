# SnapDesk Test & Verification Report

**Build:** SnapDesk 1.0 (macOS 14.0+, Universal Binary `arm64` + `x86_64`)  
**Author:** Created by Prem  
**Test Plan:** `SnapDesk` (`SnapDeskTests` + `SnapDeskUITests`)  
**Result Summary:** **35 / 35 automated tests passed** (0 failed, 0 skipped, 0 expected failures)  
**Compiler Warnings:** **0 Swift compiler warnings** in `SnapDesk` app target (`arm64` + `x86_64`)

---

## 1. Automated Unit Tests (`SnapDeskTests` — 29 / 29 Passed)

### Phase 1 — Capture Core, Hotkeys & Permissions (`SnapDeskPhase1Tests`)
| Test | Status | Coverage |
| :--- | :--- | :--- |
| `coordinateConverterSingleDisplayRoundTrip()` | Passed | AppKit bottom-left to CoreGraphics/ScreenCaptureKit top-left rect conversion |
| `coordinateConverterMultiMonitorLocalRect()` | Passed | Secondary display coordinate mapping above/offset from primary screen |
| `normalizedRectHandlesNegativeDrag()` | Passed | Drag normalization regardless of drag direction |
| `lastAreaStorePersistsAndClears()` | Passed | Persistence of last captured region for Repeat Last Area |
| `keyShortcutFormattingAndModifiers()` | Passed | Carbon modifier mask conversion and human-readable shortcut glyphs |
| `hotkeyConflictDetectorFindsInternalAndSystemConflicts()` | Passed | Internal duplicate shortcut warnings and macOS system shortcut conflict detection (`⌘⇧4`) |
| `permissionExplanationsArePopulated()` | Passed | Permission rationale text for Screen Recording, Folder Access, and Login Items |
| `permissionDeniedErrorDetectionMatchesSCStreamUserDeclined()` | Passed | Maps `SCStreamError.userDeclined` (`-3801`) directly to the Permissions guide |

### Phase 2 — Editor, Irreversible Redaction & Metadata Hygiene (`EditorPhase2Tests`)
| Test | Status | Coverage |
| :--- | :--- | :--- |
| `undoRedoTracksAnnotationsAndBackground()` | Passed | Snapshot undo/redo stack across annotations and background style mutations |
| `blurAndPixelateAreIrreversibleInExportedPNG()` | Passed | Verifies redacted PNG pixel regions destroy original contrast/edges irreversibly |
| `exportedFilesStripAllMetadataAndContainNoCredit()` | Passed | Verifies PNG/JPEG exports strip EXIF/TIFF/IPTC/GPS metadata and contain no `"Created by Prem"` bytes |
| `cropResizeExpandAndBackgroundDimensions()` | Passed | Pixel dimension math for crop, resize, canvas expansion, and padding frame |

### Phase 3 — Pixel Tools & Contrast (`PixelToolsPhase3Tests`)
| Test | Status | Coverage |
| :--- | :--- | :--- |
| `colorConversionsHexRgbHsl()` | Passed | `HEX`, `RGB`, and `HSL` conversions from `PickedColor` |
| `wcagContrastRatios()` | Passed | WCAG 2.1 luminance and contrast ratio (`21:1` black/white), AA/AAA Normal & Large thresholds |
| `pixelMeasurementRightTriangleAndAngle()` | Passed | Width, height, Euclidean distance, and angle (`3-4-5` triangle) math |
| `pixelSamplerReadsExactPixelColor()` | Passed | Direct pixel sampling from `CGImage` bitmap buffers |

### Phase 4 — Scrolling Capture Stitcher (`ScrollingPhase4Tests`)
| Test | Status | Coverage |
| :--- | :--- | :--- |
| `imageStitchingEngineStitchesOverlappingFramesAndSkipsStationary()` | Passed | Overlap detection, stationary frame deduplication, and vertical height extension |
| `imageStitchingEngineRejectsMismatchedFrameSizes()` | Passed | Guard against combining slices with mismatched widths/dimensions |

### Phase 5 — Extras, Thumbnail Defaults, Step Numbers & Clipboard History (`ExtrasPhase5Tests`)
| Test | Status | Coverage |
| :--- | :--- | :--- |
| `filenameTemplateRendersTokensAndSanitizes()` | Passed | Token replacement (`{mode}`, `{width}`, `{height}`, `{n}`) and unsafe path character sanitization |
| `onDeviceOCRRecognizesText()` | Passed | Apple `Vision` (`VNRecognizeTextRequest`) offline text extraction |
| `onDeviceQRReadsPayload()` | Passed | Apple `Vision` (`VNDetectBarcodesRequest`) offline QR code decoding |
| `temporaryDragFileCreatesReadablePNG()` | Passed | Metadata-stripped temporary PNG file generation for drag-and-drop |
| `bookmarkResolutionHandlesStandardBookmark()` | Passed | Default folder bookmark resolution (`ExportService.resolveFolderBookmark`) & invalid data rejection |
| `launchAtLoginStatusDescriptionIsNonEmpty()` | Passed | `SMAppService.mainApp` status formatting |
| `autoCopyHelperWritesPNGAndPreferenceDefaultsMatchThumbnailWorkflow()` | Passed | Auto-copy, floating thumbnail workflow defaults, clipboard history default, and PNG clipboard write |
| `clipboardHistoryEnforcesRecentAndPinnedCapsAndDeduplicates()` | Passed | Enforces `15` recent / `5` pinned cap, rejects 6th pin, and SHA-256 deduplicates items |
| `clipboardHistoryStoresImageRemovesDiskAssetAndClearsRecent()` | Passed | Metadata-stripped PNG persistence, disk cleanup on delete, and `clearRecent()` preserving pinned items |
| `clipboardHistoryIgnoresConcealedPasswordManagerTypes()` | Passed | Filters out `org.nspasteboard.ConcealedType` sensitive clipboard entries |
| `editorStepNumbersTelemetryHexAndImageOverlay()` | Passed | Step Number counter controls, live hover `#HEX` telemetry, and image overlay insertion |

---

## 2. Automated UI Tests (`SnapDeskUITests` — 6 / 6 Passed)

Launched via dedicated `XCUIApplication` test hooks (`--uitest-about`, `--uitest-settings`, `--uitest-permissions`, `--uitest-editor`, `--uitest-pixeltools`, `--uitest-clipboard`):

| Test | Status | Verified UI Elements |
| :--- | :--- | :--- |
| `aboutWindowShowsAppTitleAndCredit()` | Passed | `"SnapDesk"` title and `"Created by Prem"` credit in About window |
| `settingsWindowShowsAllTabs()` | Passed | `General`, `Export`, `Hotkeys`, `Permissions`, `Security` tabs & zero-network guarantee text |
| `permissionsWindowExplainsScreenRecording()` | Passed | Clear explanation of Screen Recording, Folder Access, and Launch at Login |
| `editorWindowShowsToolsAndBackgroundControls()` | Passed | Shottr-style top bar (`Copy`, `Save…`, `Pin`, `Clipboard History`, `Undo`, `Redo`, `OCR`, `QR`), Step Numbers (`editor-tool-stepNumber`), Blur/Pixelate/Crop/Arrow tools, and Wallpaper & Frame controls |
| `clipboardHistoryWindowShowsOfflineLimitsAndControls()` | Passed | Clipboard History window header, `Clear Recent` button, and offline/password-manager safety footer |
| `colorAndContrastWindowShowsWCAGBadges()` | Passed | `HEX`/`RGB`/`HSL` readouts and WCAG `AA`/`AAA` pass/fail badges |

---

## 3. Security, Build & Packaging Verification

| Check | Status | Details |
| :--- | :--- | :--- |
| **Network Code Audit** | Passed | `XcodeGrep` returned `0` matches for `URLSession`, `NWConnection`, `CFHTTP`, `WebKit`, `WKWebView`, `SFSafari`, `NSURLConnection`, `CFSocket` under `SnapDesk/`. |
| **Credit Placement Audit** | Passed | `"Created by Prem"` verified in `MenuBarMenuView.swift`, `AboutView.swift`, `SettingsView.swift`, `README.md`, `USER_GUIDE.md`, and `Packaging/welcome.html`; absent from `ExportRenderer.swift` and exported images. |
| **Universal Release Binary** | Passed | `lipo -info` confirmed `x86_64 arm64` in `SnapDesk.app/Contents/MacOS/SnapDesk`. |
| **App Icon & Resources** | Passed | Verified `AppIcon.icns` and `Assets.car` bundled inside `SnapDesk.app/Contents/Resources`. |
| **Sandbox & Entitlements** | Passed | `codesign -d --entitlements :-` confirmed `com.apple.security.app-sandbox = true`, `com.apple.security.files.user-selected.read-write = true`, and zero network entitlements. *(Local ad-hoc builds include Xcode's `get-task-allow`; distribution signing with `DEVELOPER_ID_APP` omits it.)* |
| **Installer Package (`.pkg`)** | Passed (Local) | `./scripts/build_and_package.sh --skip-notarize` succeeded (exit `0`) and produced `build/SnapDesk-1.0.pkg`. |

---

## 4. Not Tested Automatically (Requires Manual / Credentialed Verification)

The following items were **not tested** in headless CI/Xcode test runs and require interactive verification on target macOS hardware or Apple Developer signing credentials (see [`MANUAL_TEST_CHECKLIST.md`](MANUAL_TEST_CHECKLIST.md)):

| Area | Reason Not Automated | Manual Verification Reference |
| :--- | :--- | :--- |
| **Live Screen Recording TCC Prompt** | macOS TCC prompts cannot be clicked inside a sandboxed UI test runner. | [`MANUAL_TEST_CHECKLIST.md`](MANUAL_TEST_CHECKLIST.md#1-permissions--sandbox-verification) |
| **Cross-App Global Hotkeys (`RegisterEventHotKey`)** | Verifying focus switching and system shortcut interception across third-party apps requires an interactive desktop session. | [`MANUAL_TEST_CHECKLIST.md`](MANUAL_TEST_CHECKLIST.md#2-global-hotkeys--conflict-warnings) |
| **Multi-Monitor Retina + Non-Retina Display Capture** | Requires two physical displays connected with mixed scaling factors. | [`MANUAL_TEST_CHECKLIST.md`](MANUAL_TEST_CHECKLIST.md#3-multiple-monitors--mixed-scaling) |
| **Live Guided Scrolling Capture (`SCStream`)** | Real-time trackpad/mouse scrolling over live Safari/Notes windows requires human scroll input. | [`MANUAL_TEST_CHECKLIST.md`](MANUAL_TEST_CHECKLIST.md#4-guided-scrolling-capture) |
| **Developer ID Signing & Apple Notarization** | Ran `./scripts/build_and_package.sh --skip-notarize` because Developer ID certificates, `APPLE_TEAM_ID`, and `NOTARY_PROFILE` keychain credentials are not configured in this offline environment (`Status: no signature` on `.pkg`). | Run `./scripts/build_and_package.sh` with `APPLE_TEAM_ID`, `DEVELOPER_ID_APP`, `DEVELOPER_ID_INSTALLER`, and `NOTARY_PROFILE` exported. |
