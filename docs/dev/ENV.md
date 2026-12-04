# Environment Variables & Secrets (`docs/dev/ENV.md`)

See [env/README.md](../../env/README.md) and [.env.example](../../.env.example).

## Public Client Config vs Secrets

| File | Tracked in Git? | Contents |
| --- | --- | --- |
| `env/flutter.official.json` | Yes | Public `LUMESTEAD_APP_NAME`, `LUMESTEAD_BUNDLE_ID`, official `LUMESTEAD_GITHUB_CLIENT_ID`, `LUMESTEAD_GITHUB_APP_SLUG` (zero secrets) |
| `env/flutter.local.json` | No (gitignored) | Developer/self-hoster `--dart-define-from-file` overrides (public Client ID / slug / local broker URL only) |
| `.env.local` | No (gitignored) | Secrets + `LUMESTEAD_LIVE_USER_TOKEN` / `LUMESTEAD_TEST_GITHUB_TOKEN` |
| `env/web_auth.local.env` | No (gitignored) | `services/web_auth` runtime secrets (`GITHUB_CLIENT_SECRET`, `SESSION_COOKIE_SECRET`, PEM/App ID) |

## Secret Hygiene Check

`tools/secret_scan.py --history` runs locally in `.\tools\bootstrap.ps1 check` and in `.github/workflows/ci.yml` over every commit in Git history.
