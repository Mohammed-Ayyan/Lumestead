import Link from "next/link";
import {
  ArrowRight,
  CloudArrowUp,
  DeviceMobile,
  GitBranch,
  HardDrives,
  LockKey,
  ShieldCheck,
  WindowsLogo,
} from "@phosphor-icons/react/dist/ssr";
import {
  AnimatedStatNumber,
  HeroEntrance,
  RevealOnScroll,
} from "@/components/MotionPrimitives";
import { HeroInteractiveStage } from "@/components/HeroInteractiveStage";
import { FeatureBentoInteractive } from "@/components/FeatureBentoInteractive";
import { StorageWorkflowInteractive } from "@/components/StorageWorkflowInteractive";
import { ShowcaseGalleryInteractive } from "@/components/ShowcaseGalleryInteractive";
import { LUMESTEAD_LINKS } from "@/lib/lumestead-facts";

const ARCHITECTURE_PILLARS = [
  {
    icon: HardDrives,
    title: "Your Storage, Not Ours",
    body: "Original media stays in your private GitHub repositories and Google Drive accounts.",
  },
  {
    icon: LockKey,
    title: "OS Credential Vaults",
    body: "Tokens live strictly in Windows Credential Manager (DPAPI) and Android Keystore.",
  },
  {
    icon: ShieldCheck,
    title: "Lossless GPS EXIF Strip",
    body: "Strips JPEG location headers before upload while keeping image pixels bit-identical.",
  },
  {
    icon: CloudArrowUp,
    title: "100 MiB Smart Routing",
    body: "Detects GitHub file limits upfront and lets you route large videos to Google Drive.",
  },
];

