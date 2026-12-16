import Link from "next/link";
import { ShieldCheck } from "@phosphor-icons/react/dist/ssr";
import { GOOGLE_DRIVE_SCOPES, LUMESTEAD_LINKS } from "@/lib/lumestead-facts";

export const metadata = {
  title: "Privacy Policy",
  description:
    "How Lumestead handles GitHub credentials, Google Drive OAuth scopes, local metadata caching, and media privacy.",
};

export default function PrivacyPage() {
  return (
    <div className="mx-auto max-w-4xl px-4 py-12 sm:px-6 lg:px-8 lg:py-16">
      <div className="inline-flex items-center gap-2 rounded-sm border border-sage/50 bg-moss/70 px-3 py-1 font-mono text-[11px] font-semibold uppercase tracking-[0.16em] text-sage">
        <ShieldCheck size={14} weight="bold" aria-hidden="true" />
        <span>Privacy Policy</span>
      </div>

      <h1 className="mt-4 text-3xl font-bold tracking-tight text-chalk sm:text-5xl">
        Lumestead Privacy Policy
      </h1>
      <p className="mt-3 font-mono text-xs text-ash">
        Applies to Lumestead native applications (app.lumestead.client on Windows 10/11 and Android) and this public product website.
      </p>

      <div className="mt-10 space-y-10 text-sm leading-relaxed text-ash sm:text-base">
        <section className="space-y-3 border-b border-chalk/15 pb-8">
          <h2 className="text-xl font-semibold text-chalk">
            1. Overview and Zero-Server Principle
          </h2>
          <p>
            Lumestead is a local, open-source client application for managing your own photos and videos stored in your personal GitHub repositories and Google Drive accounts. Lumestead does not operate media storage servers, does not sell user data, does not run advertising trackers, and has analytics telemetry disabled.
          </p>
          <p>
            On Windows and Android, Lumestead connects directly from your device to GitHub (`api.github.com`, `github.com`) and Google (`accounts.google.com`, `oauth2.googleapis.com`, `www.googleapis.com`). No user photos, videos, filenames, or OAuth tokens are transmitted to Lumestead developers or third-party servers.
          </p>
        </section>

        <section className="space-y-4 border-b border-chalk/15 pb-8">
          <h2 className="text-xl font-semibold text-chalk">
            2. Google Account & Google Drive API Data Handling
          </h2>
          <p>
            When you choose to connect one or more Google accounts on Windows or Android, Lumestead authenticates directly via OAuth 2.0 with PKCE (`127.0.0.1` loopback redirect on Windows; custom client redirect scheme on Android). Lumestead requests only the minimum scopes required to browse, view, organise, upload, and restore your Drive media:
          </p>

          <div className="space-y-3">
            {GOOGLE_DRIVE_SCOPES.map((item) => (
              <div
                key={item.scope}
                className="rounded-md border border-chalk/20 bg-surface p-4"
              >
                <p className="font-mono text-xs font-semibold text-sage">
                  {item.scope}
                </p>
                <p className="mt-1.5 text-sm text-ash">{item.purpose}</p>
              </div>
            ))}
          </div>

          <p>
            Lumestead requests `https://www.googleapis.com/auth/drive` instead of `drive.file` solely because users need to view and organise existing photo and video folders already stored in Google Drive, not just files created after installing Lumestead.
          </p>
          <p>
            Lumestead&apos;s use of information received from Google APIs adheres to the{" "}
            <strong className="text-chalk">Google API Services User Data Policy</strong>, including the Limited Use requirements. Google Drive data is used exclusively to display, search, upload, organise, and download your chosen media on your own device and is never used for AI model training, advertising, or third-party sharing.
          </p>
        </section>

        <section className="space-y-3 border-b border-chalk/15 pb-8">
          <h2 className="text-xl font-semibold text-chalk">
            3. Credential Storage and Account Isolation
          </h2>
          <p>
            OAuth access and refresh tokens are encrypted and persisted locally using your operating system&apos;s secure storage facility: Windows Credential Manager (DPAPI) on Windows and Android Keystore / `EncryptedSharedPreferences` on Android (`allowBackup="false"`, excluded from cloud device backups). Tokens are redacted from diagnostics and never written to URLs or plaintext logs.
          </p>
          <p>
            Multiple connected Google accounts and GitHub installations maintain completely isolated token keys and cache keys. Disconnecting an individual Google account removes its stored tokens and account metadata from your device without affecting other accounts or deleting remote files in Drive.
          </p>
        </section>

        <section className="space-y-3 border-b border-chalk/15 pb-8">
          <h2 className="text-xl font-semibold text-chalk">
            4. Local Index Cache and EXIF Privacy Protections
          </h2>
          <p>
            Lumestead maintains a local SQLite database (`lumestead_index.sqlite`) and bounded thumbnail disk cache on your device for offline browsing and instant FTS5 search. Original photo and video files remain inside your GitHub repositories or Google Drive and are not duplicated into SQLite.
          </p>
          <p>
            By default on native uploads, Lumestead strips GPS location EXIF tags from JPEG files losslessly before upload while preserving image pixels and camera settings. Non-JPEG formats display an explicit warning when GPS cannot be stripped losslessly. Selecting a public GitHub repository triggers a blocking warning reminding you that files in public repositories are world-readable.
          </p>
        </section>

        <section className="space-y-3 border-b border-chalk/15 pb-8">
          <h2 className="text-xl font-semibold text-chalk">
            5. Hosted Read-Only Web Preview Notice
          </h2>
          <p>
            If a separate read-only Hosted Web Preview deployment of the Lumestead Flutter client is operated, it supports read-only GitHub browsing or a public CC0 sample demo only, holds HTTP-only session cookies solely for that GitHub proxy, does not offer Google Drive connectivity, and caches zero media payloads on disk.
          </p>
          <p>
            This static product website itself does not use accounts, databases, cookies for tracking, or analytics scripts.
          </p>
        </section>

        <section className="space-y-3">
          <h2 className="text-xl font-semibold text-chalk">
            6. Data Deletion, Revocation & Contact
          </h2>
          <p>
            You can revoke Lumestead&apos;s access at any time from your Google Account Third-Party Access settings or GitHub App Installation settings (`github.com/settings/installations`), and clear all local cached tokens and SQLite rows inside <strong className="text-chalk">Settings</strong> in the app.
          </p>
          <p>
            For privacy questions, security disclosures, or support requests, visit the{" "}
            <Link href={LUMESTEAD_LINKS.supportRoute} className="font-medium text-sage hover:underline">
              Support page
            </Link>{" "}
            or open an issue on{" "}
            <a
              href={LUMESTEAD_LINKS.issues}
              target="_blank"
              rel="noopener noreferrer"
              className="font-medium text-sage hover:underline"
            >
              GitHub Issues
            </a>.
          </p>
        </section>
      </div>
    </div>
  );
}
