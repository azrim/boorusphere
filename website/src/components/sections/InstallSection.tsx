import { useState } from 'react';
import {
  ArrowUpRight,
  Download,
  NavArrowDown,
  Refresh,
  SmartphoneDevice,
} from 'iconoir-react';
import { motion } from 'motion/react';
import { useLocale } from '@/context/LocaleContext';
import { HIGHLIGHTS_VERSION } from '@/data/i18n';
import {
  type AbiKey,
  type ReleaseFetchStatus,
  type ReleaseInfo,
  formatBytes,
} from '@/hooks/useLatestRelease';
import { SPRING_FLUID, SPRING_GENTLE, SPRING_TACTILE } from '@/lib/motion';
import { Button } from '@/components/ui/button';
import { FluidPillButton } from '@/components/ui/fluid-pill-button';
import { cn } from '@/lib/utils';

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
        // Fixed zone: the prerender and the browser must print the same day.
        timeZone: 'UTC',
      }).format(new Date(release.publishedAt))
    : null;

  const activeAbiSpec =
    t.install.abis.find((abi) => abi.key === selectedAbi) ?? t.install.abis[0];
  const activeAsset = release.assets[activeAbiSpec.key];
  const sizeLabel = formatBytes(activeAsset.sizeBytes);

  return (
    <section
      id="install"
      className="pt-6 pb-12 sm:pt-8 sm:pb-16"
    >
      <div className="mx-auto w-full max-w-[84rem] px-4 sm:px-6">
        {/* Header + release pill */}
        <div className="flex flex-col gap-4 lg:flex-row lg:items-end lg:justify-between">
          <div>
            <div className="overflow-hidden">
              <motion.h2
                initial={{ y: '105%', opacity: 0 }}
                animate={{ y: '0%', opacity: 1 }}
                transition={SPRING_GENTLE}
                className="font-display text-[clamp(2rem,3.4vw,3.1rem)] font-extrabold leading-[1.05] tracking-tight text-route-install"
              >
                {t.install.heading}
              </motion.h2>
            </div>

            <motion.p
              initial={{ y: 10, opacity: 0 }}
              animate={{ y: 0, opacity: 1 }}
              transition={{ ...SPRING_GENTLE, delay: 0.05 }}
              className="mt-1.5 max-w-xl text-sm leading-relaxed text-[var(--muted)] sm:text-[15px]"
            >
              {t.install.lead}
            </motion.p>
          </div>

          <motion.div
            initial={{ opacity: 0, y: 10 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ ...SPRING_GENTLE, delay: 0.08 }}
            className="flex flex-wrap items-center gap-2.5"
          >
            <div className="inline-flex min-h-11 items-center gap-2.5 rounded-full bg-[var(--surface-low)] px-4 text-xs [[data-mode=midnight]_&]:bg-midnight-low">
              <span className="font-semibold text-[var(--muted)]">
                {__LOCAL_RELEASE__ ? t.install.localTagLabel : t.install.latestTagLabel}
              </span>
              <span className="font-display text-sm font-extrabold tabular-nums text-[var(--text)]">
                {release.tagName}
              </span>
              {formattedDate && (
                <span className="text-[var(--muted)]">{formattedDate}</span>
              )}
            </div>

            <motion.a
              href={release.htmlUrl}
              target="_blank"
              rel="noopener noreferrer"
              whileHover={{ y: -2 }}
              whileTap={{ scale: 0.97 }}
              transition={SPRING_TACTILE}
              className="inline-flex min-h-11 cursor-pointer items-center gap-1.5 rounded-full bg-[var(--surface-low)] px-4 text-xs font-semibold text-[var(--text)] transition-colors hover:bg-[var(--surface-high)] [[data-mode=midnight]_&]:bg-midnight-low"
            >
              <span>{t.install.allReleasesLink}</span>
              <ArrowUpRight aria-hidden="true" className="h-3.5 w-3.5" />
            </motion.a>
          </motion.div>
        </div>

        {/* Main 2-column stage */}
        <div className="mt-6 grid items-start gap-6 lg:grid-cols-12 lg:gap-8">
          {/* Left column: Flat borderless APK download deck + highlights below */}
          <motion.div
            initial={{ opacity: 0, y: 20, scale: 0.97 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            transition={{ ...SPRING_GENTLE, delay: 0.08 }}
            className="min-w-0 lg:col-span-7"
          >
            <div className="rounded-[24px] bg-[var(--surface-low)] p-5 sm:p-6 [[data-mode=midnight]_&]:bg-midnight-low [[data-mode=midnight]_&]:border [[data-mode=midnight]_&]:border-[var(--border)]">
              {status === 'loading' && (
                <div
                  role="status"
                  className="mb-4 rounded-2xl bg-[var(--bg)] px-4 py-2.5 text-xs text-[var(--muted)] [[data-mode=midnight]_&]:bg-[var(--bg)]"
                >
                  {t.install.loadingLabel}
                </div>
              )}

              {status === 'error' && (
                <div
                  role="alert"
                  className="mb-4 flex flex-wrap items-center justify-between gap-3 rounded-2xl bg-[var(--bg)] px-4 py-2.5 text-xs text-[var(--muted)] [[data-mode=midnight]_&]:bg-[var(--bg)]"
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
                className="grid grid-cols-2 gap-1.5 rounded-[20px] bg-[var(--bg)] p-1.5 sm:grid-cols-4 sm:rounded-full sm:p-1 [[data-mode=midnight]_&]:bg-[var(--bg)]"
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
                        'relative inline-flex min-h-11 cursor-pointer items-center justify-center whitespace-nowrap rounded-2xl px-3 font-mono text-xs font-semibold transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-route-install sm:rounded-full sm:text-sm',
                        active
                          ? 'text-on-route-install'
                          : 'text-[var(--muted)] hover:text-[var(--text)]',
                      )}
                    >
                      {active && (
                        <motion.span
                          layoutId="install-abi-pill"
                          transition={SPRING_FLUID}
                          className="absolute inset-0 rounded-2xl bg-route-install sm:rounded-full"
                        />
                      )}
                      <span className="relative z-10">{abi.label}</span>
                    </button>
                  );
                })}
              </div>

              {/* Only the tab indicator animates. Every click uses the selected ABI. */}
              <div
                role="tabpanel"
                aria-label={activeAbiSpec.label}
                className="mt-5 flex min-h-[190px] flex-col justify-between border-t border-[var(--border)] pt-5"
              >
                <div>
                  <div className="flex min-h-6 flex-wrap items-center justify-between gap-2">
                    <div className="flex min-w-0 items-center gap-2">
                      <SmartphoneDevice
                        aria-hidden="true"
                        className="h-5 w-5 shrink-0 text-route-install"
                      />
                      <span className="truncate font-mono text-sm font-semibold text-[var(--text)]">
                        {activeAsset.name}
                      </span>
                    </div>

                    <div className="flex items-center gap-2">
                      {sizeLabel && (
                        <span className="font-mono text-xs tabular-nums text-[var(--muted)]">
                          {sizeLabel}
                        </span>
                      )}
                      <span
                        className={cn(
                          'shrink-0 rounded-full bg-route-install px-2.5 py-0.5 text-xs font-semibold text-on-route-install',
                          !activeAbiSpec.recommended && 'invisible',
                        )}
                      >
                        {t.install.abis.find((abi) => abi.recommended)?.recommended}
                      </span>
                    </div>
                  </div>

                  {/* Overlapping cells reserve the tallest localized description. */}
                  <div className="mt-3 grid">
                    {t.install.abis.map((abi) => (
                      <div
                        key={abi.key}
                        className={cn('col-start-1 row-start-1', abi.key !== selectedAbi && 'invisible')}
                      >
                        <p className="text-sm font-semibold text-[var(--text)]">{abi.audience}</p>
                        <p className="mt-1 text-sm text-[var(--muted)]">{abi.note}</p>
                      </div>
                    ))}
                  </div>
                </div>

                <div className="mt-auto flex flex-wrap items-center gap-3 pt-5">
                  <FluidPillButton
                    href={activeAsset.downloadUrl}
                    bgColor="var(--route-install)"
                    hoverFillColor="var(--cta-install-hover)"
                    textColor="var(--on-route-install)"
                    icon={<Download aria-hidden="true" className="h-4 w-4" />}
                    iconHoverOffset={{ y: 2, scale: 1.08 }}
                    label={`${t.install.downloadButton} ${activeAbiSpec.label}`}
                  />
                </div>
              </div>
            </div>

            {/* Bundled highlights describe one release; any other links out. */}
            {release.version === HIGHLIGHTS_VERSION ? (
              <div className="mt-3 px-1">
                <motion.button
                  type="button"
                  aria-expanded={showHighlights}
                  aria-controls="release-highlights"
                  whileHover={{ x: 2 }}
                  transition={SPRING_TACTILE}
                  onClick={() => setShowHighlights((prev) => !prev)}
                  className="inline-flex min-h-11 cursor-pointer items-center gap-2 text-xs font-semibold text-route-install hover:underline sm:text-sm"
                >
                  <span>
                    {showHighlights
                      ? t.install.highlightsToggleClose
                      : t.install.highlightsToggleOpen}
                  </span>
                  <motion.span
                    aria-hidden="true"
                    animate={{ rotate: showHighlights ? 180 : 0 }}
                    transition={SPRING_TACTILE}
                    className="inline-flex"
                  >
                    <NavArrowDown className="h-4 w-4" />
                  </motion.span>
                </motion.button>

                <div
                  id="release-highlights"
                  aria-hidden={!showHighlights}
                  className={cn(
                    'grid transition-[grid-template-rows,opacity,visibility] duration-300 ease-[cubic-bezier(0.22,1,0.36,1)] motion-reduce:transition-none',
                    showHighlights
                      ? 'visible grid-rows-[1fr] opacity-100'
                      : 'invisible pointer-events-none grid-rows-[0fr] opacity-0',
                  )}
                >
                  <div className="overflow-hidden">
                    <ul
                      className={cn(
                        'mt-2 list-disc space-y-1.5 rounded-[20px] bg-[var(--surface-low)] p-4 pl-9 text-xs leading-relaxed text-[var(--muted)] transition-transform duration-300 ease-[cubic-bezier(0.22,1,0.36,1)] motion-reduce:transition-none sm:text-sm [[data-mode=midnight]_&]:bg-midnight-low',
                        showHighlights ? 'translate-y-0' : '-translate-y-1',
                      )}
                    >
                      {t.install.highlights.map((item) => (
                        <li key={item}>{item}</li>
                      ))}
                    </ul>
                  </div>
                </div>
              </div>
            ) : (
              <a
                href={release.htmlUrl}
                target="_blank"
                rel="noopener noreferrer"
                className="mt-3 inline-flex min-h-11 items-center gap-1.5 px-1 text-xs font-semibold text-route-install hover:underline sm:text-sm"
              >
                <span>{t.install.releaseNotesLink}</span>
                <ArrowUpRight aria-hidden="true" className="h-3.5 w-3.5" />
              </a>
            )}
          </motion.div>

          {/* Right column: synced interactive versionCode matrix with gliding highlight */}
          <motion.div
            initial={{ opacity: 0, y: 20, scale: 0.97 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            transition={{ ...SPRING_GENTLE, delay: 0.12 }}
            className="min-w-0 lg:col-span-5"
          >
            <div className="rounded-[24px] bg-[var(--surface-low)] p-5 [[data-mode=midnight]_&]:bg-midnight-low [[data-mode=midnight]_&]:border [[data-mode=midnight]_&]:border-[var(--border)]">
              <h3 className="font-display text-lg font-extrabold text-[var(--text)]">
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
                      whileHover={{ x: 4 }}
                      whileTap={{ scale: 0.985 }}
                      transition={{
                        ...SPRING_TACTILE,
                        delay: 0.15 + idx * 0.025,
                      }}
                      onClick={() => setSelectedAbi(row.key)}
                      className={cn(
                        'relative flex min-h-11 w-full cursor-pointer items-center justify-between gap-3 rounded-2xl px-4 py-2.5 text-left font-mono text-xs transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-route-install',
                        active
                          ? 'text-[var(--text)]'
                          : 'bg-[var(--bg)] text-[var(--text)] hover:bg-[var(--surface-high)] [[data-mode=midnight]_&]:bg-[var(--bg)]',
                      )}
                    >
                      {active && (
                        <motion.span
                          layoutId="install-version-active"
                          transition={SPRING_FLUID}
                          aria-hidden="true"
                          className="pointer-events-none absolute inset-0 rounded-2xl bg-route-install/15 ring-1 ring-route-install/55"
                        />
                      )}
                      <span className="relative z-10 font-semibold">
                        {row.abi}
                      </span>
                      <span
                        className={cn(
                          'relative z-10 font-semibold tabular-nums',
                          active ? 'text-route-install' : 'text-[var(--muted)]',
                        )}
                      >
                        {row.code}
                      </span>
                    </motion.button>
                  );
                })}
              </div>
            </div>

            <div className="mt-3 rounded-[24px] bg-[var(--surface-low)] p-5 [[data-mode=midnight]_&]:bg-midnight-low [[data-mode=midnight]_&]:border [[data-mode=midnight]_&]:border-[var(--border)]">
              <h3 className="font-display text-lg font-extrabold text-[var(--text)]">
                {t.install.stepsTitle}
              </h3>
              <ol className="mt-3 space-y-2.5 text-sm leading-relaxed text-[var(--muted)]">
                {t.install.steps.map((step, idx) => (
                  <li key={step} className="flex gap-3">
                    <span className="shrink-0 font-semibold tabular-nums text-route-install">
                      {idx + 1}
                    </span>
                    <span>{step}</span>
                  </li>
                ))}
              </ol>
            </div>
          </motion.div>
        </div>
      </div>
    </section>
  );
}
