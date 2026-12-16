import Link from "next/link";
import { ArrowUpRight, GithubLogo, ShieldCheck } from "@phosphor-icons/react/dist/ssr";
import { LUMESTEAD_LINKS } from "@/lib/lumestead-facts";

export function SiteFooter() {
  return (
    <footer className="border-t border-chalk/15 bg-obsidian">
      <div className="mx-auto max-w-7xl px-4 py-14 sm:px-6 lg:px-8">
        <div className="grid grid-cols-1 gap-10 md:grid-cols-12">
          <div className="md:col-span-5">
            <Link href="/" className="inline-flex items-center gap-3 text-chalk">
              <img
                src="/lumestead-mark.svg"
                alt=""
                width={32}
                height={32}
                className="h-8 w-8 rounded-md border border-chalk/20"
              />
              <span className="text-lg font-semibold tracking-tight">Lumestead</span>
            </Link>
            <p className="mt-4 max-w-sm text-sm leading-relaxed text-ash">
              Your memories. Your storage. Your rules. Open-source desktop and Android photo management backed directly by your own GitHub repositories and Google Drive accounts.
            </p>
            <div className="mt-5 inline-flex items-center gap-2 rounded-sm border border-sage/40 bg-moss/60 px-3 py-1.5 text-xs font-medium text-sage">
              <ShieldCheck size={16} weight="bold" aria-hidden="true" />
              <span>Zero telemetry and zero Lumestead media servers</span>
            </div>
          </div>

          <div className="grid grid-cols-2 gap-8 sm:grid-cols-3 md:col-span-7">
            <div>
              <h2 className="text-sm font-semibold text-chalk">Product</h2>
              <ul className="mt-3 space-y-2.5 text-sm">
                <li>
                  <Link href="/" className="text-ash hover:text-sage">
                    Overview
                  </Link>
                </li>
                <li>
                  <Link href="/downloads" className="text-ash hover:text-sage">
                    Download Centre
                  </Link>
                </li>
                <li>
                  <Link href="/about" className="text-ash hover:text-sage">
                    Philosophy & Architecture
                  </Link>
                </li>
              </ul>
            </div>

            <div>
              <h2 className="text-sm font-semibold text-chalk">Trust & Help</h2>
              <ul className="mt-3 space-y-2.5 text-sm">
                <li>
                  <Link href="/privacy" className="text-ash hover:text-sage">
                    Privacy Policy
                  </Link>
                </li>
                <li>
                  <Link href="/support" className="text-ash hover:text-sage">
                    Support & FAQ
                  </Link>
                </li>
                <li>
                  <a
                    href={LUMESTEAD_LINKS.issues}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="inline-flex items-center gap-1 text-ash hover:text-sage"
                  >
                    <span>Report an Issue</span>
                    <ArrowUpRight size={13} aria-hidden="true" />
                  </a>
                </li>
              </ul>
            </div>

            <div>
              <h2 className="text-sm font-semibold text-chalk">Open Source</h2>
              <ul className="mt-3 space-y-2.5 text-sm">
                <li>
                  <a
                    href={LUMESTEAD_LINKS.repo}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="inline-flex items-center gap-1.5 text-ash hover:text-sage"
                  >
                    <GithubLogo size={15} weight="bold" aria-hidden="true" />
                    <span>Source Code</span>
                  </a>
                </li>
                <li>
                  <a
                    href={LUMESTEAD_LINKS.releases}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="inline-flex items-center gap-1 text-ash hover:text-sage"
                  >
                    <span>GitHub Releases</span>
                    <ArrowUpRight size={13} aria-hidden="true" />
                  </a>
                </li>
              </ul>
            </div>
          </div>
        </div>

        <div className="mt-12 flex flex-col gap-3 border-t border-chalk/10 pt-6 text-xs text-ash sm:flex-row sm:items-center sm:justify-between">
          <p>Lumestead Open-Source Contributors. Native targets: Windows 10/11 (x64) and Android (API 24+).</p>
          <p className="font-mono text-ash/90">Package ID: app.lumestead.client</p>
        </div>
      </div>
    </footer>
  );
}
