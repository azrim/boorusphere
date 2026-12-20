import { useState } from 'react';
import { motion, useReducedMotion } from 'motion/react';
import { SILK_EASE, SPRING_TACTILE } from '@/lib/motion';
import { cn } from '@/lib/utils';

/**
 * One hue per letter. The values live in index.css (--spectrum-1 to 10,
 * darker under [data-mode="day"]), so a prerendered page paints the right
 * set for the stored mode before scripts run.
 */
export const SPECTRUM_COLORS = [
  'var(--spectrum-1)', // b - Lavender
  'var(--spectrum-2)', // o - Periwinkle
  'var(--spectrum-3)', // o - Pink
  'var(--spectrum-4)', // r - Coral
  'var(--spectrum-5)', // u - Orange
  'var(--spectrum-6)', // s - Amber
  'var(--spectrum-7)', // p - Lime
  'var(--spectrum-8)', // h - Emerald
  'var(--spectrum-9)', // e - Teal
  'var(--spectrum-10)', // r - Sky
  'var(--spectrum-1)', // e - Lavender
];

const LETTERS = 'boorusphere'.split('');

interface BrandWordmarkProps {
  size?: 'nav' | 'hero' | 'footer';
  overrideColors?: string[];
  letterGapPx?: number;
  dimLetters?: boolean;
  interactive?: boolean;
  groupHovered?: boolean;
  restMonochrome?: boolean;
  className?: string;
}

export function BrandWordmark({
  size = 'hero',
  overrideColors,
  letterGapPx = 0,
  dimLetters = false,
  interactive = true,
  groupHovered = false,
  restMonochrome = false,
  className,
}: BrandWordmarkProps) {
  const [hoveredIdx, setHoveredIdx] = useState<number | null>(null);
  const reducedMotion = useReducedMotion();

  const colors =
    overrideColors && overrideColors.length > 0
      ? overrideColors
      : SPECTRUM_COLORS;

  return (
    <motion.span
      animate={{ gap: letterGapPx > 0 ? letterGapPx : 0 }}
      transition={SPRING_TACTILE}
      onMouseLeave={interactive ? () => setHoveredIdx(null) : undefined}
      className={cn(
        'inline-flex items-baseline font-display font-extrabold tracking-[-0.04em] select-none',
        size === 'nav' && 'text-[1.15rem] sm:text-[1.4rem] leading-none',
        size === 'hero' &&
          'text-[clamp(2.9rem,11.2vw,9.25rem)] leading-[0.86]',
        size === 'footer' &&
          'w-full justify-between text-[clamp(3.1rem,13.6vw,12rem)] leading-[0.76]',
        className,
      )}
    >
      {LETTERS.map((char, idx) => {
        const spectrumColor = colors[idx % colors.length];
        const shiftedColor = colors[(idx + 3) % colors.length];
        const restColor = restMonochrome ? 'var(--text)' : spectrumColor;
        const dist =
          interactive && !reducedMotion && hoveredIdx !== null
            ? Math.abs(idx - hoveredIdx)
            : null;
        const isLetterHovered = dist === 0;
        const isWaveActive = interactive && groupHovered && !reducedMotion;

        const targetColor = isLetterHovered
          ? shiftedColor
          : isWaveActive
            ? spectrumColor
            : restColor;

        const targetOpacity = dimLetters
          ? idx % 3 === 1
            ? 0.35
            : idx % 2 === 0
              ? 0.9
              : 0.55
          : 1;

        const isNavWave = size === 'nav' && isWaveActive && dist !== 0;

        let targetY = 0;
        let targetScale = 1;
        let targetRotate = 0;

        if (dist === 0) {
          targetY = size === 'nav' ? -6 : -14;
          targetScale = size === 'nav' ? 1.2 : 1.14;
          targetRotate = -5;
        } else if (dist === 1 && hoveredIdx !== null) {
          targetY = size === 'nav' ? -2.5 : -6;
          targetScale = size === 'nav' ? 1.07 : 1.05;
          targetRotate = size === 'nav' ? 0 : idx < hoveredIdx ? -2 : 2;
        } else if (dist === 2 && size !== 'nav') {
          targetY = -2;
          targetScale = 1.015;
        } else if (isWaveActive) {
          targetY = -5;
          targetScale = 1.05;
        }

        return (
          <motion.span
            key={`${char}-${idx}`}
            onMouseEnter={interactive ? () => setHoveredIdx(idx) : undefined}
            animate={
              isNavWave
                ? {
                    y: [0, -7, -1],
                    scale: [1, 1.16, 1.03],
                    rotate: [0, -6, 0],
                    color: targetColor,
                    opacity: targetOpacity,
                  }
                : {
                    y: targetY,
                    scale: targetScale,
                    rotate: targetRotate,
                    color: targetColor,
                    opacity: targetOpacity,
                  }
            }
            transition={
              isNavWave
                ? {
                    duration: 0.48,
                    delay: idx * 0.032,
                    ease: SILK_EASE,
                  }
                : {
                    ...SPRING_TACTILE,
                    delay:
                      isWaveActive && dist === null ? idx * 0.022 : 0,
                  }
            }
            className="inline-block"
          >
            {char}
          </motion.span>
        );
      })}
    </motion.span>
  );
}
