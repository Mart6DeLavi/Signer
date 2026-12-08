# TrackSign

TrackSign is a small native macOS app for signing PDF documents. Open a PDF, drag a rectangle where the signature belongs, draw with the trackpad, and save a new PDF. It is written in Swift 6 with SwiftUI and AppKit, uses PDFKit for all document and coordinate handling, and runs entirely locally. There are no accounts, network requests, or third-party PDF libraries.

## Requirements

- macOS 13 Ventura or newer
- Xcode 16 or newer (Swift 6 language mode)
- No Apple Developer account is needed to build or run a local copy

## Features

- Open any standard PDF with `NSOpenPanel`; multi-page navigation and zoom
- Select, move, and resize a signing area directly on the page
- Dedicated signature window with smooth Bézier strokes, undo, clear, and stroke-width control
- Preview the signature inside the selected area before committing it
- Insert signatures as vector PDF ink annotations, so text and images on the original pages stay untouched
- Save through `NSSavePanel`; overwriting the original requires explicit confirmation
- Light and dark appearance, native controls, keyboard shortcuts (`⌘O`, `⌘S`, `⌘Z` in the signature window)

## Usage

1. Click **Open PDF** and choose a document. **Select Area** is enabled automatically when the document opens.
2. Drag a rectangle on the page. Drag the rectangle to move it, or use its handles to resize it. Press Escape to clear the selection. If you turned **Select Area** off, click it to edit the selection again.
3. Click **Draw Signature**. Draw with one continuous press-and-drag on the trackpad. Adjust **Stroke**, use **Undo** or **Clear**, then click **Apply Signature**.
4. The signature appears as a preview inside the selected rectangle. Move or resize the selection if needed, then click **Apply**. **Discard** removes the preview. **Undo Signature** removes the last applied signature.
5. Click **Save PDF**. The suggested name is `<original>-signed.pdf`. If you choose the original file, TrackSign asks before replacing it.

## Trackpad drawing: what macOS allows

TrackSign uses AppKit mouse events (`mouseDown`, `mouseDragged`, `mouseUp`) for drawing. On a MacBook, moving one finger across the trackpad moves the pointer, and pressing down produces a continuous drag, so the resulting strokes follow the finger smoothly.

macOS does **not** expose raw, absolute finger positions from the built-in indirect trackpad through public APIs. `NSEvent` touch methods (`touchesMatchingPhase:inView:`, `allTouches`, etc.) report direct-touch input, not the ordinary trackpad surface. Reading raw multitouch frames would require the private `MultitouchSupport` framework, which is unsuitable for a distributable app. TrackSign therefore uses the supported trackpad-as-pointer model and says so in the signature window instead of pretending to offer direct touch capture.

## PDF coordinate handling

The selection is stored in PDF page coordinates (`SignatureArea(pageIndex:rect:)`). Screen-to-page and page-to-screen conversions use PDFKit's own APIs:

- `PDFView.convert(_:to: page:)`
- `PDFView.convert(_:from: page:)`
- `PDFView.page(for:nearest:)`

This lets PDFKit account for zoom, scrolling, the visible page, page rotation, and differing page sizes. The selection is clipped to the page's displayed box. The pure geometry is aspect-fit, clamping, and page-rotation compensation, covered by unit tests.

Signatures are added as `.ink` annotations. The annotation bounds are the aspect-fitted rectangle inside the selection, centered, so the drawing is never stretched. Annotation paths are scaled from the signature's ink bounds into annotation space.

PDFKit rotates annotations together with a rotated page. On pages with a 90° or 270° `/Rotate` value, TrackSign swaps the fitting dimensions and counter-rotates the stroke paths so the signature still appears upright in the selected screen rectangle. The rotation case is covered by unit tests and by rendering checks.

## Project structure

```
TrackSign/
  App/            TrackSignApp.swift, AppDelegate.swift
  Views/          MainWindowView, PDFViewerView, ToolbarView, SignatureWindowView,
                  SignatureCanvasView, SignatureWindowController
  ViewModels/     PDFViewModel, SignatureViewModel
  Services/       PDFService, SignatureService, ExportService
  Models/         Signature, SignatureArea
  Utilities/      PDFCoordinateConverter, DrawingUtilities
  Resources/      Assets.xcassets
TrackSignTests/   coordinate, PDF service, and signature rendering tests
TrackSign.xcodeproj
codemagic.yaml
```

