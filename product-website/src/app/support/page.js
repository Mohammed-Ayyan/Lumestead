import Link from "next/link";
import { ArrowUpRight, Bug, GithubLogo, Wrench } from "@phosphor-icons/react/dist/ssr";
import { SupportFaqInteractive } from "@/components/SupportFaqInteractive";
import { LUMESTEAD_LINKS } from "@/lib/lumestead-facts";

export const metadata = {
  title: "Support & Troubleshooting",
  description:
    "Setup help, frequently asked questions, Windows SmartScreen steps, Google Drive OAuth notes, and issue reporting for Lumestead.",
};

export default function SupportPage() {
  return (
    <div className="mx-auto max-w-5xl px-4 py-12 sm:px-6 lg:px-8 lg:py-16">
      <div className="max-w-3xl">
        <p className="inline-block rounded-sm border border-sage/50 bg-moss/70 px-3 py-1 font-mono text-[11px] font-semibold uppercase tracking-[0.16em] text-sage">
          Help & Diagnostics
        </p>
        <h1 className="mt-4 text-3xl font-bold tracking-tight text-chalk sm:text-5xl">
          Support & Troubleshooting
        </h1>
        <p className="mt-4 text-base leading-relaxed text-ash">
          Answers covering Windows installation, GitHub App permissions, Google Drive OAuth setup, and upload limits.
        </p>
      </div>

      <div className="mt-8 grid grid-cols-1 gap-5 md:grid-cols-2">
        <a
          href={LUMESTEAD_LINKS.issues}
          target="_blank"
          rel="noopener noreferrer"
          className="brutal-panel group rounded-lg p-6 transition-transform hover:-translate-y-0.5"
        >
          <div className="flex items-center justify-between text-sage">
            <Bug size={24} weight="duotone" aria-hidden="true" />
            <ArrowUpRight size={18} aria-hidden="true" />
          </div>
          <h2 className="mt-4 text-lg font-semibold text-chalk group-hover:text-sage">
            Open an Issue on GitHub
          </h2>
          <p className="mt-2 text-sm text-ash">
            Report bugs on Windows or Android with your OS version and redacted log output. Never paste OAuth tokens into issue reports.
          </p>
        </a>

        <Link
          href={LUMESTEAD_LINKS.downloadsRoute}
          className="brutal-panel group rounded-lg p-6 transition-transform hover:-translate-y-0.5"
        >
          <div className="flex items-center justify-between text-sage">
            <Wrench size={24} weight="duotone" aria-hidden="true" />
            <GithubLogo size={18} aria-hidden="true" />
          </div>
          <h2 className="mt-4 text-lg font-semibold text-chalk group-hover:text-sage">
            Check Installation & Build Steps
          </h2>
          <p className="mt-2 text-sm text-ash">
            Review Windows SmartScreen bypass guidance, Android APK requirements, and Flutter build-from-source commands.
          </p>
        </Link>
      </div>

      <div className="mt-10">
        <h2 className="mb-5 text-2xl font-bold text-chalk">
          Frequently Asked Questions
        </h2>
        <SupportFaqInteractive />
      </div>
    </div>
  );
}
