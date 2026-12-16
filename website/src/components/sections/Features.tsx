import { motion } from 'motion/react';
import { useLocale } from '@/context/LocaleContext';
import { type PastelCardTone, type PastelFeatureCard } from '@/data/i18n';
import { TagsBlockerWorkbench } from '@/components/sections/TagsBlockerWorkbench';
import { cn } from '@/lib/utils';

const SILK_EASE: [number, number, number, number] = [0.22, 1, 0.36, 1];

const CARD_SPRING = {
  type: 'spring' as const,
  stiffness: 260,
  damping: 24,
  mass: 0.85,
};

const CARD_PALETTE: Record<PastelCardTone, { bg: string; deep: string }> = {
  lavender: {
    bg: 'var(--card-lavender)',
    deep: 'var(--card-lavender-ink)',
  },
  periwinkle: {
    bg: 'var(--card-periwinkle)',
    deep: 'var(--card-periwinkle-ink)',
  },
  pink: {
    bg: 'var(--card-pink)',
    deep: 'var(--card-pink-ink)',
  },
  orange: {
    bg: 'var(--card-orange)',
    deep: 'var(--card-orange-ink)',
  },
  lime: {
    bg: 'var(--card-lime)',
    deep: 'var(--card-lime-ink)',
  },
  sky: {
    bg: 'var(--card-sky)',
    deep: 'var(--card-sky-ink)',
  },
};

const CARD_SPANS = [
  'sm:col-span-2 lg:col-span-4',
  'lg:col-span-2',
  'lg:col-span-2',
  'sm:col-span-2 lg:col-span-4',
  'lg:col-span-3',
  'lg:col-span-3',
];

function FeaturePastelCard({
  card,
  index,
}: {
  card: PastelFeatureCard;
  index: number;
}) {
  const palette = CARD_PALETTE[card.tone];
  const spanClass = CARD_SPANS[index % CARD_SPANS.length];

  return (
    <motion.article
      initial={{ opacity: 0, y: 24 }}
      animate={{ opacity: 1, y: 0 }}
      transition={{
        ...CARD_SPRING,
        delay: 0.08 + index * 0.045,
      }}
      className={cn(
        'flex min-h-[15.5rem] flex-col justify-between rounded-[24px] p-6',
        spanClass,
      )}
      style={{
        backgroundColor: palette.bg,
        color: 'var(--card-ink)',
      }}
    >
      <div>
        <h3 className="font-display text-3xl font-extrabold tracking-tight text-card-ink">
          {card.title}
        </h3>
        <p className="mt-2.5 max-w-2xl text-[0.95rem] leading-relaxed text-card-ink/90">
          {card.description}
        </p>
      </div>

      <div className="mt-5 flex flex-wrap gap-1.5">
        {card.tags.map((tag) => (
          <span
            key={tag}
            className="rounded-full border px-3 py-1 text-xs font-semibold"
            style={{
              borderColor: palette.deep,
              color: palette.deep,
            }}
          >
            {tag}
          </span>
        ))}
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
              className="type-section text-route-features will-change-transform"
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

        <div className="mt-10 grid grid-cols-1 gap-5 sm:grid-cols-2 lg:grid-cols-6">
          {t.features.cards.map((card, idx) => (
            <FeaturePastelCard key={card.id} card={card} index={idx} />
          ))}
        </div>

        <TagsBlockerWorkbench />
      </div>
    </section>
  );
}
