import { useMemo, useState } from 'react';
import { Eye, EyeClosed, Refresh } from 'iconoir-react';
import { AnimatePresence, motion } from 'motion/react';
import { useLocale } from '@/context/LocaleContext';
import {
  BLOCKER_HIDE_ALL_RULE,
  BLOCKER_RULE_PRESETS,
  DEFAULT_BLOCKER_RULE,
  REAL_BLOCKER_POSTS,
} from '@/data/blockerSamples';
import { SPRING_FLUID, SPRING_GENTLE, SPRING_TACTILE } from '@/lib/motion';
import { Button } from '@/components/ui/button';
import { cn } from '@/lib/utils';

interface RuleToken {
  tag: string;
  negated: boolean;
}

function parseExpressionBranches(expression: string): RuleToken[][] {
  const trimmed = expression.trim().toLowerCase();
  if (!trimmed) return [];
  return trimmed
    .split('~')
    .map((branch) =>
      branch
        .trim()
        .split(/\s+/)
        .filter(Boolean)
        .map((token) =>
          token.startsWith('-') && token.length > 1
            ? { tag: token.slice(1), negated: true }
            : { tag: token, negated: false },
        )
        .filter((t) => t.tag.length > 0 && t.tag !== '-'),
    )
    .filter((tokens) => tokens.length > 0);
}

function evaluateBlocker(
  postTags: string[],
  branches: RuleToken[][],
): { blocked: boolean; matchedTags: string[] } {
  for (const branch of branches) {
    const matchesAll = branch.every((tok) =>
      tok.negated ? !postTags.includes(tok.tag) : postTags.includes(tok.tag),
    );
    if (matchesAll) {
      return {
        blocked: true,
        matchedTags: branch.filter((t) => !t.negated).map((t) => t.tag),
      };
    }
  }
  return { blocked: false, matchedTags: [] };
}

