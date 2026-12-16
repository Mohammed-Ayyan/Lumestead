"use client";

import { useState } from "react";
import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import {
  Camera,
  CheckCircle,
  CloudArrowUp,
  FilmStrip,
  ShieldWarning,
} from "@phosphor-icons/react";

const SCENARIOS = [
  {
    id: "camera-photos",
    tabLabel: "Camera Photos",
    icon: Camera,
    headline: "Lossless GPS privacy before your photo leaves the device",
    summary:
      "When uploading JPEGs to a GitHub repository, Lumestead removes embedded location headers while keeping your image pixels and lens telemetry untouched.",
    steps: [
      {
        label: "1. GPS EXIF header check",
        detail: "Strips GPSInfoIFDPointer and XMP location segments inside JPEG files without re-encoding pixels.",
        badge: "Lossless",
      },
      {
        label: "2. Git blob deduplication",
        detail: "Computes local SHA-1 content hash and skips files already committed in your target repository.",
        badge: "Zero duplicates",
      },
      {
        label: "3. Forward commit batching",
        detail: "Groups up to 25 files or 50 MiB per commit so your repository history stays clean and recoverable.",
        badge: "Read-only default",
      },
    ],
  },
  {
    id: "large-video",
    tabLabel: "4K Video (>100 MiB)",
    icon: FilmStrip,
    headline: "Smart destination prompts instead of failed uploads",
    summary:
      "GitHub rejects individual files over 100 MiB. Lumestead inspects sizes upfront and lets you route oversized videos straight to Google Drive with zero compression.",
    steps: [
      {
        label: "1. Pre-upload size check",
        detail: "Flags files above GitHub's 100 MiB limit (and warns above 50 MiB) before touching your Git repository.",
        badge: "No broken repos",
      },
      {
        label: "2. Account consent picker",
        detail: "Offers your connected Google Drive accounts and shows live shared Drive, Gmail, and Photos quota.",
        badge: "Explicit choice",
      },
      {
        label: "3. Resumable original transfer",
        detail: "Streams original MP4 or MOV bytes to Drive in resumable chunks without transcoding or quality loss.",
        badge: "Original quality",
      },
    ],
  },
  {
    id: "public-guard",
    tabLabel: "Public Repo Guard",
    icon: ShieldWarning,
    headline: "Blocking warnings protect accidental exposure",
    summary:
      "Lumestead defaults to private repositories and never flips repository visibility. Opening a public repository triggers an explicit privacy warning first.",
    steps: [
      {
        label: "1. Visibility verification",
        detail: "Checks repository privacy status immediately before indexing photos or rendering metadata.",
        badge: "Private by default",
      },
      {
        label: "2. Blocking confirmation modal",
        detail: "Explains clearly that media and EXIF tags in a public repository are visible to anyone online.",
        badge: "Explicit consent",
      },
      {
        label: "3. Isolated read vs write apps",
        detail: "Read-only browsing cannot alter repositories; Management Mode writes stay scoped and reversible.",
        badge: "One-click revert",
      },
    ],
  },
];

export function StorageWorkflowInteractive() {
  const [selectedId, setSelectedId] = useState("camera-photos");
  const prefersReduced = useReducedMotion();
  const current = SCENARIOS.find((s) => s.id === selectedId) || SCENARIOS[0];

  return (
    <div className="brutal-panel overflow-hidden rounded-lg">
      <div className="border-b border-chalk/15 bg-canvas px-5 py-4 sm:px-8">
        <div className="flex flex-col gap-4 md:flex-row md:items-center md:justify-between">
          <div>
            <h2 className="text-2xl font-bold tracking-tight text-chalk sm:text-3xl">
              How every upload is protected
            </h2>
            <p className="mt-1 text-sm text-ash">
              Select a scenario to inspect Lumestead&apos;s real pre-upload and storage safety checks.
            </p>
          </div>

          <div
            role="group"
            aria-label="Storage protection scenarios"
            className="flex flex-wrap gap-2"
          >
            {SCENARIOS.map((item) => {
              const Icon = item.icon;
              const active = item.id === selectedId;
              return (
                <button
                  key={item.id}
                  type="button"
                  aria-pressed={active}
                  onClick={() => setSelectedId(item.id)}
                  className={`relative inline-flex min-h-[44px] items-center gap-2 rounded-sm border px-3.5 py-2 text-xs font-semibold transition-colors ${
                    active
                      ? "border-sage bg-sage text-sage-ink"
                      : "border-chalk/20 bg-surface text-chalk hover:border-sage hover:text-sage"
                  }`}
                >
                  <Icon size={16} weight={active ? "bold" : "regular"} aria-hidden="true" />
                  <span>{item.tabLabel}</span>
                </button>
              );
            })}
          </div>
        </div>
      </div>

      <div className="p-5 sm:p-8">
        <AnimatePresence mode="wait" initial={false}>
          <motion.div
            key={current.id}
            initial={prefersReduced ? { opacity: 1 } : { opacity: 0, y: 10 }}
            animate={{ opacity: 1, y: 0 }}
            exit={prefersReduced ? { opacity: 0 } : { opacity: 0, y: -8 }}
            transition={{ duration: prefersReduced ? 0 : 0.24, ease: [0.22, 1, 0.36, 1] }}
            className="space-y-6"
          >
            <div className="flex flex-col justify-between gap-4 border-b border-chalk/10 pb-5 lg:flex-row lg:items-end">
              <div className="max-w-2xl">
                <h3 className="text-xl font-semibold text-chalk sm:text-2xl">
                  {current.headline}
                </h3>
                <p className="mt-2 text-sm leading-relaxed text-ash">
                  {current.summary}
                </p>
              </div>
              <div className="inline-flex shrink-0 items-center gap-2 self-start rounded-sm border border-sage/40 bg-moss/50 px-3 py-1.5 font-mono text-xs text-sage">
                <CloudArrowUp size={16} weight="bold" aria-hidden="true" />
                <span>Zero silent recompression</span>
              </div>
            </div>

            <div className="grid grid-cols-1 gap-4 md:grid-cols-3">
              {current.steps.map((step, idx) => (
                <motion.div
                  key={step.label}
                  initial={prefersReduced ? { opacity: 1 } : { opacity: 0, y: 8 }}
                  animate={{ opacity: 1, y: 0 }}
                  transition={{
                    duration: prefersReduced ? 0 : 0.28,
                    delay: prefersReduced ? 0 : idx * 0.06,
                  }}
                  className="flex flex-col justify-between rounded-md border border-chalk/20 bg-obsidian p-5"
                >
                  <div>
                    <div className="flex items-center justify-between gap-2">
                      <span className="font-mono text-xs font-semibold text-sage">
                        {step.badge}
                      </span>
                      <CheckCircle size={16} weight="fill" className="text-sage" aria-hidden="true" />
                    </div>
                    <h4 className="mt-3 text-base font-semibold text-chalk">
                      {step.label}
                    </h4>
                    <p className="mt-2 text-sm leading-relaxed text-ash">
                      {step.detail}
                    </p>
                  </div>
                </motion.div>
              ))}
            </div>
          </motion.div>
        </AnimatePresence>
      </div>
    </div>
  );
}
