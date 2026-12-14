import { useState } from 'react';
import { motion } from 'motion/react';
import { useLocale } from '@/context/LocaleContext';
import { type PastelCardTone, type PastelFeatureCard } from '@/data/i18n';
import { TagsBlockerWorkbench } from '@/components/sections/TagsBlockerWorkbench';

const SILK_EASE: [number, number, number, number] = [0.22, 1, 0.36, 1];

const CARD_SPRING = {
  type: 'spring' as const,
  stiffness: 260,
  damping: 24,
  mass: 0.85,
};

const CARD_PALETTE: Record<PastelCardTone, { bg: string; deep: string }> = {
  lavender: { bg: '#bf9ff1', deep: '#3b1170' },
  periwinkle: { bg: '#7193ed', deep: '#0b1182' },
  pink: { bg: '#f9c3d6', deep: '#6e1135' },
  orange: { bg: '#f78d2c', deep: '#471d00' },
  lime: { bg: '#82d25d', deep: '#0c3b07' },
  sky: { bg: '#73bde7', deep: '#08324d' },
};

const SKETCH_PATHS = [
  {
    curve: 'M14 54 C36 62, 66 54, 62 34 C58 18, 42 28, 52 44 C66 64, 126 14, 174 42',
    head: 'M165 44 L175 43 L172 33',
  },
  {
    curve: 'M18 28 C44 10, 88 20, 84 44 C80 62, 56 54, 68 36 C86 12, 136 18, 172 48',
    head: 'M162 48 L173 49 L170 38',
  },
  {
    curve: 'M16 48 C48 22, 72 60, 102 38 C124 22, 114 10, 102 22 C88 36, 124 52, 174 30',
    head: 'M165 26 L175 29 L169 38',
  },
  {
    curve: 'M20 56 C40 16, 86 16, 94 42 C98 54, 78 58, 76 42 C72 18, 132 14, 170 40',
    head: 'M161 42 L171 41 L168 31',
  },
  {
    curve: 'M16 36 C44 58, 86 48, 82 26 C78 12, 58 20, 66 36 C78 60, 134 22, 174 44',
    head: 'M165 47 L175 45 L171 35',
  },
  {
    curve: 'M22 44 C52 12, 92 48, 114 26 C128 12, 108 6, 102 24 C96 44, 138 52, 172 32',
    head: 'M163 29 L173 31 L169 40',
  },
];

