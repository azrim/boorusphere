import { useState } from 'react';
import {
  ArrowUpRight,
  Download,
  NavArrowDown,
  Refresh,
  SmartphoneDevice,
} from 'iconoir-react';
import { AnimatePresence, motion } from 'motion/react';
import { useLocale } from '@/context/LocaleContext';
import {
  type AbiKey,
  type ReleaseFetchStatus,
  type ReleaseInfo,
  formatBytes,
} from '@/hooks/useLatestRelease';
import { Button } from '@/components/ui/button';
import { FluidPillButton } from '@/components/ui/fluid-pill-button';
import { SketchArrow } from '@/components/ui/sketch-arrow';
import { cn } from '@/lib/utils';

const SILK_EASE: [number, number, number, number] = [0.22, 1, 0.36, 1];

const ABI_VERSION_OFFSETS: { key: AbiKey; abi: string; code: string }[] = [
  { key: 'arm64', abi: 'arm64-v8a', code: '2000 + build' },
  { key: 'armeabi', abi: 'armeabi-v7a', code: '1000 + build' },
  { key: 'x86_64', abi: 'x86_64', code: '4000 + build' },
  { key: 'universal', abi: 'universal', code: 'build' },
];

interface InstallSectionProps {
  status: ReleaseFetchStatus;
  release: ReleaseInfo;
  onRetry: () => void;
}

