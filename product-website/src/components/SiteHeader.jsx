"use client";

import { useEffect, useRef, useState } from "react";
import Link from "next/link";
import { usePathname } from "next/navigation";
import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import {
  ArrowUpRight,
  GithubLogo,
  List,
  X,
} from "@phosphor-icons/react";
import { LUMESTEAD_LINKS } from "@/lib/lumestead-facts";
import { ScrollProgressRule } from "@/components/MotionPrimitives";

const NAV_LINKS = [
  { href: "/", label: "Overview" },
  { href: "/downloads", label: "Downloads" },
  { href: "/about", label: "About" },
  { href: "/privacy", label: "Privacy" },
  { href: "/support", label: "Support" },
];

export function SiteHeader() {
  const pathname = usePathname();
  const [menuOpen, setMenuOpen] = useState(false);
  const prefersReduced = useReducedMotion();
  const triggerRef = useRef(null);

  useEffect(() => {
    setMenuOpen(false);
  }, [pathname]);

  useEffect(() => {
    if (!menuOpen) return;
    const onKeyDown = (e) => {
      if (e.key === "Escape") {
        setMenuOpen(false);
        triggerRef.current?.focus();
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [menuOpen]);

  return (
    <header className="sticky top-0 z-40 border-b border-chalk/15 bg-obsidian/95 backdrop-blur-md">
      <ScrollProgressRule />
      <a
        href="#main-content"
        className="skip-link fixed left-4 top-3 z-50 rounded-sm border border-sage bg-obsidian px-4 py-2 text-sm font-medium text-sage"
      >
        Skip to main content
      </a>

      <div className="mx-auto flex h-[72px] max-w-7xl items-center justify-between gap-4 px-4 sm:px-6 lg:px-8">
        <Link
          href="/"
          className="group flex shrink-0 items-center gap-3 text-chalk transition-opacity hover:opacity-95"
        >
          <img
            src="/lumestead-mark.svg"
            alt=""
            width={34}
            height={34}
            className="h-[34px] w-[34px] rounded-md border border-chalk/20 transition-transform duration-200 group-hover:scale-105"
          />
          <span className="text-lg font-semibold tracking-tight text-chalk">
            Lumestead
          </span>
        </Link>

        <nav aria-label="Primary" className="hidden items-center gap-1 md:flex">
          <ul className="flex items-center gap-1">
            {NAV_LINKS.map((item) => {
              const active =
                item.href === "/"
                  ? pathname === "/"
                  : pathname?.startsWith(item.href);
              return (
                <li key={item.href}>
                  <Link
                    href={item.href}
                    aria-current={active ? "page" : undefined}
                    className={`relative inline-flex min-h-[44px] items-center whitespace-nowrap px-3.5 text-sm font-medium transition-colors ${
                      active
                        ? "text-sage"
                        : "text-ash hover:text-chalk"
                    }`}
                  >
                    <span>{item.label}</span>
                    {active && (
                      <motion.span
                        layoutId="nav-active-underline"
                        transition={
                          prefersReduced
                            ? { duration: 0 }
                            : { type: "spring", stiffness: 360, damping: 30 }
                        }
                        aria-hidden="true"
                        className="absolute inset-x-3 bottom-1.5 h-[2.5px] bg-sage"
                      />
                    )}
                  </Link>
                </li>
              );
            })}
          </ul>
        </nav>

        <div className="flex shrink-0 items-center gap-2">
          <a
            href={LUMESTEAD_LINKS.repo}
            target="_blank"
            rel="noopener noreferrer"
            className="inline-flex min-h-[44px] items-center gap-2 whitespace-nowrap rounded-sm border border-chalk/20 bg-surface px-3.5 py-2 text-sm font-medium text-chalk transition-all hover:border-sage hover:text-sage active:translate-y-[1px] active:scale-[0.99]"
          >
            <GithubLogo size={18} weight="bold" aria-hidden="true" />
            <span>GitHub</span>
            <ArrowUpRight size={14} weight="bold" aria-hidden="true" />
          </a>

          <button
            ref={triggerRef}
            type="button"
            aria-expanded={menuOpen}
            aria-controls="mobile-nav-drawer"
            aria-label={menuOpen ? "Close navigation menu" : "Open navigation menu"}
            onClick={() => setMenuOpen((prev) => !prev)}
            className="inline-flex min-h-[44px] min-w-[44px] items-center justify-center rounded-sm border border-chalk/20 bg-surface text-chalk transition-colors hover:border-sage hover:text-sage md:hidden"
          >
            {menuOpen ? (
              <X size={20} weight="bold" aria-hidden="true" />
            ) : (
              <List size={20} weight="bold" aria-hidden="true" />
            )}
          </button>
        </div>
      </div>

      <AnimatePresence initial={false}>
        {menuOpen && (
          <motion.div
            id="mobile-nav-drawer"
            initial={prefersReduced ? { opacity: 1 } : { opacity: 0, height: 0 }}
            animate={{ opacity: 1, height: "auto" }}
            exit={prefersReduced ? { opacity: 0 } : { opacity: 0, height: 0 }}
            transition={{ duration: prefersReduced ? 0 : 0.22, ease: [0.22, 1, 0.36, 1] }}
            className="overflow-hidden border-t border-chalk/15 bg-obsidian md:hidden"
          >
            <nav aria-label="Mobile" className="px-4 pb-5 pt-3">
              <ul className="flex flex-col gap-1">
                {NAV_LINKS.map((item) => {
                  const active =
                    item.href === "/"
                      ? pathname === "/"
                      : pathname?.startsWith(item.href);
                  return (
                    <li key={item.href}>
                      <Link
                        href={item.href}
                        aria-current={active ? "page" : undefined}
                        className={`flex min-h-[44px] items-center justify-between rounded-sm border px-3.5 py-2.5 text-base font-medium transition-colors ${
                          active
                            ? "border-sage bg-moss text-sage"
                            : "border-transparent text-chalk hover:border-chalk/15 hover:bg-surface"
                        }`}
                      >
                        <span>{item.label}</span>
                      </Link>
                    </li>
                  );
                })}
              </ul>
            </nav>
          </motion.div>
        )}
      </AnimatePresence>
    </header>
  );
}