`PDFViewerView` wraps `PDFKit.PDFView` in an `NSViewRepresentable` and places a transparent `SelectionOverlayView` on top. The overlay handles selection editing only while Select Area or a preview is active; otherwise PDFKit receives mouse input for text selection and scrolling.

## Build locally

```bash
xcodebuild \
  -project TrackSign.xcodeproj \
  -scheme TrackSign \
  -configuration Release \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO \
  build

open build/Build/Products/Release/TrackSign.app
```

Or open `TrackSign.xcodeproj` in Xcode, select the TrackSign scheme, and press Run. The project uses the "Sign to Run Locally" identity, so no development team is required.

The Release configuration builds a universal binary when both architectures are requested:

```bash
xcodebuild \
  -project TrackSign.xcodeproj \
  -scheme TrackSign \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -derivedDataPath build \
  ARCHS="arm64 x86_64" \
  ONLY_ACTIVE_ARCH=NO \
  CODE_SIGNING_ALLOWED=NO \
  build
```

Verify with `lipo -info build/Build/Products/Release/TrackSign.app/Contents/MacOS/TrackSign`.

## Tests

```bash
xcodebuild test \
  -project TrackSign.xcodeproj \
  -scheme TrackSign \
  -destination 'platform=macOS' \
  CODE_SIGNING_ALLOWED=NO
```

The suite covers:

- Aspect-fit scaling and centering
- Selection clamping, including negative and out-of-bounds rectangles
- Page-rotation compensation: swapped quarter-turn fitting and rotated stroke points
- Ink annotation creation, type, bounds, path count, and centering inside the selection
- Rejection of empty signatures and unusably small selections
- Removing an applied signature
- Export and reopen: page count, rotations, page sizes, untouched pages, annotation bounds and paths
- Transparent signature rendering and bounds including stroke width

## Codemagic CI/CD

The repository includes `codemagic.yaml` for a macOS M2 build machine.

1. Add the repository in Codemagic and let it detect `codemagic.yaml`.
2. For GitHub Releases publishing, create a GitHub personal access token with repository write access and add it in Codemagic as a secret environment variable named `GITHUB_TOKEN`.
3. A push to `master` runs tests, builds the universal Release app, verifies both architectures with `lipo`, and uploads:
   - `TrackSign-macOS.zip`
   - `TrackSign-macOS.zip.sha256`
4. A `v*` tag build does the same and publishes a GitHub Release with the ZIP and checksum through `gh release create`:

```bash
git tag v1.0.0
git push origin v1.0.0
```

Codemagic's GitHub release step runs only for builds triggered by a tag. Branch builds stop after uploading artifacts.

## Distribution and Gatekeeper

TrackSign is distributed unsigned and is **not notarized**. There is no Apple Developer ID signature. A downloaded build is quarantined by macOS and Gatekeeper will block a normal double-click on first launch. Users will see a warning such as “Apple could not verify TrackSign is free of malware”. This is expected and must not be described as warning-free.

To open it:

1. In Finder, Control-click (or right-click) `TrackSign.app`, choose **Open**, then confirm **Open** in the dialog.
2. If macOS still blocks it, open **System Settings → Privacy & Security**, find the TrackSign message, and choose **Open Anyway**, then confirm.
3. Advanced users who trust the download source can remove the quarantine flag:

```bash
xattr -dr com.apple.quarantine /Applications/TrackSign.app
```

Only the ZIP and its SHA-256 checksum from the release page should be distributed.

## Limitations

- Password-protected PDFs are not supported; unlock them in Preview first.
- Signatures are stored as PDF ink annotations. Preview, Acrobat, and browsers display them, but a viewer that ignores annotations will not show the signature. TrackSign deliberately does not flatten the page, because flattening would rasterize the page and alter original content.
- Direct raw finger tracking on the built-in trackpad is unavailable through public macOS APIs, as described above.
- The app is unsigned and unnotarized, so first launch requires the manual Gatekeeper steps.
- No app icon is bundled beyond the system default; the asset catalog only defines the accent color.

## Privacy

TrackSign processes files entirely on the Mac. It has no networking code, analytics, telemetry, cloud storage, authentication, or external services.
