import { useEffect, useMemo, useRef, useState } from 'react';
import { ArrowUpRight, Search, Xmark } from 'iconoir-react';
import { AnimatePresence, motion } from 'motion/react';
import { useLocale } from '@/context/LocaleContext';
import {
  type EngineFamily,
  type PresetBoard,
  PRESET_BOARDS,
  SUPPORTED_ENGINES,
  type SupportedEngine,
} from '@/data/boards';
import { SPRING_FLUID, SPRING_GENTLE, SPRING_TACTILE } from '@/lib/motion';
import { Button } from '@/components/ui/button';
import { cn } from '@/lib/utils';

const ENGINE_FILTERS: ('All' | EngineFamily)[] = [
  'All',
  'Danbooru',
  'Gelbooru',
  'Moebooru',
  'e621',
  'Philomena',
  'Shimmie',
];

function normalizeHost(raw: string): string {
  return raw
    .trim()
    .toLowerCase()
    .replace(/^https?:\/\//, '')
    .replace(/^www\./, '')
    .split('/')[0];
}

export function BoardsSection() {
  const { t } = useLocale();
  const [query, setQuery] = useState('');
  const [engineFilter, setEngineFilter] = useState<'All' | EngineFamily>('All');
  const [hostInput, setHostInput] = useState('danbooru.donmai.us');
  const [inspectedHost, setInspectedHost] = useState('danbooru.donmai.us');
  const [isScanning, setIsScanning] = useState(false);
  const [scanPulseKey, setScanPulseKey] = useState(0);
  const [hoveredEngine, setHoveredEngine] = useState<string | null>(null);
  const [activeEngineNoteKey, setActiveEngineNoteKey] =
    useState<SupportedEngine['noteKey']>('danbooru');
  const scanTimerRef = useRef<number | null>(null);

  useEffect(() => {
    return () => {
      if (scanTimerRef.current !== null) {
        window.clearTimeout(scanTimerRef.current);
      }
    };
  }, []);

  const triggerScan = (rawHost: string) => {
    const clean = normalizeHost(rawHost);
    if (!clean) return;
    setHostInput(clean);
    setScanPulseKey((prev) => prev + 1);
    setIsScanning(true);
    if (scanTimerRef.current !== null) {
      window.clearTimeout(scanTimerRef.current);
    }
    scanTimerRef.current = window.setTimeout(() => {
      setInspectedHost(clean);
      setIsScanning(false);
      scanTimerRef.current = null;
    }, 240);
  };

  const inspectPreset = (board: PresetBoard) => {
    triggerScan(board.host);
  };

  const matchedBoard = useMemo(() => {
    const clean = normalizeHost(inspectedHost);
    return (
      PRESET_BOARDS.find(
        (b) =>
          normalizeHost(b.host) === clean ||
          b.id.toLowerCase() === clean ||
          clean.includes(normalizeHost(b.host)),
      ) ?? null
    );
  }, [inspectedHost]);

  const filteredPresets = useMemo(() => {
    const q = query.trim().toLowerCase();
    return PRESET_BOARDS.filter((board) => {
      const matchesEngine =
        engineFilter === 'All' || board.engine === engineFilter;
      const matchesQuery =
        !q ||
        board.id.toLowerCase().includes(q) ||
        board.host.toLowerCase().includes(q) ||
        board.parserLabel.toLowerCase().includes(q);
      return matchesEngine && matchesQuery;
    });
  }, [query, engineFilter]);

  const inspectorRows = useMemo(() => {
    if (matchedBoard) {
      return [
        { key: t.boards.scanFieldSearch, value: matchedBoard.searchUrl },
        { key: t.boards.scanFieldTags, value: matchedBoard.tagSuggestionUrl },
        { key: t.boards.scanFieldPost, value: matchedBoard.postUrl },
      ];
    }
    return [
      { key: t.boards.scanFieldSearch, value: t.boards.scanCustomSearch },
      { key: t.boards.scanFieldTags, value: t.boards.scanCustomTags },
      { key: t.boards.scanFieldPost, value: t.boards.scanCustomPost },
    ];
  }, [matchedBoard, t]);

  return (
    <section
      id="boards"
      className="pt-6 pb-12 sm:pt-8 sm:pb-16"
    >
      <div className="mx-auto w-full max-w-[84rem] px-4 sm:px-6">
        {/* Compact header + preset search */}
        <div className="flex flex-col gap-4 lg:flex-row lg:items-end lg:justify-between">
          <div>
            <div className="overflow-hidden">
              <motion.h2
                initial={{ y: '105%', opacity: 0 }}
                animate={{ y: '0%', opacity: 1 }}
                transition={SPRING_GENTLE}
                className="font-display text-[clamp(2rem,3.4vw,3.1rem)] font-extrabold leading-[1.05] tracking-tight text-route-boards will-change-transform"
              >
                {t.boards.heading}
              </motion.h2>
            </div>

            <motion.p
              initial={{ y: 10, opacity: 0 }}
              animate={{ y: 0, opacity: 1 }}
              transition={{ ...SPRING_GENTLE, delay: 0.05 }}
              className="mt-1.5 max-w-xl text-sm leading-relaxed text-[var(--muted)] sm:text-[15px]"
            >
              {t.boards.lead}
            </motion.p>
          </div>

          <motion.div
            initial={{ opacity: 0, y: 10 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ ...SPRING_GENTLE, delay: 0.08 }}
            className="relative w-full lg:w-72"
          >
            <label htmlFor="board-search" className="sr-only">
              {t.boards.searchLabel}
            </label>
            <Search
              aria-hidden="true"
              className="pointer-events-none absolute left-3.5 top-1/2 h-4 w-4 -translate-y-1/2 text-[var(--muted)]"
            />
            <input
              id="board-search"
              type="search"
              value={query}
              onChange={(e) => setQuery(e.target.value)}
              placeholder={t.boards.searchPlaceholder}
              className="min-h-11 w-full rounded-full border border-[var(--line)] bg-[var(--surface-low)] pl-10 pr-10 text-sm text-[var(--text)] placeholder:text-[var(--muted)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-route-boards [[data-mode=midnight]_&]:bg-midnight-low"
            />
            {query && (
              <button
                type="button"
                onClick={() => setQuery('')}
                aria-label={t.boards.clearSearch}
                className="absolute right-1.5 top-1/2 inline-flex h-8 w-8 -translate-y-1/2 cursor-pointer items-center justify-center rounded-full text-[var(--muted)] transition-colors hover:text-[var(--text)]"
              >
                <Xmark aria-hidden="true" className="h-4 w-4" />
              </button>
            )}
          </motion.div>
        </div>

        {/* Main 2-column stage */}
        <div className="mt-5 grid items-start gap-6 lg:grid-cols-12 lg:gap-8">
          {/* Left column: Zero-Config Scan Inspector + 8 Engine Families */}
          <div className="min-w-0 lg:col-span-5">
            <motion.div
              initial={{ opacity: 0, y: 18, scale: 0.98 }}
              animate={{ opacity: 1, y: 0, scale: 1 }}
              transition={{ ...SPRING_GENTLE, delay: 0.08 }}
              className="relative overflow-hidden rounded-[22px] bg-[var(--surface-low)] p-4 sm:p-5 [[data-mode=midnight]_&]:bg-midnight-low [[data-mode=midnight]_&]:border [[data-mode=midnight]_&]:border-[var(--border)]"
            >
              {/* Animated probe sweep along top edge */}
              {isScanning && (
                <motion.div
                  key={scanPulseKey}
                  initial={{ scaleX: 0 }}
                  animate={{ scaleX: 1 }}
                  transition={SPRING_FLUID}
                  style={{ transformOrigin: '0% 50%' }}
                  className="absolute inset-x-0 top-0 h-0.5 bg-route-boards"
                />
              )}

              <div className="flex flex-wrap items-center justify-between gap-2">
                <h3 className="font-display text-base font-extrabold text-[var(--text)]">
                  {t.boards.scanTitle}
                </h3>

                <span className="rounded-full bg-route-boards/15 px-2.5 py-0.5 text-xs font-semibold text-route-boards">
                  {isScanning
                    ? t.boards.scanScanning
                    : matchedBoard
                      ? `${t.boards.scanDetected}: ${matchedBoard.parserLabel}`
                      : t.boards.scanCustomBadge}
                </span>
              </div>

              <form
                onSubmit={(e) => {
                  e.preventDefault();
                  triggerScan(hostInput);
                }}
                className="mt-3 flex items-center gap-2"
              >
                <label htmlFor="scan-host-input" className="sr-only">
                  {t.boards.scanInputLabel}
                </label>
                <input
                  id="scan-host-input"
                  type="text"
                  value={hostInput}
                  onChange={(e) => setHostInput(e.target.value)}
                  placeholder={t.boards.scanInputPlaceholder}
                  className="min-h-11 min-w-0 flex-1 rounded-full border border-[var(--line)] bg-[var(--bg)] px-3.5 font-mono text-xs text-[var(--text)] placeholder:text-[var(--muted)] focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-route-boards [[data-mode=midnight]_&]:bg-[var(--bg)]"
                />
                <motion.button
                  type="submit"
                  whileHover={{ scale: 1.03 }}
                  whileTap={{ scale: 0.96 }}
                  transition={SPRING_TACTILE}
                  className="inline-flex min-h-11 shrink-0 cursor-pointer items-center rounded-full bg-route-boards px-4 text-xs font-semibold text-on-route-boards transition-opacity hover:opacity-90"
                >
                  {t.boards.scanAction}
                </motion.button>
              </form>

              <AnimatePresence mode="wait">
                <motion.div
                  key={`${inspectedHost}-${matchedBoard?.id ?? 'custom'}`}
                  initial={{ opacity: 0, y: 6 }}
                  animate={{ opacity: 1, y: 0 }}
                  exit={{ opacity: 0, y: -4 }}
                  transition={SPRING_FLUID}
                  className="mt-3 min-w-0 divide-y divide-[var(--border)] border-t border-[var(--border)]"
                >
                  {inspectorRows.map((row) => (
                    <div
                      key={row.key}
                      className="flex min-w-0 items-center gap-3 py-2"
                    >
                      <span className="w-14 shrink-0 text-xs font-semibold text-route-boards">
                        {row.key}
                      </span>
                      <span
                        title={row.value}
                        className="min-w-0 flex-1 break-all font-mono text-xs text-[var(--muted)]"
                      >
                        {row.value}
                      </span>
                    </div>
                  ))}
                </motion.div>
              </AnimatePresence>

              <p className="mt-2 text-xs text-[var(--muted)]">
                {t.boards.inspectHint}
              </p>
            </motion.div>

            {/* 8 supported engine families */}
            <div className="mt-4">
              <div className="text-xs font-semibold text-[var(--muted)]">
                {t.boards.enginesTitle}
              </div>

              <div
                onMouseLeave={() => setHoveredEngine(null)}
                className="mt-2 grid grid-cols-2 gap-1.5"
              >
                {SUPPORTED_ENGINES.map((engine, idx) => {
                  const isNoteActive = activeEngineNoteKey === engine.noteKey;
                  const isFiltered =
                    Boolean(engine.filterFamily) &&
                    engineFilter === engine.filterFamily;
                  const isHovered = hoveredEngine === engine.name;

                  return (
                    <motion.button
                      key={engine.name}
                      type="button"
                      initial={{ opacity: 0, y: 10 }}
                      animate={{ opacity: 1, y: 0 }}
                      whileHover={{ y: -2 }}
                      whileTap={{ scale: 0.97 }}
                      transition={{
                        ...SPRING_TACTILE,
                        delay: 0.14 + idx * 0.02,
                      }}
                      onMouseEnter={() => setActiveEngineNoteKey(engine.noteKey)}
                      onPointerEnter={() => setHoveredEngine(engine.name)}
                      onFocus={() => setActiveEngineNoteKey(engine.noteKey)}
                      onBlur={() => setHoveredEngine(null)}
                      onClick={() => {
                        setActiveEngineNoteKey(engine.noteKey);
                        if (engine.filterFamily) {
                          setEngineFilter((prev) =>
                            prev === engine.filterFamily
                              ? 'All'
                              : engine.filterFamily!,
                          );
                        }
                      }}
                      className={cn(
                        'relative flex min-h-11 cursor-pointer items-center justify-between gap-2 rounded-full px-3.5 text-left text-xs font-semibold transition-colors',
                        isFiltered
                          ? 'bg-route-boards text-on-route-boards'
                          : isNoteActive
                            ? 'bg-[var(--surface-high)] text-[var(--text)] ring-1 ring-route-boards/45 [[data-mode=midnight]_&]:bg-midnight-high'
                            : 'bg-[var(--surface-low)] text-[var(--text)] [[data-mode=midnight]_&]:bg-midnight-low',
                      )}
                    >
                      {isHovered && !isFiltered && (
                        <motion.span
                          layoutId="boards-engine-hover"
                          transition={SPRING_TACTILE}
                          aria-hidden="true"
                          className="pointer-events-none absolute inset-0 rounded-full bg-[var(--surface-high)] [[data-mode=midnight]_&]:bg-midnight-high"
                        />
                      )}
                      <span className="relative z-10 truncate">
                        {engine.name}
                      </span>
                    </motion.button>
                  );
                })}
              </div>

              <div className="mt-2 min-h-7">
                <AnimatePresence mode="wait">
                  <motion.p
                    key={activeEngineNoteKey}
                    initial={{ opacity: 0, y: 4 }}
                    animate={{ opacity: 1, y: 0 }}
                    exit={{ opacity: 0, y: -3 }}
                    transition={SPRING_FLUID}
                    className="rounded-2xl bg-[var(--surface-low)] px-3.5 py-2.5 text-xs leading-relaxed text-[var(--muted)] [[data-mode=midnight]_&]:bg-midnight-low"
                  >
                    {t.boards.engineNotes[activeEngineNoteKey]}
                  </motion.p>
                </AnimatePresence>
              </div>
            </div>
          </div>

          {/* Right column: borderless preset filter bar + 10 board cards */}
          <div className="min-w-0 lg:col-span-7">
            <motion.div
              initial={{ opacity: 0, y: 12 }}
              animate={{ opacity: 1, y: 0 }}
              transition={{ ...SPRING_GENTLE, delay: 0.08 }}
              className="flex flex-wrap items-center justify-between gap-2"
            >
              <h3 className="text-xs font-semibold text-[var(--muted)]">
                {t.boards.presetsTitle}
              </h3>
              <span className="rounded-full bg-[var(--surface-low)] px-2.5 py-0.5 font-mono text-xs font-semibold tabular-nums text-route-boards [[data-mode=midnight]_&]:bg-midnight-low">
                {filteredPresets.length}/{PRESET_BOARDS.length}
              </span>
            </motion.div>

            {/* Sliding pill engine filter */}
            <motion.div
              initial={{ opacity: 0, y: 10 }}
              animate={{ opacity: 1, y: 0 }}
              transition={{ ...SPRING_GENTLE, delay: 0.1 }}
              className="mt-2.5 flex flex-wrap gap-1.5"
            >
              {ENGINE_FILTERS.map((engine) => {
                const active = engineFilter === engine;
                const label = engine === 'All' ? t.boards.allFilter : engine;
                return (
                  <motion.button
                    key={engine}
                    type="button"
                    aria-pressed={active}
                    whileHover={{ y: -1.5 }}
                    whileTap={{ scale: 0.96 }}
                    transition={SPRING_TACTILE}
                    onClick={() => setEngineFilter(engine)}
                    className={cn(
                      'relative inline-flex min-h-11 cursor-pointer items-center rounded-full px-3.5 text-xs font-semibold transition-colors',
                      active
                        ? 'text-on-route-boards'
                        : 'bg-[var(--surface-low)] text-[var(--muted)] hover:text-[var(--text)] [[data-mode=midnight]_&]:bg-midnight-low',
                    )}
                  >
                    {active && (
                      <motion.span
                        layoutId="boards-filter-pill"
                        transition={SPRING_FLUID}
                        className="absolute inset-0 rounded-full bg-route-boards"
                      />
                    )}
                    <span className="relative z-10">{label}</span>
                  </motion.button>
                );
              })}
            </motion.div>

            {/* Preset board grid or recovery empty state */}
            {filteredPresets.length === 0 ? (
              <motion.div
                initial={{ opacity: 0, y: 10 }}
                animate={{ opacity: 1, y: 0 }}
                transition={SPRING_FLUID}
                className="mt-4 flex flex-col items-start gap-3 rounded-[20px] bg-[var(--surface-low)] p-6 [[data-mode=midnight]_&]:bg-midnight-low"
              >
                <div className="text-base font-semibold text-[var(--text)]">
                  {t.boards.emptyTitle}
                </div>
                <p className="text-sm text-[var(--muted)]">
                  {t.boards.emptyBody}
                </p>
                <Button
                  type="button"
                  size="sm"
                  onClick={() => {
                    setQuery('');
                    setEngineFilter('All');
                  }}
                >
                  {t.boards.clearSearch}
                </Button>
              </motion.div>
            ) : (
              <div className="mt-3 grid gap-2 sm:grid-cols-2">
                {filteredPresets.map((board, idx) => {
                  const isInspected = matchedBoard?.id === board.id;

                  return (
                    <motion.div
                      key={board.id}
                      layout
                      role="button"
                      tabIndex={0}
                      aria-pressed={isInspected}
                      initial={{ opacity: 0, y: 14, scale: 0.96 }}
                      animate={{ opacity: 1, y: 0, scale: 1 }}
                      whileHover={{ y: -3 }}
                      whileTap={{ scale: 0.985 }}
                      transition={{
                        ...SPRING_TACTILE,
                        delay: 0.12 + idx * 0.022,
                      }}
                      onClick={() => inspectPreset(board)}
                      onKeyDown={(e) => {
                        if (
                          e.target === e.currentTarget &&
                          (e.key === 'Enter' || e.key === ' ')
                        ) {
                          e.preventDefault();
                          inspectPreset(board);
                        }
                      }}
                      className={cn(
                        'group flex min-w-0 cursor-pointer flex-col justify-between rounded-[18px] px-3.5 py-2.5 text-left transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-route-boards',
                        isInspected
                          ? 'bg-[var(--surface-high)] ring-1 ring-route-boards/60 [[data-mode=midnight]_&]:bg-midnight-high'
                          : 'bg-[var(--surface-low)] hover:bg-[var(--surface-high)] [[data-mode=midnight]_&]:bg-midnight-low',
                      )}
                    >
                      <div className="flex min-w-0 items-center justify-between gap-2">
                        <a
                          href={board.homepage}
                          target="_blank"
                          rel="noopener noreferrer"
                          onClick={(e) => e.stopPropagation()}
                          className="inline-flex min-w-0 items-center gap-1 text-sm font-semibold text-[var(--text)] transition-colors hover:text-route-boards sm:text-[15px]"
                        >
                          <span className="truncate">{board.id}</span>
                          <ArrowUpRight
                            aria-hidden="true"
                            className="h-3.5 w-3.5 shrink-0 text-[var(--muted)] transition-transform duration-200 group-hover:translate-x-0.5 group-hover:-translate-y-0.5 group-hover:text-route-boards"
                          />
                        </a>

                        <span className="shrink-0 rounded-full bg-route-boards/12 px-2.5 py-0.5 text-xs font-semibold text-route-boards">
                          {board.parserLabel}
                        </span>
                      </div>

                      <div className="mt-1 flex items-center justify-between gap-2">
                        <span className="truncate font-mono text-xs text-[var(--muted)]">
                          {board.host}
                        </span>

                        {board.hasApiKeyLink && board.apiKeyUrl && (
                          <a
                            href={board.apiKeyUrl}
                            target="_blank"
                            rel="noopener noreferrer"
                            onClick={(e) => e.stopPropagation()}
                            className="inline-flex shrink-0 items-center gap-0.5 text-xs font-semibold text-route-boards hover:underline"
                          >
                            <span>{t.boards.apiKeyLink}</span>
                            <ArrowUpRight aria-hidden="true" className="h-3 w-3" />
                          </a>
                        )}
                      </div>
                    </motion.div>
                  );
                })}
              </div>
            )}
          </div>
        </div>
      </div>
    </section>
  );
}