export default function HomePage() {
  return (
    <div className="solarpunk-grid-bg">
      {/* 1. Asymmetric Split Hero with Interactive Preview Stage */}
      <section className="mx-auto max-w-7xl px-4 pb-16 pt-10 sm:px-6 lg:px-8 lg:pb-24 lg:pt-14">
        <div className="grid grid-cols-1 items-center gap-10 lg:grid-cols-12 lg:gap-12">
          <div className="lg:col-span-5">
            <HeroEntrance>
              <p className="inline-block rounded-sm border border-sage/50 bg-moss/70 px-3 py-1 font-mono text-[11px] font-semibold uppercase tracking-[0.16em] text-sage">
                Open-Source Photo & Video Archive
              </p>
              <h1 className="mt-5 text-4xl font-bold leading-[1.04] tracking-tight text-chalk sm:text-5xl lg:text-[3.35rem]">
                Your memories. Your storage. Your rules.
              </h1>
              <p className="mt-5 max-w-[44ch] text-base leading-relaxed text-ash sm:text-lg">
                Browse and organise photos from your private GitHub repositories and Google Drive accounts with native Windows and Android speed.
              </p>

              <div className="mt-8 flex flex-wrap items-center gap-4">
                <Link
                  href={LUMESTEAD_LINKS.downloadsRoute}
                  className="inline-flex min-h-[48px] items-center gap-2.5 whitespace-nowrap rounded-sm border border-sage bg-sage px-6 py-3 text-sm font-bold text-sage-ink shadow-[4px_4px_0_0_#090a0b] transition-transform hover:-translate-y-0.5 active:translate-y-[1px] active:scale-[0.99]"
                >
                  <span>Download Lumestead</span>
                  <ArrowRight size={17} weight="bold" aria-hidden="true" />
                </Link>

                <Link
                  href={LUMESTEAD_LINKS.aboutRoute}
                  className="inline-flex min-h-[48px] items-center gap-2 whitespace-nowrap rounded-sm border border-chalk/25 bg-surface px-5 py-3 text-sm font-semibold text-chalk transition-colors hover:border-sage hover:text-sage active:translate-y-[1px] active:scale-[0.99]"
                >
                  <span>Explore Architecture</span>
                </Link>
              </div>
            </HeroEntrance>
          </div>

          <div className="lg:col-span-7">
            <HeroEntrance delay={0.1}>
              <HeroInteractiveStage />
            </HeroEntrance>
          </div>
        </div>
      </section>

      {/* 2. Storage Principles & Verified Telemetry Bar */}
      <section className="border-y border-chalk/15 bg-obsidian/95">
        <div className="mx-auto max-w-7xl px-4 py-12 sm:px-6 lg:px-8">
          <div className="grid grid-cols-2 gap-6 border-b border-chalk/10 pb-10 lg:grid-cols-4">
            <div>
              <p className="font-mono text-2xl font-bold text-sage sm:text-3xl">
                <AnimatedStatNumber value={0} suffix=" Bytes" />
              </p>
              <p className="mt-1 text-xs font-medium text-ash sm:text-sm">
                Uploaded to Lumestead servers
              </p>
            </div>
            <div>
              <p className="font-mono text-2xl font-bold text-chalk sm:text-3xl">
                <AnimatedStatNumber value={20000} suffix="+" />
              </p>
              <p className="mt-1 text-xs font-medium text-ash sm:text-sm">
                Indexed library 60 Hz benchmark
              </p>
            </div>
            <div>
              <p className="font-mono text-2xl font-bold text-chalk sm:text-3xl">
                <AnimatedStatNumber value={100} suffix=" MiB" />
              </p>
              <p className="mt-1 text-xs font-medium text-ash sm:text-sm">
                Pre-upload GitHub size check
              </p>
            </div>
            <div>
              <p className="font-mono text-2xl font-bold text-sage sm:text-3xl">
                <AnimatedStatNumber value={2} suffix=" Platforms" />
              </p>
              <p className="mt-1 text-xs font-medium text-ash sm:text-sm">
                Native Windows & Android apps
              </p>
            </div>
          </div>

          <div className="mt-10 grid grid-cols-1 gap-8 sm:grid-cols-2 lg:grid-cols-4">
            {ARCHITECTURE_PILLARS.map((pillar) => {
              const Icon = pillar.icon;
              return (
                <div key={pillar.title} className="border-l-2 border-sage/60 pl-4">
                  <Icon
                    size={24}
                    weight="duotone"
                    className="text-sage"
                    aria-hidden="true"
                  />
                  <h2 className="mt-3 text-base font-semibold text-chalk">
                    {pillar.title}
                  </h2>
                  <p className="mt-1.5 text-sm leading-relaxed text-ash">
                    {pillar.body}
                  </p>
                </div>
              );
            })}
          </div>
        </div>
      </section>

      {/* 3. Asymmetric Interactive Feature Bento Grid */}
      <section className="mx-auto max-w-7xl px-4 py-16 sm:px-6 lg:px-8 lg:py-24">
        <RevealOnScroll>
          <h2 className="max-w-2xl text-3xl font-bold tracking-tight text-chalk sm:text-4xl">
            Built for private archives, not engagement feeds
          </h2>
          <p className="mt-3 max-w-[60ch] text-base leading-relaxed text-ash">
            Every feature in Lumestead keeps your files readable outside the app as ordinary folders in Git or Google Drive.
          </p>
        </RevealOnScroll>

        <FeatureBentoInteractive />
      </section>

      {/* 4. Interactive Upload & Privacy Workflow Explorer */}
      <section className="mx-auto max-w-7xl px-4 py-8 sm:px-6 lg:px-8 lg:py-14">
        <RevealOnScroll>
          <StorageWorkflowInteractive />
        </RevealOnScroll>
      </section>

      {/* 5. Interactive Interface Showcase */}
      <section className="mx-auto max-w-7xl px-4 py-12 sm:px-6 lg:px-8 lg:py-20">
        <RevealOnScroll>
          <h2 className="max-w-2xl text-3xl font-bold tracking-tight text-chalk sm:text-4xl">
            Desktop precision meets mobile reach
          </h2>
          <p className="mt-3 max-w-[60ch] text-base leading-relaxed text-ash">
            Switch between Studio Dark, Daylight Mode, the fullscreen filmstrip viewer, and the adaptive Android interface.
          </p>
        </RevealOnScroll>

        <div className="mt-8">
          <ShowcaseGalleryInteractive />
        </div>
      </section>

      {/* 6. Dual-Provider Coexistence Breakdown */}
      <section className="mx-auto max-w-7xl px-4 py-12 sm:px-6 lg:px-8 lg:py-16">
        <div className="grid grid-cols-1 gap-6 lg:grid-cols-2">
          <RevealOnScroll className="brutal-panel rounded-lg p-7 sm:p-8">
            <div className="flex items-center gap-3 text-sage">
              <GitBranch size={24} weight="duotone" aria-hidden="true" />
              <span className="font-mono text-xs font-semibold uppercase tracking-wider">
                GitHub Storage Provider
              </span>
            </div>
            <h3 className="mt-4 text-2xl font-bold text-chalk">
              Plain-folder Git repositories
            </h3>
            <p className="mt-3 text-sm leading-relaxed text-ash">
              Connect read-only by default via GitHub Device Flow. When you want to upload, curate `.lumestead/` albums, rename, or move files into year folders, enable Management Mode selectively inside Settings.
            </p>
            <div className="mt-6 grid grid-cols-2 gap-3 font-mono text-xs">
              <div className="rounded-sm border border-chalk/15 bg-obsidian p-3 text-chalk">
                <span className="block text-ash">Per-file limit</span>
                <span className="mt-1 block text-sage">100 MiB (95 MiB safe)</span>
              </div>
              <div className="rounded-sm border border-chalk/15 bg-obsidian p-3 text-chalk">
                <span className="block text-ash">Batching</span>
                <span className="mt-1 block text-sage">25 files / 50 MiB</span>
              </div>
            </div>
          </RevealOnScroll>

          <RevealOnScroll delay={0.08} className="brutal-panel rounded-lg p-7 sm:p-8">
            <div className="flex items-center gap-3 text-sage">
              <CloudArrowUp size={24} weight="duotone" aria-hidden="true" />
              <span className="font-mono text-xs font-semibold uppercase tracking-wider">
                Google Drive Provider
              </span>
            </div>
            <h3 className="mt-4 text-2xl font-bold text-chalk">
              Multi-account Drive libraries
            </h3>
            <p className="mt-3 text-sm leading-relaxed text-ash">
              Connect multiple Google accounts using native PKCE OAuth with isolated Keystore or Credential Manager tokens. Browse existing folders, stream large videos, and route oversized uploads without compression.
            </p>
            <div className="mt-6 grid grid-cols-2 gap-3 font-mono text-xs">
              <div className="rounded-sm border border-chalk/15 bg-obsidian p-3 text-chalk">
                <span className="block text-ash">Accounts</span>
                <span className="mt-1 block text-sage">Isolated multi-account</span>
              </div>
              <div className="rounded-sm border border-chalk/15 bg-obsidian p-3 text-chalk">
                <span className="block text-ash">Quota visibility</span>
                <span className="mt-1 block text-sage">Live Drive/Gmail/Photos</span>
              </div>
            </div>
          </RevealOnScroll>
        </div>
      </section>

      {/* 7. Final Platform CTA Panel */}
      <section className="mx-auto max-w-7xl px-4 pb-20 pt-8 sm:px-6 lg:px-8">
        <RevealOnScroll className="brutal-panel-sage rounded-lg p-8 sm:p-10">
          <div className="flex flex-col justify-between gap-8 lg:flex-row lg:items-center">
            <div className="max-w-xl">
              <h2 className="text-2xl font-bold tracking-tight text-chalk sm:text-3xl">
                Install Lumestead on Windows or Android
              </h2>
              <p className="mt-3 text-sm leading-relaxed text-ash sm:text-base">
                Free, open-source native builds with zero subscriptions. Choose the Windows x64 installer, portable archive, or Android APK from GitHub Releases.
              </p>
            </div>

            <div className="flex flex-wrap items-center gap-4">
              <Link
                href={LUMESTEAD_LINKS.downloadsRoute}
                className="inline-flex min-h-[48px] items-center gap-2.5 whitespace-nowrap rounded-sm border border-sage bg-sage px-6 py-3 text-sm font-bold text-sage-ink transition-transform hover:-translate-y-0.5 active:translate-y-[1px] active:scale-[0.99]"
              >
                <WindowsLogo size={18} weight="bold" aria-hidden="true" />
                <DeviceMobile size={18} weight="bold" aria-hidden="true" />
                <span>Go to Download Centre</span>
              </Link>
              <Link
                href={LUMESTEAD_LINKS.privacyRoute}
                className="inline-flex min-h-[48px] items-center whitespace-nowrap rounded-sm border border-chalk/25 bg-surface px-5 py-3 text-sm font-semibold text-chalk hover:border-sage hover:text-sage"
              >
                Privacy Policy
              </Link>
            </div>
          </div>
        </RevealOnScroll>
      </section>
    </div>
  );
}
