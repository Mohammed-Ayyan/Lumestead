import Link from "next/link";
import { ArrowUpRight, Info } from "@phosphor-icons/react/dist/ssr";
import { DownloadsInteractive } from "@/components/DownloadsInteractive";
import { LUMESTEAD_LINKS, RELEASE_METADATA } from "@/lib/lumestead-facts";

export const metadata = {
  title: "Download Centre",
  description:
    "Download Lumestead for Windows 10/11 (x64) and Android (API 24+), or build directly from source.",
};

export default function DownloadsPage() {
  return (
    <div className="mx-auto max-w-7xl px-4 py-12 sm:px-6 lg:px-8 lg:py-16">
      <div className="max-w-3xl">
        <p className="inline-block rounded-sm border border-sage/50 bg-moss/70 px-3 py-1 font-mono text-[11px] font-semibold uppercase tracking-[0.16em] text-sage">
          Native Releases
        </p>
        <h1 className="mt-4 text-3xl font-bold tracking-tight text-chalk sm:text-5xl">
          Download Lumestead
        </h1>
        <p className="mt-4 text-base leading-relaxed text-ash">
          Get native Windows and Android packages directly from GitHub Releases or compile locally from source. There are zero subscriptions and no hosted media account required.
        </p>
      </div>

      <div className="mt-8 grid grid-cols-1 gap-5 rounded-lg border border-chalk/20 bg-surface p-5 sm:grid-cols-2 lg:grid-cols-4">
        <div className="min-w-0">
          <span className="font-mono text-xs text-ash">App Package Version</span>
          <p className="mt-1 font-mono text-base font-semibold text-chalk">
            {RELEASE_METADATA.appVersion}
          </p>
        </div>
        <div className="min-w-0">
          <span className="font-mono text-xs text-ash">Installer Spec</span>
          <p className="mt-1 font-mono text-base font-semibold text-chalk">
            {RELEASE_METADATA.installerVersion}
          </p>
        </div>
        <div className="min-w-0">
          <span className="font-mono text-xs text-ash">Android Package ID</span>
          <p className="mt-1 break-words font-mono text-base font-semibold text-sage">
            {RELEASE_METADATA.packageId}
          </p>
        </div>
        <div className="flex min-w-0 flex-col">
          <span className="font-mono text-xs text-ash">Official Releases</span>
          <a
            href={LUMESTEAD_LINKS.releases}
            target="_blank"
            rel="noopener noreferrer"
            className="mt-1 inline-flex items-center gap-1 font-mono text-sm font-semibold text-sage hover:underline"
          >
            <span>GitHub Releases</span>
            <ArrowUpRight size={14} weight="bold" aria-hidden="true" />
          </a>
        </div>
      </div>

      <div className="mt-8">
        <DownloadsInteractive />
      </div>

      <div className="mt-8 rounded-lg border border-chalk/20 bg-surface p-6">
        <div className="flex items-start gap-3">
          <Info size={20} weight="bold" className="mt-0.5 shrink-0 text-sage" aria-hidden="true" />
          <div className="space-y-2 text-sm text-ash">
            <h2 className="font-semibold text-chalk">Platform Scope & Verification Note</h2>
            <p>
              Supported native platforms are <strong className="text-chalk">Windows 10/11 (x64)</strong> and <strong className="text-chalk">Android 7.0+ (API 24+)</strong>. iOS builds are currently not planned.
            </p>
            <p>
              If no published release tag appears on GitHub yet, use the <strong className="text-chalk">Build From Source</strong> tab above with your Flutter {RELEASE_METADATA.flutterSdk} toolchain, or follow setup instructions in{" "}
              <Link href={LUMESTEAD_LINKS.supportRoute} className="font-medium text-sage hover:underline">
                Support & Troubleshooting
              </Link>.
            </p>
          </div>
        </div>
      </div>
    </div>
  );
}
