"use client";

import { useRef, useState } from "react";
import {
  AnimatePresence,
  motion,
  useMotionTemplate,
  useMotionValue,
  useReducedMotion,
  useScroll,
  useSpring,
  useTransform,
} from "motion/react";
import { CornersOut, Desktop, Sun } from "@phosphor-icons/react";

const HERO_MODES = [
  {
    id: "studio",
    label: "Studio Dark",
    icon: Desktop,
    desktopSrc: "/screenshots/desktop_library_dark.png",
    desktopAlt:
      "Lumestead Windows desktop photo gallery showing unified folders and masonry grid in dark mode",
    mobileSrc: "/screenshots/android_library_dark.png",
    mobileAlt:
      "Lumestead Android mobile gallery with compact folder strip and bottom navigation",
    note: "Windows Studio Dark paired with Android mobile view",
  },
  {
    id: "daylight",
    label: "Daylight Theme",
    icon: Sun,
    desktopSrc: "/screenshots/desktop_library_light.png",
    desktopAlt:
      "Lumestead Windows desktop photo library in light daylight theme",
    mobileSrc: "/screenshots/android_library_dark.png",
    mobileAlt:
      "Lumestead Android mobile gallery view",
    note: "Daylight high-contrast gallery theme with folder hierarchy",
  },
  {
    id: "viewer",
    label: "Media Viewer",
    icon: CornersOut,
    desktopSrc: "/screenshots/viewer_dark.png",
    desktopAlt:
      "Lumestead fullscreen media viewer with bottom filmstrip and lossless metadata controls",
    mobileSrc: "/screenshots/android_library_dark.png",
    mobileAlt:
      "Lumestead Android mobile gallery view",
    note: "Fullscreen viewer with filmstrip navigation and EXIF details",
  },
];

export function HeroInteractiveStage() {
  const [activeId, setActiveId] = useState("studio");
  const containerRef = useRef(null);
  const prefersReduced = useReducedMotion();

  const { scrollYProgress } = useScroll({
    target: containerRef,
    offset: ["start end", "end start"],
  });
  const phoneParallaxY = useTransform(
    scrollYProgress,
    [0, 1],
    prefersReduced ? [0, 0] : [18, -18]
  );

  // Pointer tilt strictly via MotionValues (no React state updates on mousemove)
  const rawX = useMotionValue(0);
  const rawY = useMotionValue(0);
  const rotateY = useSpring(useTransform(rawX, [-0.5, 0.5], [-3.2, 3.2]), {
    stiffness: 180,
    damping: 22,
  });
  const rotateX = useSpring(useTransform(rawY, [-0.5, 0.5], [2.6, -2.6]), {
    stiffness: 180,
    damping: 22,
  });
  const glowX = useSpring(useTransform(rawX, [-0.5, 0.5], [25, 75]), {
    stiffness: 140,
    damping: 24,
  });
  const glowY = useSpring(useTransform(rawY, [-0.5, 0.5], [25, 75]), {
    stiffness: 140,
    damping: 24,
  });
  const radialSpot = useMotionTemplate`radial-gradient(460px circle at ${glowX}% ${glowY}%, rgba(168, 216, 185, 0.14), transparent 70%)`;

  const current = HERO_MODES.find((m) => m.id === activeId) || HERO_MODES[0];

  const onPointerMove = (e) => {
    if (prefersReduced || e.pointerType === "touch") return;
    const rect = e.currentTarget.getBoundingClientRect();
    if (!rect.width || !rect.height) return;
    rawX.set((e.clientX - rect.left) / rect.width - 0.5);
    rawY.set((e.clientY - rect.top) / rect.height - 0.5);
  };

  const onPointerLeave = () => {
    rawX.set(0);
    rawY.set(0);
  };

  return (
    <div
      ref={containerRef}
      onPointerMove={onPointerMove}
      onPointerLeave={onPointerLeave}
      className="relative"
      style={{ perspective: "1200px" }}
    >
      <motion.div
        aria-hidden="true"
        style={prefersReduced ? undefined : { background: radialSpot }}
        className="pointer-events-none absolute -inset-6 rounded-2xl"
      />

      {/* Interactive Hero Preview Switcher Bar */}
      <div className="mb-3 flex flex-wrap items-center justify-between gap-2">
        <div
          role="group"
          aria-label="Preview mode"
          className="inline-flex flex-wrap gap-1 rounded-md border border-chalk/20 bg-obsidian/90 p-1"
        >
          {HERO_MODES.map((mode) => {
            const Icon = mode.icon;
            const active = mode.id === activeId;
            return (
              <button
                key={mode.id}
                type="button"
                aria-pressed={active}
                onClick={() => setActiveId(mode.id)}
                className={`relative inline-flex min-h-[36px] items-center gap-1.5 rounded-sm px-2.5 py-1 text-xs font-medium transition-colors ${
                  active ? "text-sage-ink" : "text-ash hover:text-chalk"
                }`}
              >
                {active && (
                  <motion.span
                    layoutId="hero-mode-pill"
                    transition={
                      prefersReduced
                        ? { duration: 0 }
                        : { type: "spring", stiffness: 360, damping: 28 }
                    }
                    className="absolute inset-0 rounded-sm bg-sage"
                  />
                )}
                <span className="relative z-10 inline-flex items-center gap-1.5">
                  <Icon size={14} weight={active ? "bold" : "regular"} aria-hidden="true" />
                  <span>{mode.label}</span>
                </span>
              </button>
            );
          })}
        </div>
        <span className="font-mono text-[11px] text-ash">{current.note}</span>
      </div>

      {/* Tilting Desktop Stage */}
      <motion.div
        style={prefersReduced ? undefined : { rotateX, rotateY }}
        className="brutal-panel overflow-hidden rounded-lg will-change-transform"
      >
        <AnimatePresence mode="wait" initial={false}>
          <motion.img
            key={current.id}
            src={current.desktopSrc}
            alt={current.desktopAlt}
            width={1280}
            height={800}
            fetchPriority={current.id === "studio" ? "high" : undefined}
            initial={prefersReduced ? { opacity: 1 } : { opacity: 0.7, scale: 0.988 }}
            animate={{ opacity: 1, scale: 1 }}
            exit={prefersReduced ? { opacity: 0 } : { opacity: 0.7, scale: 0.992 }}
            transition={{ duration: prefersReduced ? 0 : 0.24, ease: [0.22, 1, 0.36, 1] }}
            className="block h-auto w-full"
          />
        </AnimatePresence>
      </motion.div>

      {/* Parallax Layered Android Mobile Device Card */}
      <motion.div
        style={prefersReduced ? undefined : { y: phoneParallaxY }}
        className="brutal-panel-sage mt-4 overflow-hidden rounded-lg sm:absolute sm:-bottom-6 sm:right-4 sm:mt-0 sm:w-[190px] lg:w-[210px]"
      >
        <img
          src={current.mobileSrc}
          alt={current.mobileAlt}
          width={390}
          height={844}
          loading="lazy"
          className="block h-auto w-full"
        />
      </motion.div>
    </div>
  );
}
