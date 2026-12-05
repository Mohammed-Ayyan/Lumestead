# Lumestead Threat Model & Security Architecture (`SECURITY.md`)

Last updated: **2026-12-04**

---

## 1. Protected Assets

1. **User GitHub OAuth / GitHub App tokens** (`access_token` `ghu_...`, `refresh_token` `ghr_...`, `client_secret` on `services/web_auth`).
2. **User media & EXIF metadata** (including sensitive GPS coordinates, timestamps, and camera serial numbers).
3. **Repository integrity** (commit history, branch refs, `.lumestead/` album/favourite metadata).
4. **Local device & browser environment** (Drift SQLite index, OS disk cache, browser DOM/origin).

## 2. Threat Actors

- **Passive network / log observers:** Local log files, crash reports, shared screenshots, CI logs.
- **Malicious or compromised repositories:** Untrusted public/shared GitHub repositories containing path-traversal strings, polyglot files, crafted EXIF headers, oversized trees, or SVG scripts.
- **Web attackers:** XSS, CSRF, open-redirect, or SSRF attackers targeting `services/web_auth` or the hosted Flutter web preview.
- **Malicious third-party apps / phishing:** Device-flow phishing attempts or local credential theft.

## 3. Abuse Cases & Test-Mapped Mitigations

| ID | Threat / Abuse Case | Mitigation | Verification / Automated Test |
| --- | --- | --- | --- |
| **T1** | **Token leakage in logs, URLs, crash reports, or errors** | All HTTP/app logs pass through `SensitiveRedactor` stripping `ghu_`, `ghr_`, `ghp_`, `github_pat_`, `Bearer` tokens, and `access_token=` query params. Never pass tokens in query strings. | `test/security/redactor_test.dart` (verifies token patterns never appear in formatted logs or failure strings) |
| **T2** | **Insecure local token storage** | Native tokens stored strictly in OS secure facilities via `flutter_secure_storage` v11 (Windows Credential Manager, Android Keystore `minSdk 24`; iOS not planned). Hosted web uses HTTP-only `Secure` `SameSite=Lax` cookies; JS has zero token access. | Integration adapter tests + `services/web_auth` cookie header tests |
| **T3** | **Accidental public exposure of private photos & EXIF GPS** | Lumestead never alters repository visibility. Selecting a `public` repository displays a blocking security gate warning that files and EXIF location are world-readable, requiring explicit user confirmation. Uploads default to **Strip EXIF GPS**. | Widget test for public-repo blocking gate + EXIF stripper unit test |
| **T4** | **SSRF & bandwidth abuse via Hosted Preview proxy** | `services/web_auth` media proxy validates every upstream target against a strict host allow-list (`api.github.com`, `raw.githubusercontent.com`, `objects.githubusercontent.com`), rejects private/loopback IP ranges and arbitrary URLs, caches **zero** media (`Cache-Control: no-store, no-cache, must-revalidate, private`), and enforces `DEMO_MONTHLY_BYTES` (10 GB default, 80% warning / 100% hard cutoff persisted across restarts), per-IP & per-user daily quotas, and max image size. Public demo mode fetches CC0 images directly from GitHub (`lumestead-demo-photos`) with 0 proxy bytes. | `services/web_auth/test/security.test.mjs` (`5/5`) |
| **T5** | **CSRF & Open Redirect in Web Auth** | Server-side OAuth enforces cryptographic `state` bound to signed cookie, PKCE (`S256`), strict `ALLOWED_WEB_ORIGIN` redirect allow-list, and origin check on state-changing `POST /auth/logout`. | `services/web_auth` auth flow tests |
| **T6** | **XSS & Malicious SVG/HTML Rendering** | Hosted web serves strict Content-Security-Policy (`default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; object-src 'none'`). SVG/HTML files in repositories are never rendered as active DOM/WebView documents. | CSP header test + media-type allow-list unit test |
| **T7** | **Malicious Repository Contents (Path Traversal, Polyglot, Zip-Bomb)** | Every repo path is normalized and validated against `..`, null bytes, and leading slashes. Image decoders enforce max pixel dimensions (`100 MP`) and byte caps (`100 MiB`) before full allocation. Corrupt EXIF parsers catch and isolate failures per item. | `test/security/path_and_media_validation_test.dart` |
| **T8** | **Accidental Mass Deletion or History Corruption** | Destructive operations show exact file paths, require explicit confirmation, and enforce a configurable mass-delete cap (`> 25` items requires typed confirmation). Force-push (`force: true`) is forbidden in code. | `test/security/delete_guard_test.dart` |
| **T9** | **Rate-Limit & Secondary Abuse Throttling** | Conditional `If-None-Match` ETags on tree/metadata reads, bounded concurrency (`max 4` concurrent requests), exponential backoff + jitter honouring `Retry-After` and `X-RateLimit-Reset`. | `test/data/rate_limit_backoff_test.dart` |
| **T10** | **Device-Flow Phishing** | Explicit display of `github.com/login/device` and user code inside app; user must trigger browser launch deliberately. | Onboarding device-flow widget test |
| **T11** | **Unintended native calls to Lumestead servers** | Native builds (Windows, Android) never depend on or contact `services/web_auth` or any Lumestead backend (`AppConfig.authBrokerUrl` returns `''` unless `kIsWeb && isHostedPreviewMode`; providers skip broker paths on native). All native network traffic goes strictly to `github.com` / `api.github.com` / `raw.githubusercontent.com` / `objects.githubusercontent.com`. | `test/security/native_no_lumestead_backend_test.dart` (static `lib/` URL scan + native `ProviderContainer` runtime check; enforced in CI) |

## 4. GitHub Terms & Acceptable Use Summary

Per GitHub's Terms of Service and Acceptable Use Policies (reviewed 2026-12-04):
- GitHub repositories are intended for collaborative software/project hosting, not as general-purpose high-bandwidth CDNs or unbounded media backups.
- Regular Git enforces a **100 MiB per-file hard limit**, **2 GB per push**, and recommends keeping repositories **under 1–5 GB** (`< 10 GB` `.git`).
- **Git history retention:** Deleting a file from a branch creates a new commit; the previous blob remains reachable in Git history. Lumestead states this plainly before deletion and **never** rewrites history (`git filter-repo` / force-push) automatically.
