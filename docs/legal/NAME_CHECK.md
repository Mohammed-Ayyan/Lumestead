# Brand & Domain Conflict Audit (`NAME_CHECK.md`)

> **Disclaimer:** Engineering conflict screening conducted on **2026-12-04** via [tools/name_check.py](../../tools/name_check.py) (RDAP `.com/.app/.dev/.io`, GitHub user/org & repo search, `pub.dev`, `npm`, Apple iTunes Search API) plus Google Play, company/product web search, and linguistic screening. **This is not legal advice or formal trademark clearance.**

---

## Candidate Screening Matrix (15 Candidates)

Already rejected prior to screening (not re-tested): the initial provisional codename, `Stillkeep`, `Halation`, `Lumivault`, `Memora` / `Mnemora`, `Calotype`, `Silverroll`.

| Candidate | `.com` | `.app` | `.dev` | `.io` | GitHub User/Org | GitHub Exact Repos | `pub.dev` | `npm` | Apple App Store (iTunes) | Google Play & Company / Product Web Hits | Linguistic / Spelling Notes | Verdict |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **Aperline** | `200` | `404` | `404` | `404` | `200` (taken) | `0` | `free` | `free` | `0` | Active Paris AI video studio (`aperline.studio`) | Clean, smooth | Reject (studio & GH taken) |
| **Kepsora** | `200` | `404` | `404` | `404` | `200` (taken) | `0` | `free` | `free` | `0` | Active AI construction platform (`kepsora.com`) | Clean; close to `-ora` | Reject (company & GH taken) |
| **Stillhaven** | `200` | `404` | `404` | `404` | `200` (taken) | `3` | `free` | `free` | `2` (*StillHaven*, *Stillhaven: Grief Journal*) | Private video platform (`stillhaven.io`) | Clean English compound | Reject (video & store conflict) |
| **Rollhaven** | `200` | `404` | `404` | `404` | `404` (free) | `2` | `free` | `free` | `0` | Rollhaven Skating Center (`rollhaven.com`), crypto (`rollhaven.cc`) | Clean | Reject (active businesses & repos) |
| **Framestead** | `200` | `404` | `404` | `404` | `404` (free) | `0` | `free` | `free` | `0` | **Trademark-risk flag:** `Framestead Enterprises, L.P.` (`framestead.com`, Texas home builder); Google Play game *Farmsteads* | Clear photography fit; `.com` live | Runner-up (trademark-risk flag) |
| **Lumestead** | `200` | `404` | `404` | `404` | `404` (free) | `0` | `free` | `free` | `0` | Zero SaaS/Play hits; tiny Etsy printable-games shop (`LumesteadWorks`); archaic Scots word (*loom-stead*) | Easy to spell (`Lume` + `stead`), warm photographic/archival feel, no negative meanings in major languages | **Selected Winner** |
| **Photostead** | `200` | `404` | `404` | `404` | `404` (free) | `1` | `free` | `free` | `1` (*Photostead [Photo & Video]*) | Existing self-hosted photo library (`photostead.com`) | Direct competitor | Reject (direct collision) |
| **Heliora** | `200` | `200` | `200` | `404` | `200` (taken) | `10` | `free` | `free` | `3` (*Heliora: Sun Path Tracker*, *Sun Position Heliora*, *Helioraslots*) | Existing photographer sun-tracker (`heliora.app`) | Pronounceable | Reject (multi-platform collision) |
| **Emulsa** | `200` | `404` | `404` | `404` | `404` (free) | `3` | `free` | `free` | `2` (*EMULSA. Reusapp.*, *Emulsa: Retro Film Camera [Photo & Video]*) | Google Play *Emulsa: Retro Film Camera* + municipal utility apps | Film-emulsion evocative | Reject (direct photo app collision) |
| **Contactry** | `200` | `404` | `404` | `404` | `404` (free) | `1` | `free` | `free` | `0` | Active SaaS (`contactry.se`) | Sounds CRM/contacts-oriented | Reject (SaaS collision & off-brand) |
| **Baryta** *(added)* | `200` | `200` | `404` | `404` | `200` (taken) | `1` | `free` | `free` | `0` | Classic silver-gelatin fiber photo paper term; `.app` taken | Generic photography paper noun | Reject (`.app`/GH taken, descriptive) |
| **Proofwell** *(added)* | `200` | `200` | `404` | `404` | `200` (taken) | `2` | `free` | `free` | `1` (*Sourdough Tracker: Proofwell*) | Review platform (`proofwell.io`) | Clean | Reject (`.app`/SaaS/store collision) |
| **Lenswell** *(added)* | `200` | `200` | `404` | `404` | `200` (taken) | `0` | `free` | `free` | `0` | Photography agency (`lenswell.co`) | Clean | Reject (`.app`/GH/agency collision) |
| **Frameark** *(added)* | `200` | `404` | `404` | `404` | `404` (free) | `0` | `free` | `free` | `0` | Shutterstock video creator (`FrameArc`), Etsy laser vectors; Google Play *The Framework App* | Slight spelling ambiguity (`Frameark` vs `FrameArc` / `Framework`) | Runner-up |
| **Keepshelf** *(added)* | `200` | `200` | `404` | `404` | `404` (free) | `0` | `free` | `free` | `1` (*Keepshelf: Scrapbook & Clips*) | Google Play app *KeepShelf* | Clean | Reject (iOS/Android & `.app` collision) |

---

## Selection Rationale: **Lumestead**

1. **Zero software, registry, or app-store collisions:** `github.com/lumestead` returns `404` (`free`), zero exact GitHub repositories match `lumestead`, both `pub.dev` and `npm` are uncontested (`free`), and Apple App Store and Google Play searches return zero photo/video/storage apps.
2. **Domain posture:** `.app`, `.dev`, and `.io` return RDAP `404` (likely available for registration); `.com` returns RDAP `200` (held without an active HTTPS web server; TLS handshake fails with curl exit `35`). Target primary domains: `lumestead.app` / `lumestead.dev`.
3. **Web & linguistic clarity:** The only live reference found is a small unrelated Etsy digital printables shop (`LumesteadWorks` selling mystery games and craft patterns) and an archaic Scots term (*loom-stead*). No negative slang or profanity found across major languages.
4. **Product fit:** Evokes **light (*lume*)** and a **self-owned sanctuary (*stead*)**, matching *"Your memories. Your storage. Your rules."* and the quiet editorial Apple-Photos-meets-craft aesthetic without sounding like another `-ora` AI app.
5. **Derived identifiers applied in codebase:**
   - App / Display Name: `Lumestead`
   - Dart package name: `lumestead`
   - Bundle / Application ID: `app.lumestead.client`
   - Env / Dart-define prefix: `LUMESTEAD_*`
   - Repo metadata folder: `.lumestead/` (`lumestead.library.v1` / `lumestead.album.v1`)
   - Cookie prefix (`services/web_auth`): `lumestead_session`

---

## Required Human Trademark Clearance (Before Public Launch)

Automated domain and registry screening is **not** legal clearance. Before commercial distribution or store publication, a human or IP counsel must search Nice Classes **9** (downloadable software/mobile apps), **42** (hosted web/SaaS), and **39** (digital media storage) across:

1. **IP India (Controller General of Patents, Designs and Trade Marks):** `https://tmrsearch.ipindia.gov.in/`
2. **USPTO (Trademark Search):** `https://tmsearch.uspto.gov/`
3. **EUIPO TMview (EU & international marks):** `https://www.tmdn.org/tmview/`
4. **WIPO Global Brand Database (Madrid System):** `https://branddb.wipo.int/`
