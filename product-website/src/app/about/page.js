import Link from "next/link";
import { ArrowRight, FolderLock, GitCommit, GlobeHemisphereWest } from "@phosphor-icons/react/dist/ssr";
import { LUMESTEAD_LINKS } from "@/lib/lumestead-facts";

export const metadata = {
  title: "About & Philosophy",
  description:
    "Why Lumestead exists: open-source ownership of your photo and video archives across GitHub and Google Drive.",
};

export default function AboutPage() {
  return (
    <div className="mx-auto max-w-4xl px-4 py-12 sm:px-6 lg:px-8 lg:py-16">
      <p className="inline-block rounded-sm border border-sage/50 bg-moss/70 px-3 py-1 font-mono text-[11px] font-semibold uppercase tracking-[0.16em] text-sage">
        Product Philosophy
      </p>
      <h1 className="mt-4 text-3xl font-bold tracking-tight text-chalk sm:text-5xl">
        Your memories deserve plain files, not vendor lock-in
      </h1>
      <p className="mt-5 text-base leading-relaxed text-ash sm:text-lg">
        Lumestead was built around one simple premise: you should be able to browse and organise years of photos and videos with modern speed without handing ownership of your originals to a subscription photo company.
      </p>

      <div className="mt-12 space-y-8">
        <section className="brutal-panel rounded-lg p-6 sm:p-8">
          <div className="flex items-center gap-3 text-sage">
            <FolderLock size={24} weight="duotone" aria-hidden="true" />
            <h2 className="text-xl font-semibold text-chalk">
              No Lumestead storage or middleman servers
            </h2>
          </div>
          <p className="mt-3 text-sm leading-relaxed text-ash">
            Native Windows and Android versions of Lumestead never contact a Lumestead backend. Your tokens live inside Windows Credential Manager or Android Keystore, and every media read or upload speaks directly to GitHub APIs or Google Drive API v3.
          </p>
        </section>

        <section className="brutal-panel rounded-lg p-6 sm:p-8">
          <div className="flex items-center gap-3 text-sage">
            <GitCommit size={24} weight="duotone" aria-hidden="true" />
            <h2 className="text-xl font-semibold text-chalk">
              Respect for real Git limits and original pixels
            </h2>
          </div>
          <p className="mt-3 text-sm leading-relaxed text-ash">
            Git repositories are ideal for smaller photo collections, year-grouped folders, and `.lumestead/` album metadata, while Google Drive handles large videos and files above GitHub&apos;s 100 MiB file limit. Lumestead never silently recompresses photos or moves files between providers without explicit confirmation.
          </p>
        </section>

        <section className="brutal-panel rounded-lg p-6 sm:p-8">
          <div className="flex items-center gap-3 text-sage">
            <GlobeHemisphereWest size={24} weight="duotone" aria-hidden="true" />
            <h2 className="text-xl font-semibold text-chalk">
              Open-source transparency from indexing to UI
            </h2>
          </div>
          <p className="mt-3 text-sm leading-relaxed text-ash">
            Local search runs on your own machine via Drift SQLite FTS5 (`lumestead_index.sqlite`), storing indexed metadata and thumbnail cache pointers without duplicating original media blobs. You can inspect every line of storage, EXIF, and OAuth code directly on GitHub.
          </p>
        </section>
      </div>

      <div className="mt-12 flex flex-wrap gap-4">
        <Link
          href={LUMESTEAD_LINKS.downloadsRoute}
          className="inline-flex min-h-[48px] items-center gap-2 rounded-sm border border-sage bg-sage px-5 py-3 text-sm font-bold text-sage-ink"
        >
          <span>Download Lumestead</span>
          <ArrowRight size={16} weight="bold" aria-hidden="true" />
        </Link>
        <Link
          href={LUMESTEAD_LINKS.privacyRoute}
          className="inline-flex min-h-[48px] items-center rounded-sm border border-chalk/25 bg-surface px-5 py-3 text-sm font-semibold text-chalk hover:border-sage hover:text-sage"
        >
          Read Privacy Policy
        </Link>
      </div>
    </div>
  );
}
