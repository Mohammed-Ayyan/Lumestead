# Lumestead Hosting & Infrastructure Costs (`COSTS.md`)

Last verified: **2026-12-05** (limits verified directly against official host documentation).

> **Core cost design:** Installed **Windows** and **Android** apps communicate directly with GitHub (`api.github.com` / `raw.githubusercontent.com`) and store all user media in the user's own GitHub repositories—requiring **\$0 in Lumestead backend infrastructure**. Only the optional hosted read-only Web Preview and custom domain incur external hosting costs.

---

## 1. What Costs Money (and What Costs \$0)

| Component | Purpose | Ongoing Cost | Notes |
| --- | --- | --- | --- |
| **Native Apps (Windows, Android)** | Direct GitHub API + media sync | **\$0 / month** | Zero calls to any Lumestead server (`native_no_lumestead_backend_test.dart`). |
| **User Media Storage** | Photos, videos, `.lumestead/` metadata | **\$0 (to Lumestead)** | Stored inside each user's own GitHub repositories. |
| **"Try the demo" Web Mode** | Public CC0 `lumestead-demo-photos` preview | **\$0 proxy egress** | Browser reads `api.github.com` & `raw.githubusercontent.com` directly via CORS; `web_auth` serves 0 image bytes. |
| **Static Web Bundle Hosting** | Serves Flutter Web (`--wasm` / JS, ~15–25 MB) | **\$0 free tier** | Fits well within GitHub Pages or Cloudflare Pages free tiers. |
| **Read-Only `web_auth` Proxy Host** | OAuth cookie exchange + private-repo proxy for **"Sign in with GitHub"** | **\$0 free tier → ~\$5–7/mo paid** | Capped by `DEMO_MONTHLY_BYTES` (default **10 GB/mo**), daily IP/user caps, `5 MiB` max image size, and zero caching. |
| **Custom Domain** | E.g. `lumestead.<tld>` DNS & registration | **~\$10–\$20 / year** | Domain registrar fee only; TLS certificates are free (Let's Encrypt / host-managed). Optional if using `*.pages.dev` or `*.github.io`. |

---

## 2. Verified Free-Tier Limits Across Hosts (Checked 2026-12-05)

### Option A — Static Frontend: GitHub Pages + Dynamic Proxy Elsewhere
- **Source:** Official GitHub Pages documentation (`docs.github.com/en/pages/getting-started-with-github-pages/about-github-pages#usage-limits`)
- **Free-tier limits:**
  - **100 GB / month** soft bandwidth limit
  - **1 GB** published site size limit
  - **10 builds / hour** soft limit, **10-minute** deployment timeout
  - Public repositories only on GitHub Free plans
  - **Static HTML/CSS/JS only:** Cannot execute Node (`services/web_auth`), so only **"Try the demo"** works without an external `web_auth` host, and setting custom `Cross-Origin-Embedder-Policy` / `Content-Security-Policy` headers requires a reverse proxy (e.g., Cloudflare in front).

### Option B — Static Frontend + Serverless Proxy: Cloudflare Pages + Workers (Recommended Zero-Fixed-Cost Split)
- **Source:** Official Cloudflare Pages & Workers Free-plan documentation (`developers.cloudflare.com/pages/platform/limits/`, `developers.cloudflare.com/workers/platform/pricing/`)
- **Free-tier limits (Pages):**
  - **Unlimited static requests & static bandwidth** (subject to Self-Serve Subscription Agreement restrictions against serving primarily bulk video/file-sharing traffic)
  - **20,000 files max** per site, **25 MiB max** per single file
  - **500 builds / month**
  - Custom `_headers` file supports full `CSP`, `COOP: same-origin`, and `COEP: credentialless` for WASM + direct GitHub CORS.
- **Free-tier limits (Workers, if porting/deploying `web_auth` edge logic):**
  - **100,000 requests / day**, **10 ms CPU time / invocation**, **128 MB** isolate memory, **\$0 egress fees**
  - Note: Stateful monthly counter persistence across restarts requires an external KV/Durable Object store rather than local JSON (`USAGE_STATE_PATH`), whereas the Node container keeps `usage_state.json` on disk.

### Option C — Node Container Host for `services/web_auth`: Render Free Web Service
- **Source:** Official Render Free-tier documentation (`render.com/docs/free`)
- **Free-tier limits:**
  - **5 GB / month** outbound bandwidth across workspace on Free plan (overages **\$0.15/GB** if a card is attached; service suspends when free limit is exhausted without card)
  - **750 free instance hours / month** (512 MB RAM, `< 1` shared CPU)
  - Spins down after **15 minutes** of inactivity (~50–60 second cold start on wake)
  - **Important caveat:** Free web services have **ephemeral disk**—mounted persistent disks require upgrading to a paid instance (starting ~\$7/month), and free Postgres instances expire after 30 days. Set `DEMO_MONTHLY_BYTES=4294967296` (4 GB) if running inside Render's 5 GB workspace cap.

### Option D — Persistent Node Container Host: Fly.io
- **Source:** Official Fly.io pricing documentation (`fly.io/docs/about/pricing/`)
- **Limits & billing model:**
  - Not a permanent zero-card free tier: requires adding a credit card after 7 days; accounts receive up to **\$5 / month** in usage credit before billing.
  - Up to **3 `shared-cpu-1x` 256 MB machines** and **5 GB persistent volumes** can hold `USAGE_STATE_PATH=/data/usage_state.json` across restarts.
  - Continuous runtime (`~\$2.19/mo` per 256 MB machine) plus metered outbound egress (**~\$0.02/GB** North America/Europe, **~\$0.04/GB** Asia) count against the monthly credit, meaning the default **10 GB/month** `DEMO_MONTHLY_BYTES` proxy cap stays well under \$5/month even if exhausted.

---

## 3. Hard Cost-Control Guardrails Built into `services/web_auth`

1. **`DEMO_MONTHLY_BYTES`** (default `10737418240` = **10 GB / calendar month**):
   - Tracked atomically in `USAGE_STATE_PATH` (`usage_state.json`) across server restarts and reset automatically on UTC calendar month rollover (`YYYY-MM`).
   - At **80%**: emits `X-Lumestead-Budget-Notice: warning-80pct` and renders an in-app download/upgrade notice.
   - At **100%**: blocks `/auth/login`, `/api/github/*`, and `/api/media/*` with HTTP `503 monthly_budget_exceeded` and the page `"Demo limit reached this month. Download the app"` linking to desktop/Android downloads—while **"Try the demo"** stays working with **0 proxy bytes**.
2. **Per-IP & Per-User Daily Quotas:** `PREVIEW_DAILY_IP_BYTES` (`500 MiB/day`) and `PREVIEW_DAILY_USER_BYTES` (`250 MiB/day`) prevent single-client exhaustion.
3. **Max Single-Object Size & Zero Media Caching:** `PREVIEW_MAX_THUMB_BYTES` (`5 MiB`) rejects oversized blobs with HTTP `413`; all proxied responses send `Cache-Control: no-store, no-cache, must-revalidate, private` + `Pragma: no-cache`.
