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
import { Button } from '@/components/ui/button';
import { SketchArrow } from '@/components/ui/sketch-arrow';
import { cn } from '@/lib/utils';

const SILK_EASE: [number, number, number, number] = [0.22, 1, 0.36, 1];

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
      transition={{ duration: 0.4, delay: 0.28, ease: SILK_EASE }}
      className="mt-14 scroll-mt-24 sm:mt-16"
    >
      {/* Compact editorial header row + sliding Hide/Inspect toggle */}
      <div className="flex flex-col gap-3 lg:flex-row lg:items-end lg:justify-between">
        <div>
          <div className="mb-1 inline-flex items-center gap-2 text-[#f9c3d6]">
            <span className="font-hand text-lg leading-none sm:text-xl">
              {t.features.blockerHandNote}
            </span>
            <SketchArrow
              variant="down-right"
              className="h-5 w-7 translate-y-0.5"
            />
          </div>

          <h3 className="font-display text-2xl font-bold tracking-tight text-[#f9c3d6] sm:text-3xl">
            {t.features.blockerTitle}
          </h3>
          <p className="mt-1 max-w-2xl text-sm leading-relaxed text-[var(--muted)]">
            {t.features.blockerLead}
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2.5">
          <span className="inline-flex min-h-9 items-center rounded-full bg-[var(--surface-low)] px-3.5 font-mono text-xs font-semibold text-[var(--text)] [[data-mode=midnight]_&]:bg-[#141416]">
            {visibleCount} / {REAL_BLOCKER_POSTS.length}{' '}
            {t.features.blockerVisibleCount}
          </span>

          <div className="inline-flex shrink-0 items-center rounded-full bg-[var(--surface-low)] p-1 [[data-mode=midnight]_&]:bg-[#141416]">
            <button
              type="button"
              aria-pressed={!inspectBlocked}
              onClick={() => setInspectBlocked(false)}
              className={cn(
                'relative inline-flex min-h-8 cursor-pointer items-center gap-1.5 rounded-full px-3.5 text-xs font-semibold transition-colors',
                !inspectBlocked
                  ? 'text-[#121213]'
                  : 'text-[var(--muted)] hover:text-[var(--text)]',
              )}
            >
              {!inspectBlocked && (
                <motion.span
                  layoutId="blocker-inspect-pill"
                  transition={{ type: 'spring', stiffness: 420, damping: 32 }}
                  className="absolute inset-0 rounded-full bg-[#f9c3d6]"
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
                'relative inline-flex min-h-8 cursor-pointer items-center gap-1.5 rounded-full px-3.5 text-xs font-semibold transition-colors',
                inspectBlocked
                  ? 'text-[#121213]'
                  : 'text-[var(--muted)] hover:text-[var(--text)]',
              )}
            >
              {inspectBlocked && (
                <motion.span
                  layoutId="blocker-inspect-pill"
                  transition={{ type: 'spring', stiffness: 420, damping: 32 }}
                  className="absolute inset-0 rounded-full bg-[#bf9ff1]"
                />
              )}
              <Eye aria-hidden="true" className="relative z-10 h-3.5 w-3.5" />
              <span className="relative z-10">{t.features.blockerInspectShow}</span>
            </button>
          </div>
        </div>
      </div>

      {/* Borderless command strip */}
      <div className="mt-4 rounded-[22px] bg-[var(--surface-low)] p-3.5 sm:p-4 [[data-mode=midnight]_&]:bg-[#141416]">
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
            className="min-h-10 flex-1 rounded-full bg-[var(--bg)] px-4 font-mono text-sm text-[var(--text)] placeholder:text-[var(--muted)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#f9c3d6] [[data-mode=midnight]_&]:bg-black"
          />
          <motion.button
            type="button"
            whileHover={{ scale: 1.02 }}
            whileTap={{ scale: 0.96 }}
            onClick={() => setRule('')}
            className="inline-flex min-h-10 cursor-pointer items-center justify-center gap-1.5 rounded-full bg-[var(--bg)] px-4 text-xs font-semibold text-[var(--text)] transition-colors hover:bg-[var(--surface-high)] [[data-mode=midnight]_&]:bg-black"
          >
            <Refresh aria-hidden="true" className="h-3.5 w-3.5" />
            <span>{t.features.blockerReset}</span>
          </motion.button>
        </div>

        <div className="mt-2.5 flex flex-wrap items-center justify-between gap-2">
          <div className="flex flex-wrap items-center gap-1.5">
            <span className="text-xs font-medium text-[var(--muted)]">
              {t.features.blockerPresetsLabel}:
            </span>
            {presets.map((preset) => (
              <motion.button
                key={preset.value}
                type="button"
                whileHover={{ y: -1, scale: 1.02 }}
                whileTap={{ scale: 0.97 }}
                transition={{ duration: 0.16, ease: SILK_EASE }}
                onClick={() => setRule(preset.value)}
                className={cn(
                  'min-h-8 cursor-pointer rounded-full px-3 py-1 font-mono text-xs transition-colors',
                  rule === preset.value
                    ? 'bg-[#f9c3d6] font-semibold text-[#121213]'
                    : 'bg-[var(--bg)] text-[var(--muted)] hover:text-[var(--text)] [[data-mode=midnight]_&]:bg-black',
                )}
              >
                {preset.label}
              </motion.button>
            ))}
          </div>

          <div className="flex flex-wrap gap-1.5 font-mono text-[11px] text-[var(--muted)]">
            <span className="rounded-full bg-[var(--bg)] px-2.5 py-0.5 [[data-mode=midnight]_&]:bg-black">
              {t.features.blockerSyntax.andLabel}
            </span>
            <span className="rounded-full bg-[var(--bg)] px-2.5 py-0.5 [[data-mode=midnight]_&]:bg-black">
              {t.features.blockerSyntax.orLabel}
            </span>
            <span className="rounded-full bg-[var(--bg)] px-2.5 py-0.5 [[data-mode=midnight]_&]:bg-black">
              {t.features.blockerSyntax.excludeLabel}
            </span>
          </div>
        </div>

        {/* Parsed rule token readout + click-tag hint */}
        <div className="mt-2.5 flex flex-wrap items-center justify-between gap-2 rounded-2xl bg-[var(--bg)] px-3.5 py-2 text-xs [[data-mode=midnight]_&]:bg-black">
          <div className="flex flex-wrap items-center gap-2">
            <span className="font-semibold uppercase tracking-wider text-[var(--muted)]">
              {t.features.blockerParsedLabel}:
            </span>
            {branches.length === 0 ? (
              <span className="text-[var(--muted)]">
                {t.features.blockerEmptyRule}
              </span>
            ) : (
              <div className="flex flex-wrap items-center gap-1.5 font-mono">
                {branches.map((branch, bIdx) => (
                  <div
                    key={`${bIdx}-${branch.map((tok) => tok.tag).join('-')}`}
                    className="flex flex-wrap items-center gap-1.5"
                  >
                    {bIdx > 0 && (
                      <span className="rounded-full bg-[#ffc700]/20 px-2 py-0.5 text-[11px] font-bold text-[#ffc700]">
                        OR
                      </span>
                    )}
                    {branch.map((tok, tIdx) => (
                      <span
                        key={`${tok.tag}-${tIdx}`}
                        className="inline-flex items-center gap-1"
                      >
                        {tIdx > 0 && (
                          <span className="text-[10px] text-[var(--muted)]">
                            AND
                          </span>
                        )}
                        <span
                          className={cn(
                            'rounded-full px-2.5 py-0.5 text-[11px] font-semibold',
                            tok.negated
                              ? 'bg-[#15ad70]/20 text-[#15ad70]'
                              : 'bg-[#f9c3d6]/20 text-[#f9c3d6]',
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

          <span className="font-hand text-sm text-[var(--muted)]">
            {t.features.blockerClickTagHint}
          </span>
        </div>
      </div>

      {/* Real Android emulator Safebooru artwork grid directly on obsidian canvas */}
      <div className="mt-4">
        <AnimatePresence mode="popLayout">
          {displayedPosts.length === 0 ? (
            <motion.div
              key="blocker-empty-state"
              initial={{ opacity: 0, scale: 0.96, y: 8 }}
              animate={{ opacity: 1, scale: 1, y: 0 }}
              exit={{ opacity: 0, scale: 0.96, y: -8 }}
              transition={{ duration: 0.24, ease: SILK_EASE }}
              className="flex flex-col items-start gap-3 rounded-[20px] bg-[var(--surface-low)] p-6 [[data-mode=midnight]_&]:bg-[#141416]"
            >
              <div className="font-display text-lg font-bold text-[var(--text)]">
                {t.features.blockerHiddenTitle}
              </div>
              <p className="text-sm text-[var(--muted)]">
                {t.features.blockerHiddenBody}{' '}
                <code className="rounded bg-[var(--bg)] px-2 py-0.5 font-mono text-xs text-[#f9c3d6]">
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
              className="grid gap-3 sm:grid-cols-2 lg:grid-cols-3"
            >
              <AnimatePresence mode="popLayout">
                {displayedPosts.map(({ post, blocked, matchedTags }) => (
                  <motion.div
                    key={post.id}
                    layout
                    initial={{ opacity: 0, scale: 0.94 }}
                    animate={{ opacity: 1, scale: 1 }}
                    exit={{ opacity: 0, scale: 0.9 }}
                    transition={{ duration: 0.24, ease: SILK_EASE }}
                    className="overflow-hidden rounded-[20px] bg-[var(--surface-low)] p-2.5 [[data-mode=midnight]_&]:bg-[#141416]"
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
                          'h-full w-full object-cover transition-all duration-300',
                          blocked && 'scale-[0.98] opacity-35 blur-[6px]',
                        )}
                      />

                      {/* Authentic Boorusphere corner badges */}
                      <span className="absolute left-2 top-2 rounded-full bg-black/65 px-2 py-0.5 font-mono text-[10px] font-bold text-[#f1f1f4]">
                        {post.rating}
                      </span>
                      <span className="absolute right-2 top-2 rounded-full bg-black/65 px-2 py-0.5 font-mono text-[10px] font-semibold text-[#f1f1f4]">
                        {post.format}
                      </span>
                      <span className="absolute bottom-2 right-2 rounded-full bg-black/65 px-2 py-0.5 font-mono text-[10px] text-[#f1f1f4]">
                        {post.dimensions}
                      </span>

                      {blocked && (
                        <div className="absolute inset-0 flex flex-col items-center justify-center gap-1 p-3 text-center">
                          <span className="rounded-full bg-[#f9c3d6] px-3 py-1 text-[11px] font-bold uppercase tracking-wider text-[#121213]">
                            {t.features.blockerBlockedBadge}
                          </span>
                          {matchedTags.length > 0 && (
                            <span className="rounded-full bg-black/75 px-2.5 py-0.5 font-mono text-[10px] text-[#f9c3d6]">
                              {matchedTags.join(' + ')}
                            </span>
                          )}
                        </div>
                      )}
                    </div>

                    <div className="mt-2 px-1">
                      <div className="flex items-center justify-between gap-2 font-mono text-[11px] font-semibold text-[var(--muted)]">
                        <span className="text-[var(--text)]">#{post.id}</span>
                        <span>{post.serverId}</span>
                      </div>

                      <div className="mt-1.5 flex flex-wrap gap-1">
                        {post.tags.map((tag) => {
                          const isNeg = activeTokens.neg.has(tag);
                          const isPos = activeTokens.pos.has(tag);
                          return (
                            <button
                              key={tag}
                              type="button"
                              onClick={() => toggleTagInRule(tag)}
                              className={cn(
                                'cursor-pointer rounded-full px-2 py-0.5 font-mono text-[10px] font-medium transition-colors',
                                isPos
                                  ? 'bg-[#f9c3d6]/25 text-[#f9c3d6] ring-1 ring-[#f9c3d6]/60'
                                  : isNeg
                                    ? 'bg-[#15ad70]/25 text-[#15ad70] ring-1 ring-[#15ad70]/60'
                                    : 'bg-[var(--bg)] text-[var(--muted)] hover:text-[var(--text)] [[data-mode=midnight]_&]:bg-black',
                              )}
                            >
                              {tag}
                            </button>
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