export function InstallSection({
  status,
  release,
  onRetry,
}: InstallSectionProps) {
  const { locale, t } = useLocale();
  const [selectedAbi, setSelectedAbi] = useState<AbiKey>('arm64');
  const [showHighlights, setShowHighlights] = useState(false);

  const formattedDate = release.publishedAt
    ? new Intl.DateTimeFormat(locale === 'id' ? 'id-ID' : 'en-US', {
        year: 'numeric',
        month: 'short',
        day: 'numeric',
      }).format(new Date(release.publishedAt))
    : null;

  const activeAbiSpec =
    t.install.abis.find((abi) => abi.key === selectedAbi) ?? t.install.abis[0];
  const activeAsset = release.assets[activeAbiSpec.key];
  const sizeLabel = formatBytes(activeAsset.sizeBytes);

  return (
    <section
      id="install"
      className="min-h-[calc(100svh-5rem)] pt-6 pb-10 sm:pt-8 sm:pb-12"
    >
      <div className="mx-auto w-full max-w-[84rem] px-4 sm:px-6">
        {/* Compact editorial header + borderless release pill */}
        <div className="flex flex-col gap-4 lg:flex-row lg:items-end lg:justify-between">
          <div>
            <motion.div
              initial={{ opacity: 0, x: -10 }}
              animate={{ opacity: 1, x: 0 }}
              transition={{ duration: 0.34, ease: SILK_EASE }}
              className="mb-1 inline-flex items-center gap-2 text-[#e15e42]"
            >
              <span className="font-hand text-lg leading-none sm:text-xl">
                {t.install.handNote}
              </span>
              <SketchArrow
                variant="down-right"
                className="h-5 w-7 translate-y-0.5"
              />
            </motion.div>

            <div className="overflow-hidden">
              <motion.h2
                initial={{ y: '105%', opacity: 0 }}
                animate={{ y: '0%', opacity: 1 }}
                transition={{ duration: 0.44, ease: SILK_EASE }}
                className="font-display text-[clamp(2rem,3.4vw,3.1rem)] font-bold leading-[1.05] tracking-tight text-[#e15e42] will-change-transform"
              >
                {t.install.heading}
              </motion.h2>
            </div>

            <motion.p
              initial={{ y: 10, opacity: 0 }}
              animate={{ y: 0, opacity: 1 }}
              transition={{ duration: 0.34, delay: 0.06, ease: SILK_EASE }}
              className="mt-1.5 max-w-xl text-sm leading-relaxed text-[var(--muted)] sm:text-[15px]"
            >
              {t.install.lead}
            </motion.p>
          </div>

          <motion.div
            initial={{ opacity: 0, y: 10 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ duration: 0.34, delay: 0.08, ease: SILK_EASE }}
            className="flex flex-wrap items-center gap-2.5"
          >
            <div className="inline-flex min-h-10 items-center gap-2.5 rounded-full bg-[var(--surface-low)] px-4 text-xs [[data-mode=midnight]_&]:bg-[#141416]">
              <span className="font-semibold uppercase tracking-wider text-[var(--muted)]">
                {t.install.latestTagLabel}
              </span>
              <span className="font-display text-sm font-bold text-[var(--text)]">
                {release.tagName}
              </span>
              {formattedDate && (
                <span className="text-[var(--muted)]">· {formattedDate}</span>
              )}
            </div>

            <a
              href={release.htmlUrl}
              target="_blank"
              rel="noopener noreferrer"
              className="inline-flex min-h-10 cursor-pointer items-center gap-1.5 rounded-full bg-[var(--surface-low)] px-4 text-xs font-semibold text-[var(--text)] transition-colors hover:bg-[var(--surface-high)] [[data-mode=midnight]_&]:bg-[#141416]"
            >
              <span>{t.install.allReleasesLink}</span>
              <ArrowUpRight aria-hidden="true" className="h-3.5 w-3.5" />
            </a>
          </motion.div>
        </div>

        {/* Main 2-column stage */}
        <div className="mt-6 grid items-start gap-6 lg:grid-cols-12 lg:gap-8">
          {/* Left column: GPU-composited borderless APK download deck + highlights below */}
          <motion.div
            initial={{ opacity: 0, y: 20, scale: 0.97 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            transition={{ duration: 0.38, delay: 0.1, ease: SILK_EASE }}
            className="min-w-0 lg:col-span-7"
          >
            <div className="rounded-[24px] bg-[var(--surface-low)] p-5 sm:p-6 [[data-mode=midnight]_&]:bg-[#141416]">
              {status === 'loading' && (
                <div
                  role="status"
                  className="mb-4 rounded-2xl bg-[var(--bg)] px-4 py-2.5 text-xs text-[var(--muted)] [[data-mode=midnight]_&]:bg-black"
                >
                  {t.install.loadingLabel}
                </div>
              )}

              {status === 'error' && (
                <div
                  role="alert"
                  className="mb-4 flex flex-wrap items-center justify-between gap-3 rounded-2xl bg-[var(--bg)] px-4 py-2.5 text-xs text-[var(--muted)] [[data-mode=midnight]_&]:bg-black"
                >
                  <span>{t.install.errorNotice}</span>
                  <Button
                    type="button"
                    variant="tonal"
                    size="sm"
                    onClick={onRetry}
                  >
                    <Refresh aria-hidden="true" className="h-3.5 w-3.5" />
                    <span>{t.install.retryButton}</span>
                  </Button>
                </div>
              )}

              {/* Sliding spring ABI tabs: symmetrical 2x2 on mobile, single row on sm+ */}
              <div
                role="tablist"
                aria-label="APK ABI"
                className="grid grid-cols-2 gap-1.5 rounded-[20px] bg-[var(--bg)] p-1.5 sm:grid-cols-4 sm:rounded-full sm:p-1 [[data-mode=midnight]_&]:bg-black"
              >
                {t.install.abis.map((abi) => {
                  const active = selectedAbi === abi.key;
                  return (
                    <button
                      key={abi.key}
                      type="button"
                      role="tab"
                      aria-selected={active}
                      onClick={() => setSelectedAbi(abi.key)}
                      className={cn(
                        'relative inline-flex min-h-9 cursor-pointer items-center justify-center whitespace-nowrap rounded-2xl px-3 font-mono text-xs font-semibold transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#e15e42] sm:rounded-full sm:text-sm',
                        active
                          ? 'text-[#121213]'
                          : 'text-[var(--muted)] hover:text-[var(--text)]',
                      )}
                    >
                      {active && (
                        <motion.span
                          layoutId="install-abi-pill"
                          transition={{
                            type: 'spring',
                            stiffness: 420,
                            damping: 32,
                          }}
                          className="absolute inset-0 rounded-2xl bg-[#e15e42] sm:rounded-full"
                        />
                      )}
                      <span className="relative z-10">{abi.label}</span>
                    </button>
                  );
                })}
              </div>

              {/* Fixed-height ABI detail panel so switching tabs causes 0px layout shift */}
              <AnimatePresence mode="wait">
                <motion.div
                  key={activeAbiSpec.key}
                  role="tabpanel"
                  initial={{ opacity: 0, y: 6 }}
                  animate={{ opacity: 1, y: 0 }}
                  exit={{ opacity: 0, y: -4 }}
                  transition={{ duration: 0.16, ease: SILK_EASE }}
                  className="mt-4 flex min-h-[214px] flex-col justify-between rounded-[20px] bg-[var(--bg)] p-4 sm:p-5 [[data-mode=midnight]_&]:bg-black"
                >
                  <div>
                    <div className="flex min-h-6 flex-wrap items-center justify-between gap-2">
                      <div className="flex min-w-0 items-center gap-2">
                        <SmartphoneDevice
                          aria-hidden="true"
                          className="h-5 w-5 shrink-0 text-[#e15e42]"
                        />
                        <span className="truncate font-mono text-sm font-semibold text-[var(--text)]">
                          {activeAsset.name}
                        </span>
                      </div>

                      {activeAbiSpec.recommended && (
                        <span className="shrink-0 rounded-full bg-[#e15e42] px-2.5 py-0.5 text-xs font-bold text-[#121213]">
                          {activeAbiSpec.recommended}
                        </span>
                      )}
                    </div>

                    <p className="mt-2.5 text-sm font-medium text-[var(--text)]">
                      {activeAbiSpec.audience}
                    </p>
                    <p className="mt-1 text-sm text-[var(--muted)]">
                      {activeAbiSpec.note}
                    </p>
                  </div>

                  <div className="mt-auto pt-4 flex flex-wrap items-center gap-3">
                    <FluidPillButton
                      href={activeAsset.downloadUrl}
                      bgColor="#e15e42"
                      hoverFillColor="#ff7456"
                      textColor="#121213"
                      icon={<Download aria-hidden="true" className="h-4 w-4" />}
                      iconHoverOffset={{ y: 2, scale: 1.08 }}
                      label={`${t.install.downloadButton} ${activeAbiSpec.label}${sizeLabel ? ` (${sizeLabel})` : ''}`}
                    />
                  </div>
                </motion.div>
              </AnimatePresence>
            </div>

            {/* Expandable release highlights kept outside the fixed download deck box */}
            <div className="mt-3 px-1">
              <button
                type="button"
                aria-expanded={showHighlights}
                onClick={() => setShowHighlights((prev) => !prev)}
                className="inline-flex min-h-9 cursor-pointer items-center gap-2 text-xs font-semibold text-[#e15e42] hover:underline sm:text-sm"
              >
                <span>
                  {showHighlights
                    ? t.install.highlightsToggleClose
                    : t.install.highlightsToggleOpen}
                </span>
                <motion.span
                  aria-hidden="true"
                  animate={{ rotate: showHighlights ? 180 : 0 }}
                  transition={{ duration: 0.22, ease: SILK_EASE }}
                  className="inline-flex"
                >
                  <NavArrowDown className="h-4 w-4" />
                </motion.span>
              </button>

              <AnimatePresence initial={false}>
                {showHighlights && (
                  <motion.div
                    initial={{ height: 0, opacity: 0 }}
                    animate={{ height: 'auto', opacity: 1 }}
                    exit={{ height: 0, opacity: 0 }}
                    transition={{ duration: 0.24, ease: SILK_EASE }}
                    className="overflow-hidden"
                  >
                    <div className="mt-2 space-y-2 rounded-[20px] bg-[var(--surface-low)] p-4 text-xs leading-relaxed text-[var(--muted)] sm:text-sm [[data-mode=midnight]_&]:bg-[#141416]">
                      {release.isFallback && (
                        <p className="font-mono text-xs text-[#e15e42]">
                          {t.install.highlightsFallbackNote}
                        </p>
                      )}
                      <ul className="list-disc space-y-1.5 pl-5">
                        {t.install.highlights.map((item) => (
                          <li key={item}>{item}</li>
                        ))}
                      </ul>
                    </div>
                  </motion.div>
                )}
              </AnimatePresence>
            </div>
          </motion.div>

          {/* Right column: synced interactive versionCode matrix */}
          <motion.div
            initial={{ opacity: 0, y: 20, scale: 0.97 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            transition={{ duration: 0.38, delay: 0.14, ease: SILK_EASE }}
            className="min-w-0 lg:col-span-5"
          >
            <div className="rounded-[24px] bg-[var(--surface-low)] p-5 [[data-mode=midnight]_&]:bg-[#141416]">
              <h3 className="font-display text-lg font-bold text-[var(--text)]">
                {t.install.versionCodeTitle}
              </h3>
              <p className="mt-2 text-sm leading-relaxed text-[var(--muted)]">
                {t.install.versionCodeBody}
              </p>

              <div className="mt-4 space-y-2">
                {ABI_VERSION_OFFSETS.map((row, idx) => {
                  const active = selectedAbi === row.key;
                  return (
                    <motion.button
                      key={row.key}
                      type="button"
                      aria-pressed={active}
                      initial={{ opacity: 0, y: 10 }}
                      animate={{ opacity: 1, y: 0 }}
                      whileHover={{ x: 2 }}
                      whileTap={{ scale: 0.985 }}
                      transition={{
                        duration: 0.24,
                        delay: 0.18 + idx * 0.03,
                        ease: SILK_EASE,
                      }}
                      onClick={() => setSelectedAbi(row.key)}
                      className={cn(
                        'flex min-h-11 w-full cursor-pointer items-center justify-between gap-3 rounded-2xl px-4 py-2.5 text-left font-mono text-xs transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-[#e15e42]',
                        active
                          ? 'bg-[#e15e42]/15 text-[var(--text)] ring-1 ring-[#e15e42]/55'
                          : 'bg-[var(--bg)] text-[var(--text)] hover:bg-[var(--surface-high)] [[data-mode=midnight]_&]:bg-black',
                      )}
                    >
                      <span className="inline-flex items-center gap-2 font-semibold">
                        <span
                          aria-hidden="true"
                          className={cn(
                            'h-1.5 w-1.5 rounded-full transition-colors',
                            active ? 'bg-[#e15e42]' : 'bg-[var(--muted)]/50',
                          )}
                        />
                        <span>{row.abi}</span>
                      </span>
                      <span
                        className={cn(
                          'font-medium',
                          active ? 'text-[#e15e42]' : 'text-[var(--muted)]',
                        )}
                      >
                        {row.code}
                      </span>
                    </motion.button>
                  );
                })}
              </div>
            </div>
          </motion.div>
        </div>
      </div>
    </section>
  );
}
