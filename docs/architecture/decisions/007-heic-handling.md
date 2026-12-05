# ADR-007: HEIC / HEIF Image Decoding & Compatibility Strategy

- **Status:** Proposed (Awaiting human approval — **not implemented yet**)
- **Date:** 2026-12-05

## Context

`PureDartMediaDecoder` (`lib/platform/media_decoder/pure_dart_media_decoder.dart`) currently detects HEIF/HEIC ISO BMFF containers (`ftypheic`, `ftypheix`, `ftypmif1`) safely without crashing and surfaces an explicit OS-codec fallback notice (**"Download original"**). Unlike JPEG/PNG/WebP/GIF, HEIC payloads inside the container are compressed with **HEVC (H.265)** and are not decoded inline by pure-Dart `package:image`.

This ADR evaluates the three implementation paths across Lumestead's supported targets (**Windows 10/11**, **Android API 24+**, and **read-only Hosted Web Preview**; **iOS is not planned** per scope).

---

## Options Evaluated

### Option (a) — Keep the "Download original" fallback (with optional future OS-codec hook only)
Lumestead continues indexing HEIC files, parsing container dimensions/EXIF where readable without pixel decode, and displaying an explicit fallback card (`"Download original"`) on platforms lacking a native HEIC decoder (plus opt-in future wiring of Android API 28+ `ImageDecoder` / Windows WIC only when the OS already provides the codec).

- **Licensing & Patents:** **Zero LGPL-3.0 obligations**; **zero bundled HEVC software decoder distribution**, avoiding MPEG LA / Access Advance HEVC patent-pool liability on Lumestead binaries. Windows relies on Microsoft's own WIC + Store *HEIF Image Extensions* / *HEVC Video Extensions*; Android 9+ (`API 28+`) provides `android.graphics.ImageDecoder` + `MediaCodec` cleared by the device OEM.
- **Windows / Android / Web support:** Windows requires user/OEM Store extensions for local viewing after download; Android API 28+ natively supports HEIC once OS-hooked or via external viewer; Web browsers (Chrome/Edge/Firefox) still lack inline HEIC support and show `"Download original"`.
- **Binary size & maintenance:** **0 MB added**; zero C/C++ NDK/MSVC native build dependencies; bit-exact originals preserved untouched in Git.

### Option (b) — Bundle a HEIC decoder via Dart FFI (`libheif` + `libde265`)
Compile `strukturag/libheif` paired with `libde265` (software HEVC decoder) into native `.dll` (Windows x64) and `.so` (`armeabi-v7a`, `arm64-v8a`, `x86_64` Android) libraries, calling into them via `dart:ffi`.

- **Licensing & Patents:**
  - `libheif` is licensed under **LGPL-3.0**. Using it alongside an Apache-2.0 app requires compiling and shipping it strictly as a **dynamically linked shared library** (`.dll` / `.so`) so end users can replace/relink `libheif`—static linking triggers full LGPL-3.0 distribution terms.
  - **Major legal/patent blocker (`Rule A8`):** Distributing `libde265` embeds a software **HEVC (H.265)** decoder directly inside downloadable binaries, exposing distributors to HEVC patent-pool royalties (Access Advance, MPEG LA, Velos Media) unless cleared by legal counsel or capped within specific pool exemptions.
- **Windows / Android support:** Works offline on Windows 10/11 and Android API 24+ regardless of Microsoft Store extensions; Web WASM would require shipping an additional `libheif-js` WASM binary (~1–2 MB) and still carry HEVC patent ambiguity.
- **Binary size & maintenance:** Adds ~4–8 MB per Android ABI / Windows DLL, CMake + Android NDK cross-compilation CI burden, and native heap/sandbox attack surface for untrusted remote `.heic` files (`SECURITY.md` T7).

### Option (c) — Convert to JPEG on upload while keeping the original
On native upload of any `.heic` file, keep the untouched `.heic` in the user's repository *and* generate/commit a companion JPEG (or `WebP` preview under `.lumestead/`) so Windows, Android, and Web can display it universally.

- **Licensing & Patents:** Still has a **chicken-and-egg gap on Windows**: converting `.heic -> .jpg` during a Windows desktop upload *itself* requires decoding the HEIC payload first (meaning Windows either fails without Store HEVC extensions OR forces Option (b)'s `libheif`/`libde265` risk!). Works without `libde265` *only* when uploaded from Android API 28+ (`ImageDecoder`).
- **Storage & Git behaviour:** Breaks the `"1 uploaded file = 1 clean repo file"` expectation if writing companion `.jpg` files beside originals, increases Git repository size and transfer bandwidth (`~20–50%` per photo if storing full JPEGs, or ~30 KB if using ADR-003 `512px` `.lumestead/thumbs/<sha>.webp` previews), and provides **no solution** for pre-existing `.heic` files already sitting in a Git repository.

---

## Comparison Matrix

| Criterion | (a) Keep `"Download original"` fallback | (b) `libheif` + `libde265` FFI | (c) Convert to JPEG on upload + keep original |
| --- | --- | --- | --- |
| **OSS Licence Compatibility** | Clean (Apache-2.0) | LGPL-3.0 dynamic `.dll`/`.so` required | Clean on Android 28+; blocked on stock Windows |
| **HEVC Patent Risk** | **None** (zero bundled codec) | **High / needs legal clearance** (`libde265`) | None on Android OEM codec; blocked on Windows |
| **Windows 10/11 Support** | Fallback card (opens external player if OS has Store codec) | Universal inline preview | Fails to decode during Windows upload unless (b) or Store codec is present |
| **Android (API 24+)** | Fallback now; OEM `ImageDecoder` possible on API 28+ later | Universal inline preview | Works on API 28+ uploads only |
| **Hosted Web Preview** | Honest fallback card | Extra ~2 MB WASM + patent risk | Viewable if companion JPEG/WebP exists |
| **Pre-existing Repo HEICs** | Handled consistently | Decoded on demand | **Unaddressed** (not uploaded via Lumestead) |
| **Repo & Binary Bloat** | **Zero** | **+4–8 MB/ABI** + NDK build | **Duplicates bytes** in user's Git repo |

---

## Recommendation

**Recommend Option (a) — Keep the `"Download original"` fallback** (unchanged for current release, awaiting human approval before any code change):
1. It keeps Lumestead **100% clear of LGPL-3.0 relinking requirements and HEVC/H.265 patent-pool exposure**, adds **zero binary bloat**, and never duplicates files in user Git repositories.
2. If future demand warrants inline HEIC viewing without external codecs, Option (a) evolves cleanly within `MediaDecoderAdapter` by adding **strictly OS-provided** decoders later (Android `API 28+` `ImageDecoder` and Windows `WIC` when the host already has the extension), while leaving `"Download original"` intact whenever the OS lacks HEVC.