function FeaturePastelCard({
  card,
  index,
}: {
  card: PastelFeatureCard;
  index: number;
}) {
  const [hovered, setHovered] = useState(false);
  const palette = CARD_PALETTE[card.tone];
  const sketch = SKETCH_PATHS[index % SKETCH_PATHS.length];

  return (
    <motion.article
      tabIndex={0}
      onMouseEnter={() => setHovered(true)}
      onMouseLeave={() => setHovered(false)}
      onFocus={() => setHovered(true)}
      onBlur={() => setHovered(false)}
      initial={{ opacity: 0, y: 28, scale: 0.96 }}
      animate={{ opacity: 1, y: 0, scale: 1 }}
      whileHover={{
        scale: 0.975,
        transition: { type: 'spring', stiffness: 340, damping: 24 },
      }}
      transition={{
        ...CARD_SPRING,
        delay: 0.1 + index * 0.055,
      }}
      className="relative flex min-h-[24rem] flex-col justify-between overflow-hidden rounded-[24px] p-6 outline-none focus-visible:ring-2 focus-visible:ring-[var(--accent)] will-change-transform"
      style={{
        backgroundColor: palette.bg,
        color: '#121213',
      }}
    >
      <div
        aria-hidden="true"
        className="pointer-events-none absolute inset-x-5 top-4 h-40 select-none"
        style={{ color: palette.deep }}
      >
        <svg
          viewBox="0 0 220 72"
          fill="none"
          className="h-20 w-full max-w-[230px]"
        >
          <motion.path
            d={sketch.curve}
            stroke="currentColor"
            strokeWidth="1.5"
            strokeLinecap="round"
            initial={false}
            animate={{
              pathLength: hovered ? 1 : 0,
              opacity: hovered ? 0.5 : 0,
            }}
            transition={{
              pathLength: { duration: hovered ? 0.54 : 0.22, ease: SILK_EASE },
              opacity: { duration: hovered ? 0.24 : 0.18, ease: SILK_EASE },
            }}
          />
          <motion.path
            d={sketch.head}
            stroke="currentColor"
            strokeWidth="1.5"
            strokeLinecap="round"
            strokeLinejoin="round"
            initial={false}
            animate={{
              pathLength: hovered ? 1 : 0,
              opacity: hovered ? 0.5 : 0,
            }}
            transition={{
              pathLength: {
                duration: hovered ? 0.2 : 0.15,
                delay: hovered ? 0.4 : 0,
                ease: SILK_EASE,
              },
              opacity: {
                duration: 0.16,
                delay: hovered ? 0.38 : 0,
              },
            }}
          />
        </svg>

        <motion.span
          initial={false}
          animate={{
            opacity: hovered ? 0.72 : 0,
            y: hovered ? 0 : 8,
            rotate: -5,
          }}
          transition={{
            duration: 0.28,
            delay: hovered ? 0.05 : 0,
            ease: SILK_EASE,
          }}
          className="font-hand absolute left-1 top-14 inline-block text-[13px] leading-none tracking-[0.05em] uppercase"
        >
          {card.sketchNotes[0]}
        </motion.span>

        <motion.span
          initial={false}
          animate={{
            opacity: hovered ? 0.72 : 0,
            y: hovered ? 0 : 8,
            rotate: 7,
          }}
          transition={{
            duration: 0.28,
            delay: hovered ? 0.11 : 0,
            ease: SILK_EASE,
          }}
          className="font-hand absolute right-2 top-16 inline-block text-[13px] leading-none tracking-[0.05em] uppercase"
        >
          {card.sketchNotes[1]}
        </motion.span>

        <motion.span
          initial={false}
          animate={{
            opacity: hovered ? 0.68 : 0,
            y: hovered ? 0 : 8,
            rotate: -1,
          }}
          transition={{
            duration: 0.28,
            delay: hovered ? 0.17 : 0,
            ease: SILK_EASE,
          }}
          className="font-hand absolute left-6 top-24 inline-block max-w-[15rem] text-center text-[13px] leading-tight tracking-[0.05em] uppercase"
        >
          {card.sketchNotes[2]}
        </motion.span>
      </div>

      <div className="relative z-10 flex items-center justify-end">
        <span
          className="text-xs font-semibold lowercase"
          style={{ color: palette.deep }}
        >
          {card.status}
        </span>
      </div>

      <div className="relative z-10 mt-auto pt-28">
        <div className="flex items-baseline gap-1">
          <h3 className="font-display text-3xl font-extrabold tracking-tight text-[#121213]">
            {card.title}
          </h3>
          <sup
            className="font-mono text-xs font-bold"
            style={{ color: palette.deep }}
          >
            {card.num}
          </sup>
        </div>

        <p className="mt-3 text-[0.95rem] leading-relaxed text-[#121213]/90">
          {card.description}
        </p>

        <div className="mt-5 flex flex-wrap gap-1.5">
          {card.tags.map((tag) => (
            <span
              key={tag}
              className="rounded-full border px-3 py-1 text-[11px] font-bold tracking-wider uppercase"
              style={{
                borderColor: `${palette.deep}66`,
                color: palette.deep,
              }}
            >
              {tag}
            </span>
          ))}
        </div>
      </div>
    </motion.article>
  );
}

export function Features() {
  const { t } = useLocale();

  return (
    <section
      id="features"
      className="scroll-mt-24 pt-10 pb-16 sm:pt-14 sm:pb-24"
    >
      <div className="mx-auto max-w-[84rem] px-4 sm:px-6">
        <div className="max-w-2xl">
          <div className="overflow-hidden">
            <motion.h2
              initial={{ y: '105%', opacity: 0 }}
              animate={{ y: '0%', opacity: 1 }}
              transition={{ duration: 0.44, ease: SILK_EASE }}
              className="type-section text-[#7193ed] will-change-transform"
            >
              {t.features.heading}
            </motion.h2>
          </div>
          <motion.p
            initial={{ y: 12, opacity: 0 }}
            animate={{ y: 0, opacity: 1 }}
            transition={{ duration: 0.38, delay: 0.08, ease: SILK_EASE }}
            className="mt-3 text-base leading-relaxed text-[var(--muted)] sm:text-lg"
          >
            {t.features.lead}
          </motion.p>
        </div>

        <div className="mt-12 grid grid-cols-1 gap-6 sm:grid-cols-2 lg:grid-cols-3">
          {t.features.cards.map((card, idx) => (
            <FeaturePastelCard key={card.id} card={card} index={idx} />
          ))}
        </div>

        <TagsBlockerWorkbench />
      </div>
    </section>
  );
}
