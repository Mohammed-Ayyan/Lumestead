"use client";

import { useMemo, useState } from "react";
import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import { CaretDown, MagnifyingGlass } from "@phosphor-icons/react";
import { FAQ_ITEMS } from "@/lib/lumestead-facts";

const CATEGORIES = ["All", "Storage & Pricing", "GitHub Safety", "Google Drive", "Windows", "Privacy"];

export function SupportFaqInteractive() {
  const [query, setQuery] = useState("");
  const [category, setCategory] = useState("All");
  const [openIdx, setOpenIdx] = useState(0);
  const prefersReduced = useReducedMotion();

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    return FAQ_ITEMS.filter((item) => {
      if (category !== "All" && item.category !== category) return false;
      if (!q) return true;
      return (
        item.question.toLowerCase().includes(q) ||
        item.answer.toLowerCase().includes(q) ||
        item.category.toLowerCase().includes(q)
      );
    });
  }, [query, category]);

  return (
    <div className="space-y-6">
      <div className="brutal-panel rounded-lg p-5 sm:p-6">
        <div className="flex flex-col gap-4 md:flex-row md:items-end md:justify-between">
          <div className="w-full md:max-w-md">
            <label
              htmlFor="faq-search-input"
              className="block text-sm font-medium text-chalk"
            >
              Filter help topics
            </label>
            <div className="relative mt-2">
              <MagnifyingGlass
                size={18}
                className="pointer-events-none absolute left-3 top-1/2 -translate-y-1/2 text-ash"
                aria-hidden="true"
              />
              <input
                id="faq-search-input"
                type="search"
                value={query}
                onChange={(e) => setQuery(e.target.value)}
                aria-describedby="faq-search-hint"
                className="min-h-[44px] w-full rounded-sm border border-chalk/25 bg-obsidian py-2 pl-10 pr-4 text-sm text-chalk placeholder:text-ash/70"
                placeholder="Type keywords like SmartScreen, EXIF, or Drive"
              />
            </div>
            <p id="faq-search-hint" className="mt-1.5 text-xs text-ash">
              Instant local search across setup, GitHub permissions, and Google Drive limits.
            </p>
          </div>

          <div className="flex flex-wrap gap-2" role="group" aria-label="FAQ categories">
            {CATEGORIES.map((cat) => {
              const active = category === cat;
              return (
                <button
                  key={cat}
                  type="button"
                  aria-pressed={active}
                  onClick={() => setCategory(cat)}
                  className={`min-h-[40px] rounded-sm border px-3 py-1.5 text-xs font-semibold transition-colors ${
                    active
                      ? "border-sage bg-sage text-sage-ink"
                      : "border-chalk/20 bg-surface text-ash hover:border-chalk/40 hover:text-chalk"
                  }`}
                >
                  {cat}
                </button>
              );
            })}
          </div>
        </div>
      </div>

      {filtered.length === 0 ? (
        <div className="rounded-lg border border-chalk/20 bg-surface p-8 text-center">
          <p className="text-base font-semibold text-chalk">
            No matching questions found
          </p>
          <p className="mt-2 text-sm text-ash">
            Clear your filter or open an issue on GitHub for direct assistance.
          </p>
          <button
            type="button"
            onClick={() => {
              setQuery("");
              setCategory("All");
            }}
            className="mt-5 inline-flex min-h-[44px] items-center rounded-sm border border-sage bg-sage px-4 py-2 text-sm font-semibold text-sage-ink"
          >
            Reset filters
          </button>
        </div>
      ) : (
        <div className="space-y-3">
          {filtered.map((item, idx) => {
            const expanded = openIdx === idx;
            const panelId = `faq-panel-${idx}`;
            return (
              <div
                key={item.question}
                className="rounded-lg border border-chalk/20 bg-surface transition-colors hover:border-chalk/35"
              >
                <h3>
                  <button
                    type="button"
                    aria-expanded={expanded}
                    aria-controls={panelId}
                    onClick={() => setOpenIdx(expanded ? -1 : idx)}
                    className="flex min-h-[56px] w-full items-center justify-between gap-4 px-5 py-4 text-left text-base font-semibold text-chalk hover:text-sage"
                  >
                    <span>
                      <span className="mr-3 font-mono text-xs text-sage">
                        {item.category}
                      </span>
                      {item.question}
                    </span>
                    <CaretDown
                      size={18}
                      weight="bold"
                      aria-hidden="true"
                      className={`shrink-0 text-ash transition-transform duration-200 ${
                        expanded ? "rotate-180 text-sage" : ""
                      }`}
                    />
                  </button>
                </h3>
                <AnimatePresence initial={false}>
                  {expanded && (
                    <motion.div
                      id={panelId}
                      initial={prefersReduced ? { opacity: 1 } : { opacity: 0, height: 0 }}
                      animate={{ opacity: 1, height: "auto" }}
                      exit={prefersReduced ? { opacity: 0 } : { opacity: 0, height: 0 }}
                      transition={{ duration: prefersReduced ? 0 : 0.22 }}
                      className="overflow-hidden border-t border-chalk/10"
                    >
                      <p className="px-5 py-4 text-sm leading-relaxed text-ash">
                        {item.answer}
                      </p>
                    </motion.div>
                  )}
                </AnimatePresence>
              </div>
            );
          })}
        </div>
      )}
    </div>
  );
}
