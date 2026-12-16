"use client";

import { useRef, useState } from "react";
import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import {
  AndroidLogo,
  ArrowUpRight,
  Check,
  Copy,
  DownloadSimple,
  TerminalWindow,
  Warning,
  WindowsLogo,
} from "@phosphor-icons/react";
import { LUMESTEAD_LINKS, RELEASE_METADATA } from "@/lib/lumestead-facts";

const TABS = [
  { id: "windows", label: "Windows 10/11 (x64)", icon: WindowsLogo },
  { id: "android", label: "Android (API 24+)", icon: AndroidLogo },
  { id: "source", label: "Build From Source", icon: TerminalWindow },
];

export function DownloadsInteractive() {
  const [selectedTab, setSelectedTab] = useState(0);
  const [copiedId, setCopiedId] = useState(null);
  const tabRefs = useRef([]);
  const prefersReduced = useReducedMotion();

  const handleTabKey = (e, idx) => {
    let next = null;
    if (e.key === "ArrowRight") next = (idx + 1) % TABS.length;
    if (e.key === "ArrowLeft") next = (idx - 1 + TABS.length) % TABS.length;
    if (e.key === "Home") next = 0;
    if (e.key === "End") next = TABS.length - 1;
    if (next !== null) {
      e.preventDefault();
      setSelectedTab(next);
      tabRefs.current[next]?.focus();
    }
  };

  const copyCommand = async (id, command) => {
    try {
      await navigator.clipboard.writeText(command);
      setCopiedId(id);
      setTimeout(() => setCopiedId((curr) => (curr === id ? null : curr)), 2200);
    } catch {
      setCopiedId(null);
    }
  };

  return (
    <div className="brutal-panel overflow-hidden rounded-lg">
      <div className="border-b border-chalk/15 bg-canvas px-4 pt-3 sm:px-6">
        <div
          role="tablist"
          aria-label="Target platform downloads"
          className="flex flex-nowrap gap-2 overflow-x-auto overflow-y-hidden"
        >
          {TABS.map((tab, idx) => {
            const Icon = tab.icon;
            const active = selectedTab === idx;
            return (
              <button
                key={tab.id}
                ref={(el) => {
                  tabRefs.current[idx] = el;
                }}
                type="button"
                role="tab"
                id={`dl-tab-${tab.id}`}
                aria-selected={active}
                tabIndex={active ? 0 : -1}
                onClick={() => setSelectedTab(idx)}
                onKeyDown={(e) => handleTabKey(e, idx)}
                className={`relative inline-flex min-h-[48px] shrink-0 items-center gap-2 whitespace-nowrap px-4 py-2.5 text-sm font-semibold transition-colors ${
                  active ? "text-sage" : "text-ash hover:text-chalk"
                }`}
              >
                <Icon size={18} weight={active ? "fill" : "regular"} aria-hidden="true" />
                <span>{tab.label}</span>
              </button>
            );
          })}
        </div>
      </div>

      <div className="p-5 sm:p-8">
        <AnimatePresence mode="wait" initial={false}>
          {selectedTab === 0 && (
            <motion.div
              key="windows"
              role="tabpanel"
              aria-labelledby="dl-tab-windows"
              tabIndex={0}
              initial={prefersReduced ? { opacity: 1 } : { opacity: 0, y: 8 }}
              animate={{ opacity: 1, y: 0 }}
              exit={prefersReduced ? { opacity: 0 } : { opacity: 0, y: -6 }}
              transition={{ duration: prefersReduced ? 0 : 0.22 }}
              className="space-y-8 outline-none"
            >
              <div className="grid grid-cols-1 gap-5 md:grid-cols-2">
                {RELEASE_METADATA.windowsArtifacts.map((artifact) => (
                  <div
                    key={artifact.name}
                    className="flex flex-col justify-between rounded-md border border-chalk/20 bg-surface p-6 transition-colors hover:border-sage/55"
                  >
                    <div>
                      <p className="font-mono text-xs font-medium text-sage">
                        {artifact.kind}
                      </p>
                      <h3 className="mt-2 font-mono text-lg font-semibold text-chalk">
                        {artifact.name}
                      </h3>
                      <p className="mt-2 text-sm text-ash">{artifact.requirements}</p>
                      <p className="mt-3 text-sm leading-relaxed text-chalk/90">
                        {artifact.notes}
                      </p>
                    </div>

                    <div className="mt-6">
                      <a
                        href={LUMESTEAD_LINKS.releases}
                        target="_blank"
                        rel="noopener noreferrer"
                        className="inline-flex min-h-[44px] items-center gap-2 whitespace-nowrap rounded-sm border border-sage bg-sage px-4 py-2.5 text-sm font-semibold text-sage-ink transition-transform hover:-translate-y-0.5 active:translate-y-[1px] active:scale-[0.99]"
                      >
                        <DownloadSimple size={18} weight="bold" aria-hidden="true" />
                        <span>Open Releases on GitHub</span>
                        <ArrowUpRight size={15} weight="bold" aria-hidden="true" />
                      </a>
                    </div>
                  </div>
                ))}
              </div>

              <div className="rounded-md border border-warning/40 bg-warning/10 p-5">
                <div className="flex items-start gap-3">
                  <Warning size={22} weight="bold" className="mt-0.5 shrink-0 text-warning" aria-hidden="true" />
                  <div className="space-y-2 text-sm leading-relaxed text-chalk">
                    <h4 className="font-semibold text-warning">
                      Windows SmartScreen note for unsigned open-source builds
                    </h4>
                    <p className="text-ash">
                      Early Windows releases are built directly from open-source workflows without a paid Authenticode certificate yet. Windows Defender SmartScreen may display &ldquo;Windows protected your PC&rdquo;. Choose <strong className="text-chalk">More info</strong> and click <strong className="text-chalk">Run anyway</strong>, or verify and build locally from the GitHub repository.
                    </p>
                  </div>
                </div>
              </div>

              <div>
                <h4 className="text-base font-semibold text-chalk">
                  Windows Installation & Setup Steps
                </h4>
                <ol className="mt-4 grid grid-cols-1 gap-4 md:grid-cols-3">
                  <li className="rounded-md border border-chalk/15 bg-canvas p-4">
                    <span className="font-mono text-xs text-sage">Step 1</span>
                    <p className="mt-1.5 font-medium text-chalk">Install or extract</p>
                    <p className="mt-1 text-sm text-ash">
                      Run Lumestead-Setup-x64.exe (user-level install in LocalAppData) or unzip Lumestead-windows-x64.zip.
                    </p>
                  </li>
                  <li className="rounded-md border border-chalk/15 bg-canvas p-4">
                    <span className="font-mono text-xs text-sage">Step 2</span>
                    <p className="mt-1.5 font-medium text-chalk">Connect storage</p>
                    <p className="mt-1 text-sm text-ash">
                      Authorize GitHub via Device Flow and optionally connect one or more Google Drive accounts via loopback OAuth PKCE.
                    </p>
                  </li>
                  <li className="rounded-md border border-chalk/15 bg-canvas p-4">
                    <span className="font-mono text-xs text-sage">Step 3</span>
                    <p className="mt-1.5 font-medium text-chalk">Enable editing when ready</p>
                    <p className="mt-1 text-sm text-ash">
                      Browsing starts read-only. Enable Management Mode in Settings whenever you want to upload, organise albums, or delete.
                    </p>
                  </li>
                </ol>
              </div>
            </motion.div>
          )}

          {selectedTab === 1 && (
            <motion.div
              key="android"
              role="tabpanel"
              aria-labelledby="dl-tab-android"
              tabIndex={0}
              initial={prefersReduced ? { opacity: 1 } : { opacity: 0, y: 8 }}
              animate={{ opacity: 1, y: 0 }}
              exit={prefersReduced ? { opacity: 0 } : { opacity: 0, y: -6 }}
              transition={{ duration: prefersReduced ? 0 : 0.22 }}
              className="space-y-8 outline-none"
            >
              <div className="grid grid-cols-1 gap-5 md:grid-cols-2">
                {RELEASE_METADATA.androidArtifacts.map((artifact) => (
                  <div
                    key={artifact.name}
                    className="flex flex-col justify-between rounded-md border border-chalk/20 bg-surface p-6 transition-colors hover:border-sage/55"
                  >
                    <div>
                      <p className="font-mono text-xs font-medium text-sage">
                        {artifact.kind}
                      </p>
                      <h3 className="mt-2 font-mono text-lg font-semibold text-chalk">
                        {artifact.name}
                      </h3>
                      <p className="mt-2 text-sm text-ash">{artifact.requirements}</p>
                      <p className="mt-3 text-sm leading-relaxed text-chalk/90">
                        {artifact.notes}
                      </p>
                    </div>

                    <div className="mt-6">
                      <a
                        href={LUMESTEAD_LINKS.releases}
                        target="_blank"
                        rel="noopener noreferrer"
                        className="inline-flex min-h-[44px] items-center gap-2 whitespace-nowrap rounded-sm border border-sage bg-sage px-4 py-2.5 text-sm font-semibold text-sage-ink transition-transform hover:-translate-y-0.5 active:translate-y-[1px] active:scale-[0.99]"
                      >
                        <DownloadSimple size={18} weight="bold" aria-hidden="true" />
                        <span>Open Releases on GitHub</span>
                        <ArrowUpRight size={15} weight="bold" aria-hidden="true" />
                      </a>
                    </div>
                  </div>
                ))}
              </div>

              <div>
                <h4 className="text-base font-semibold text-chalk">
                  Android Installation & Storage Privacy Notes
                </h4>
                <ol className="mt-4 grid grid-cols-1 gap-4 md:grid-cols-3">
                  <li className="rounded-md border border-chalk/15 bg-canvas p-4">
                    <span className="font-mono text-xs text-sage">Step 1</span>
                    <p className="mt-1.5 font-medium text-chalk">Sideload the APK</p>
                    <p className="mt-1 text-sm text-ash">
                      Download the arm64-v8a or universal APK from GitHub Releases and allow installation from your browser or file manager once.
                    </p>
                  </li>
                  <li className="rounded-md border border-chalk/15 bg-canvas p-4">
                    <span className="font-mono text-xs text-sage">Step 2</span>
                    <p className="mt-1.5 font-medium text-chalk">No broad storage permission</p>
                    <p className="mt-1 text-sm text-ash">
                      Uses the Android Photo Picker for uploads without requesting READ_MEDIA_IMAGES or READ_MEDIA_VIDEO permissions.
                    </p>
                  </li>
                  <li className="rounded-md border border-chalk/15 bg-canvas p-4">
                    <span className="font-mono text-xs text-sage">Step 3</span>
                    <p className="mt-1.5 font-medium text-chalk">Keystore token isolation</p>
                    <p className="mt-1 text-sm text-ash">
                      GitHub and Google OAuth tokens are encrypted inside Android Keystore and excluded from cloud/ADB backups.
                    </p>
                  </li>
                </ol>
              </div>
            </motion.div>
          )}

          {selectedTab === 2 && (
            <motion.div
              key="source"
              role="tabpanel"
              aria-labelledby="dl-tab-source"
              tabIndex={0}
              initial={prefersReduced ? { opacity: 1 } : { opacity: 0, y: 8 }}
              animate={{ opacity: 1, y: 0 }}
              exit={prefersReduced ? { opacity: 0 } : { opacity: 0, y: -6 }}
              transition={{ duration: prefersReduced ? 0 : 0.22 }}
              className="space-y-6 outline-none"
            >
              <p className="max-w-2xl text-sm leading-relaxed text-ash">
                Audit every line or compile binaries with your own GitHub App and Google OAuth Client IDs using Flutter {RELEASE_METADATA.flutterSdk}.
              </p>

              {[
                {
                  id: "clone",
                  label: "Clone repository",
                  cmd: `git clone ${LUMESTEAD_LINKS.repo}.git && cd Lumestead`,
                },
                {
                  id: "win-build",
                  label: "Build Windows Release (EXE + ZIP)",
                  cmd: "flutter build windows --release --dart-define-from-file=env/flutter.official.json",
                },
                {
                  id: "apk-build",
                  label: "Build Android Split APKs",
                  cmd: "flutter build apk --release --split-per-abi --dart-define-from-file=env/flutter.official.json",
                },
              ].map((block) => (
                <div
                  key={block.id}
                  className="rounded-md border border-chalk/20 bg-obsidian p-4"
                >
                  <div className="flex items-center justify-between gap-3">
                    <span className="text-xs font-medium text-sage">
                      {block.label}
                    </span>
                    <button
                      type="button"
                      onClick={() => copyCommand(block.id, block.cmd)}
                      className="inline-flex min-h-[36px] items-center gap-1.5 rounded-sm border border-chalk/20 bg-surface px-2.5 py-1 text-xs font-medium text-chalk transition-colors hover:border-sage hover:text-sage"
                    >
                      {copiedId === block.id ? (
                        <>
                          <Check size={14} weight="bold" className="text-sage" aria-hidden="true" />
                          <span>Copied</span>
                        </>
                      ) : (
                        <>
                          <Copy size={14} weight="bold" aria-hidden="true" />
                          <span>Copy</span>
                        </>
                      )}
                    </button>
                  </div>
                  <pre className="mt-2 overflow-x-auto font-mono text-xs leading-relaxed text-chalk">
                    <code>{block.cmd}</code>
                  </pre>
                </div>
              ))}
            </motion.div>
          )}
        </AnimatePresence>
      </div>
    </div>
  );
}
