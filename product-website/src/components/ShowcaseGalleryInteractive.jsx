"use client";

import { useRef, useState } from "react";
import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import {
  Desktop,
  DeviceMobile,
  CornersOut,
  Sun,
} from "@phosphor-icons/react";

const VIEWS = [
  {
    id: "desktop-dark",
    label: "Desktop Studio",
    icon: Desktop,
    src: "/screenshots/desktop_library_dark.png",
    alt: "Lumestead Windows desktop library in dark mode with justified gallery grid and folder tree",
    caption: "Persistent sidebar, folder tree, EXIF search, and read-only safety badge on Windows.",
    isMobile: false,
  },
  {
    id: "desktop-light",
    label: "Daylight Theme",
    icon: Sun,
    src: "/screenshots/desktop_library_light.png",
    alt: "Lumestead desktop library in WCAG AA light gallery theme",
    caption: "Gallery Daylight mode with deep botanical sage accents and responsive grid spacing.",
    isMobile: false,
  },
  {
    id: "viewer",
    label: "Fullscreen Viewer",
    icon: CornersOut,
    src: "/screenshots/viewer_dark.png",
    alt: "Lumestead fullscreen photo viewer with filmstrip navigation and download actions",
    caption: "Keyboard-navigable viewer, filmstrip thumbnails, lossless EXIF info, and native video playback.",
    isMobile: false,
  },
  {
    id: "android",
    label: "Android Mobile",
    icon: DeviceMobile,
    src: "/screenshots/android_library_dark.png",
    alt: "Lumestead Android application showing compact folder pills, bottom navigation, and two-column grid",
    caption: "Deliberate mobile layout with bottom navigation, Photo Picker uploads, and Keystore auth.",
    isMobile: true,
  },
];

export function ShowcaseGalleryInteractive() {
  const [activeIndex, setActiveIndex] = useState(0);
  const tabRefs = useRef([]);
  const prefersReduced = useReducedMotion();
  const active = VIEWS[activeIndex];

  const handleKeyDown = (e, idx) => {
    let next = null;
    if (e.key === "ArrowRight") next = (idx + 1) % VIEWS.length;
    if (e.key === "ArrowLeft") next = (idx - 1 + VIEWS.length) % VIEWS.length;
    if (e.key === "Home") next = 0;
    if (e.key === "End") next = VIEWS.length - 1;
    if (next !== null) {
      e.preventDefault();
      setActiveIndex(next);
      tabRefs.current[next]?.focus();
    }
  };

  return (
    <div className="brutal-panel overflow-hidden rounded-lg">
      <div className="flex flex-col justify-between gap-3 border-b border-chalk/15 bg-canvas px-4 py-4 lg:flex-row lg:items-center lg:px-6">
        <div
          role="tablist"
          aria-label="Lumestead interface views"
          className="flex flex-nowrap gap-1 overflow-x-auto overflow-y-hidden pb-1 sm:pb-0"
        >
          {VIEWS.map((view, idx) => {
            const Icon = view.icon;
            const selected = idx === activeIndex;
            return (
              <button
                key={view.id}
                ref={(el) => {
                  tabRefs.current[idx] = el;
                }}
                type="button"
                role="tab"
                id={`showcase-tab-${view.id}`}
                aria-selected={selected}
                tabIndex={selected ? 0 : -1}
                onClick={() => setActiveIndex(idx)}
                onKeyDown={(e) => handleKeyDown(e, idx)}
                className={`relative inline-flex min-h-[44px] shrink-0 items-center gap-2 whitespace-nowrap px-3.5 py-2 text-sm font-medium transition-colors ${
                  selected ? "text-sage" : "text-ash hover:text-chalk"
                }`}
              >
                <Icon size={17} weight={selected ? "fill" : "regular"} aria-hidden="true" />
                <span>{view.label}</span>
              </button>
            );
          })}
        </div>
        <p className="font-mono text-xs text-ash">Captured from real Flutter builds</p>
      </div>

      <div className="bg-obsidian p-4 sm:p-8">
        <div
          role="tabpanel"
          aria-labelledby={`showcase-tab-${active.id}`}
          tabIndex={0}
          className="outline-none"
        >
          <AnimatePresence mode="wait" initial={false}>
            <motion.div
              key={active.id}
              initial={prefersReduced ? { opacity: 1 } : { opacity: 0.5, scale: 0.988 }}
              animate={{ opacity: 1, scale: 1 }}
              exit={prefersReduced ? { opacity: 0 } : { opacity: 0.5, scale: 0.992 }}
              transition={{ duration: prefersReduced ? 0 : 0.24, ease: [0.22, 1, 0.36, 1] }}
              className="flex flex-col items-center"
            >
              <div
                className={`overflow-hidden rounded-md border border-chalk/20 bg-surface ${
                  active.isMobile ? "max-w-[330px]" : "w-full max-w-[1040px]"
                }`}
              >
                <img
                  src={active.src}
                  alt={active.alt}
                  loading="lazy"
                  width={active.isMobile ? 390 : 1280}
                  height={active.isMobile ? 844 : 800}
                  className="block h-auto w-full object-contain"
                />
              </div>
              <p className="mt-5 text-center text-sm text-ash">{active.caption}</p>
            </motion.div>
          </AnimatePresence>
        </div>
      </div>
    </div>
  );
}
