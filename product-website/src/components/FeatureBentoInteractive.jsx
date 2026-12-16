"use client";

import { useState } from "react";
import { AnimatePresence, motion, useReducedMotion } from "motion/react";
import { CaretDown } from "@phosphor-icons/react";
import { CORE_FEATURES } from "@/lib/lumestead-facts";

export function FeatureBentoInteractive() {
  const [expandedId, setExpandedId] = useState(null);
  const prefersReduced = useReducedMotion();

  return (
    <div className="mt-10 grid grid-cols-1 gap-6 lg:grid-cols-12">
      {CORE_FEATURES.map((feat, i) => {
        const isOpen = expandedId === feat.id;
        return (
          <motion.article
            key={feat.id}
            initial={prefersReduced ? { opacity: 1 } : { opacity: 0.92, y: 16 }}
            whileInView={{ opacity: 1, y: 0 }}
            viewport={{ once: true, amount: 0.08 }}
            transition={{
              duration: prefersReduced ? 0 : 0.48,
              delay: prefersReduced ? 0 : i * 0.06,
              ease: [0.22, 1, 0.36, 1],
            }}
            className={`${feat.span} brutal-panel group flex flex-col justify-between overflow-hidden rounded-lg transition-colors duration-200 hover:border-sage/60`}
          >
            <div className="p-6">
              <div className="flex items-start justify-between gap-4">
                <h3 className="text-xl font-semibold text-chalk transition-colors group-hover:text-sage">
                  {feat.title}
                </h3>
                <button
                  type="button"
                  aria-expanded={isOpen}
                  aria-controls={`bento-detail-${feat.id}`}
                  onClick={() => setExpandedId(isOpen ? null : feat.id)}
                  className="inline-flex min-h-[36px] shrink-0 items-center gap-1 rounded-sm border border-chalk/20 bg-obsidian px-2.5 py-1 font-mono text-[11px] font-medium text-chalk transition-colors hover:border-sage hover:text-sage"
                >
                  <span>{isOpen ? "Hide note" : "Details"}</span>
                  <CaretDown
                    size={13}
                    weight="bold"
                    aria-hidden="true"
                    className={`transition-transform duration-200 ${
                      isOpen ? "rotate-180 text-sage" : ""
                    }`}
                  />
                </button>
              </div>

              <p className="mt-2 text-sm leading-relaxed text-ash">
                {feat.summary}
              </p>

              <AnimatePresence initial={false}>
                {isOpen && (
                  <motion.div
                    id={`bento-detail-${feat.id}`}
                    initial={prefersReduced ? { opacity: 1 } : { opacity: 0, height: 0 }}
                    animate={{ opacity: 1, height: "auto" }}
                    exit={prefersReduced ? { opacity: 0 } : { opacity: 0, height: 0 }}
                    transition={{ duration: prefersReduced ? 0 : 0.22 }}
                    className="overflow-hidden"
                  >
                    <p className="mt-3 rounded-sm border border-sage/35 bg-moss/40 px-3.5 py-2.5 font-mono text-xs leading-relaxed text-sage">
                      {feat.detail}
                    </p>
                  </motion.div>
                )}
              </AnimatePresence>
            </div>

            <div className="overflow-hidden border-t border-chalk/15 bg-obsidian px-4 pt-4">
              <img
                src={feat.image}
                alt={feat.imageAlt}
                loading="lazy"
                width={1280}
                height={800}
                className="block h-[240px] w-full rounded-t-sm border border-b-0 border-chalk/20 object-cover object-top transition-transform duration-500 ease-out group-hover:scale-[1.02] sm:h-[270px]"
              />
            </div>
          </motion.article>
        );
      })}
    </div>
  );
}