export function TagsBlockerWorkbench() {
  const { t } = useLocale();
  const [rule, setRule] = useState(DEFAULT_BLOCKER_RULE);
  const [inspectBlocked, setInspectBlocked] = useState(false);
  const [hoveredPreset, setHoveredPreset] = useState<string | null>(null);

  const branches = useMemo(() => parseExpressionBranches(rule), [rule]);

  const evaluatedPosts = useMemo(() => {
    return REAL_BLOCKER_POSTS.map((post) => ({
      post,
      ...evaluateBlocker(post.tags, branches),
    }));
  }, [branches]);

  const visibleCount = evaluatedPosts.filter((p) => !p.blocked).length;
  const displayedPosts = inspectBlocked
    ? evaluatedPosts
    : evaluatedPosts.filter((p) => !p.blocked);

  const activeTokens = useMemo(() => {
    const pos = new Set<string>();
    const neg = new Set<string>();
    for (const branch of branches) {
      for (const tok of branch) {
        if (tok.negated) neg.add(tok.tag);
        else pos.add(tok.tag);
      }
    }
    return { pos, neg };
  }, [branches]);

  const toggleTagInRule = (tag: string) => {
    const trimmed = rule.trim();
    if (!trimmed) {
      setRule(tag);
      return;
    }
    const parts = trimmed.split(/\s+/);
    if (parts.includes(tag)) {
      setRule(
        parts
          .filter((p) => p !== tag)
          .join(' ')
          .replace(/~\s*$/, '')
          .trim(),
      );
    } else {
      setRule(`${trimmed} ~ ${tag}`);
    }
  };

  const presets = [
    ...BLOCKER_RULE_PRESETS.map((value) => ({ label: value, value })),
    { label: t.features.blockerPresetAllLabel, value: BLOCKER_HIDE_ALL_RULE },
  ];

  return (
    <motion.div
      id="tags-blocker-workbench"
      initial={{ opacity: 0, y: 20 }}
      animate={{ opacity: 1, y: 0 }}
      transition={{ ...SPRING_GENTLE, delay: 0.22 }}
      className="mt-14 scroll-mt-24 sm:mt-16"
    >
      {/* Header row + sliding Hide/Inspect toggle */}
      <div className="flex flex-col gap-3 lg:flex-row lg:items-end lg:justify-between">
        <div>
          <h3 className="font-display text-2xl font-extrabold tracking-tight text-route-faq sm:text-3xl">
            {t.features.blockerTitle}
          </h3>
          <p className="mt-1 max-w-2xl text-sm leading-relaxed text-[var(--muted)]">
            {t.features.blockerLead}
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2.5">
          <span className="inline-flex min-h-11 items-center rounded-full bg-[var(--surface-low)] px-4 text-xs font-semibold tabular-nums text-[var(--text)] [[data-mode=midnight]_&]:bg-midnight-low">
            {visibleCount} / {REAL_BLOCKER_POSTS.length}{' '}
            {t.features.blockerVisibleCount}
          </span>

          <div className="inline-flex shrink-0 items-center rounded-full bg-[var(--surface-low)] p-1 [[data-mode=midnight]_&]:bg-midnight-low">
            <button
              type="button"
              aria-pressed={!inspectBlocked}
              onClick={() => setInspectBlocked(false)}
              className={cn(
                'relative inline-flex min-h-11 cursor-pointer items-center gap-1.5 rounded-full px-4 text-xs font-semibold transition-colors',
                !inspectBlocked
                  ? 'text-on-route-faq'
                  : 'text-[var(--muted)] hover:text-[var(--text)]',
              )}
            >
              {!inspectBlocked && (
                <motion.span
                  layoutId="blocker-inspect-pill"
                  transition={SPRING_FLUID}
                  className="absolute inset-0 rounded-full bg-route-faq"
                />
              )}
              <EyeClosed aria-hidden="true" className="relative z-10 h-3.5 w-3.5" />
              <span className="relative z-10">{t.features.blockerInspectHide}</span>
            </button>

            <button
              type="button"
              aria-pressed={inspectBlocked}
              onClick={() => setInspectBlocked(true)}
              className={cn(
                'relative inline-flex min-h-11 cursor-pointer items-center gap-1.5 rounded-full px-4 text-xs font-semibold transition-colors',
                inspectBlocked
                  ? 'text-on-route-screens'
                  : 'text-[var(--muted)] hover:text-[var(--text)]',
              )}
            >
              {inspectBlocked && (
                <motion.span
                  layoutId="blocker-inspect-pill"
                  transition={SPRING_FLUID}
                  className="absolute inset-0 rounded-full bg-route-screens"
                />
              )}
              <Eye aria-hidden="true" className="relative z-10 h-3.5 w-3.5" />
              <span className="relative z-10">{t.features.blockerInspectShow}</span>
            </button>
          </div>
        </div>
      </div>

      {/* Flat command strip (single containment surface) */}
      <div className="mt-4 rounded-[22px] bg-[var(--surface-low)] p-4 sm:p-5 [[data-mode=midnight]_&]:bg-midnight-low [[data-mode=midnight]_&]:border [[data-mode=midnight]_&]:border-[var(--border)]">
        <div className="flex flex-col gap-2 sm:flex-row sm:items-center">
          <label htmlFor="tag-blocker-input" className="sr-only">
            {t.features.blockerInputLabel}
          </label>
          <input
            id="tag-blocker-input"
            type="text"
            value={rule}
            onChange={(e) => setRule(e.target.value)}
            placeholder={t.features.blockerPlaceholder}
            className="min-h-11 flex-1 rounded-full border border-[var(--line)] bg-[var(--bg)] px-4 font-mono text-sm text-[var(--text)] placeholder:text-[var(--muted)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-route-faq [[data-mode=midnight]_&]:bg-[var(--bg)]"
          />
          <motion.button
            type="button"
            whileHover={{ scale: 1.03 }}
            whileTap={{ scale: 0.96 }}
            transition={SPRING_TACTILE}
            onClick={() => setRule('')}
            className="inline-flex min-h-11 cursor-pointer items-center justify-center gap-1.5 rounded-full bg-[var(--bg)] px-4 text-xs font-semibold text-[var(--text)] transition-colors hover:bg-[var(--surface-high)] [[data-mode=midnight]_&]:bg-[var(--bg)] [[data-mode=midnight]_&]:border [[data-mode=midnight]_&]:border-[var(--border)]"
          >
            <Refresh aria-hidden="true" className="h-3.5 w-3.5" />
            <span>{t.features.blockerReset}</span>
          </motion.button>
        </div>

        <div className="mt-3 flex flex-col gap-2 sm:flex-row sm:items-center sm:justify-between">
          <div>
            <div className="text-xs font-semibold text-[var(--muted)]">
              {t.features.blockerPresetsLabel}
            </div>
            <div
              onMouseLeave={() => setHoveredPreset(null)}
              className="mt-1.5 flex flex-wrap items-center gap-1.5"
            >
              {presets.map((preset) => {
                const isActive = rule === preset.value;
                const isHovered = hoveredPreset === preset.value;
                return (
                  <motion.button
                    key={preset.value}
                    type="button"
                    whileHover={{ y: -1.5, scale: 1.02 }}
                    whileTap={{ scale: 0.97 }}
                    transition={SPRING_TACTILE}
                    onMouseEnter={() => setHoveredPreset(preset.value)}
                    onFocus={() => setHoveredPreset(preset.value)}
                    onBlur={() => setHoveredPreset(null)}
                    onClick={() => setRule(preset.value)}
                    className={cn(
                      'relative min-h-11 cursor-pointer rounded-full px-3.5 py-1.5 font-mono text-xs transition-colors',
                      isActive
                        ? 'bg-route-faq font-semibold text-on-route-faq'
                        : 'bg-[var(--bg)] text-[var(--muted)] hover:text-[var(--text)] [[data-mode=midnight]_&]:bg-[var(--bg)]',
                    )}
                  >
                    {isHovered && !isActive && (
                      <motion.span
                        layoutId="blocker-preset-hover"
                        transition={SPRING_TACTILE}
                        aria-hidden="true"
                        className="pointer-events-none absolute inset-0 rounded-full bg-[var(--surface-high)] [[data-mode=midnight]_&]:bg-midnight-high"
                      />
                    )}
                    <span className="relative z-10">{preset.label}</span>
                  </motion.button>
                );
              })}
            </div>
          </div>

          <div className="flex flex-wrap gap-1.5 text-xs text-[var(--muted)]">
            <span className="rounded-full bg-[var(--bg)] px-2.5 py-1 [[data-mode=midnight]_&]:bg-[var(--bg)]">
              {t.features.blockerSyntax.andLabel}
            </span>
            <span className="rounded-full bg-[var(--bg)] px-2.5 py-1 [[data-mode=midnight]_&]:bg-[var(--bg)]">
              {t.features.blockerSyntax.orLabel}
            </span>
            <span className="rounded-full bg-[var(--bg)] px-2.5 py-1 [[data-mode=midnight]_&]:bg-[var(--bg)]">
              {t.features.blockerSyntax.excludeLabel}
            </span>
          </div>
        </div>

        {/* Parsed rule token readout divided by hairline (no nested card) */}
        <div className="mt-3.5 flex flex-wrap items-center justify-between gap-2 border-t border-[var(--border)] pt-3 text-xs">
          <div className="flex flex-wrap items-center gap-2">
            <span className="font-semibold text-[var(--muted)]">
              {t.features.blockerParsedLabel}
            </span>
            {branches.length === 0 ? (
              <span className="text-[var(--muted)]">
                {t.features.blockerEmptyRule}
              </span>
            ) : (
              <div className="flex flex-wrap items-center gap-1.5">
                {branches.map((branch, bIdx) => (
                  <div
                    key={`${bIdx}-${branch.map((tok) => tok.tag).join('-')}`}
                    className="flex flex-wrap items-center gap-1.5"
                  >
                    {bIdx > 0 && (
                      <span className="rounded-full bg-route-themes/20 px-2 py-0.5 text-xs font-semibold text-route-themes">
                        OR
                      </span>
                    )}
                    {branch.map((tok, tIdx) => (
                      <span
                        key={`${tok.tag}-${tIdx}`}
                        className="inline-flex items-center gap-1"
                      >
                        {tIdx > 0 && (
                          <span className="text-xs text-[var(--muted)]">
                            AND
                          </span>
                        )}
                        <span
                          className={cn(
                            'rounded-full px-2.5 py-0.5 font-mono text-xs font-semibold',
                            tok.negated
                              ? 'bg-route-boards/20 text-route-boards'
                              : 'bg-route-faq/20 text-route-faq',
                          )}
                        >
                          {tok.negated ? `-${tok.tag}` : tok.tag}
                        </span>
                      </span>
                    ))}
                  </div>
                ))}
              </div>
            )}
          </div>

          <span className="text-xs text-[var(--muted)]">
            {t.features.blockerClickTagHint}
          </span>
        </div>
      </div>

      {/* Real Android emulator Safebooru artwork grid */}
      <div className="mt-4">
        <AnimatePresence mode="popLayout">
          {displayedPosts.length === 0 ? (
            <motion.div
              key="blocker-empty-state"
              initial={{ opacity: 0, scale: 0.96, y: 8 }}
              animate={{ opacity: 1, scale: 1, y: 0 }}
              exit={{ opacity: 0, scale: 0.96, y: -8 }}
              transition={SPRING_FLUID}
              className="flex flex-col items-start gap-3 rounded-[20px] bg-[var(--surface-low)] p-6 [[data-mode=midnight]_&]:bg-midnight-low"
            >
              <div className="font-display text-lg font-extrabold text-[var(--text)]">
                {t.features.blockerHiddenTitle}
              </div>
              <p className="text-sm text-[var(--muted)]">
                {t.features.blockerHiddenBody}{' '}
                <code className="rounded bg-[var(--bg)] px-2 py-0.5 font-mono text-xs text-route-faq">
                  {rule}
                </code>
              </p>
              <Button type="button" size="sm" onClick={() => setRule('')}>
                {t.features.blockerHiddenAction}
              </Button>
            </motion.div>
          ) : (
            <motion.div
              key="blocker-visual-grid"
              layout
              transition={SPRING_FLUID}
              className="grid gap-3 sm:grid-cols-2"
            >
              <AnimatePresence mode="popLayout">
                {displayedPosts.map(({ post, blocked, matchedTags }) => (
                  <motion.div
                    key={post.id}
                    layout
                    initial={{ opacity: 0, scale: 0.94 }}
                    animate={{ opacity: 1, scale: 1 }}
                    exit={{ opacity: 0, scale: 0.9 }}
                    transition={SPRING_FLUID}
                    className="overflow-hidden rounded-[20px] bg-[var(--surface-low)] p-2.5 [[data-mode=midnight]_&]:bg-midnight-low"
                  >
                    <div className="relative h-36 overflow-hidden rounded-[14px] bg-[var(--bg)]">
                      <img
                        src={post.imageSrc}
                        alt={`#${post.id} (${post.serverId})`}
                        width={post.imageWidth}
                        height={post.imageHeight}
                        loading="lazy"
                        style={{ objectPosition: post.objectPosition }}
                        className={cn(
                          'h-full w-full object-cover transition-[transform,opacity,filter] duration-300',
                          blocked && 'scale-[0.98] opacity-35 blur-[6px]',
                        )}
                      />

                      {/* Authentic Boorusphere corner badges */}
                      <span className="absolute left-2 top-2 rounded-full bg-black/70 px-2 py-0.5 font-mono text-xs font-semibold text-media-ink">
                        {post.rating}
                      </span>
                      <span className="absolute right-2 top-2 rounded-full bg-black/70 px-2 py-0.5 font-mono text-xs font-semibold text-media-ink">
                        {post.format}
                      </span>
                      <span className="absolute bottom-2 right-2 rounded-full bg-black/70 px-2 py-0.5 font-mono text-xs text-media-ink">
                        {post.dimensions}
                      </span>

                      {blocked && (
                        <div className="absolute inset-0 flex flex-col items-center justify-center gap-1 p-3 text-center">
                          <span className="rounded-full bg-route-faq px-3 py-1 text-xs font-semibold text-on-route-faq">
                            {t.features.blockerBlockedBadge}
                          </span>
                          {matchedTags.length > 0 && (
                            <span className="rounded-full bg-black/75 px-2.5 py-0.5 font-mono text-xs text-route-faq">
                              {matchedTags.join(' + ')}
                            </span>
                          )}
                        </div>
                      )}
                    </div>

                    <div className="mt-2 px-1">
                      <div className="flex items-center justify-between gap-2 text-xs font-semibold text-[var(--muted)]">
                        <span className="tabular-nums text-[var(--text)]">
                          #{post.id}
                        </span>
                        <span>{post.serverId}</span>
                      </div>

                      <div className="mt-1.5 flex flex-wrap gap-1.5">
                        {post.tags.map((tag) => {
                          const isNeg = activeTokens.neg.has(tag);
                          const isPos = activeTokens.pos.has(tag);
                          return (
                            <motion.button
                              key={tag}
                              type="button"
                              whileHover={{ y: -2, scale: 1.04 }}
                              whileTap={{ scale: 0.94 }}
                              transition={SPRING_TACTILE}
                              onClick={() => toggleTagInRule(tag)}
                              className={cn(
                                'min-h-8 cursor-pointer rounded-full px-2.5 py-1 font-mono text-xs font-semibold transition-colors',
                                isPos
                                  ? 'bg-route-faq/25 text-route-faq ring-1 ring-route-faq/60'
                                  : isNeg
                                    ? 'bg-route-boards/25 text-route-boards ring-1 ring-route-boards/60'
                                    : 'bg-[var(--bg)] text-[var(--muted)] hover:text-[var(--text)] [[data-mode=midnight]_&]:bg-[var(--bg)]',
                              )}
                            >
                              {tag}
                            </motion.button>
                          );
                        })}
                      </div>
                    </div>
                  </motion.div>
                ))}
              </AnimatePresence>
            </motion.div>
          )}
        </AnimatePresence>
      </div>
    </motion.div>
  );
}
