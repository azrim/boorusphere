import { useState } from 'react';
import { motion } from 'motion/react';
import { cn } from '@/lib/utils';

export const SPECTRUM_COLORS = [
  '#bf9ff1', // b - Lavender
  '#7193ed', // o - Periwinkle
  '#f9c3d6', // o - Pink
  '#e15e42', // r - Coral
  '#f78d2c', // u - Orange
  '#ffc700', // s - Amber
  '#82d25d', // p - Lime
  '#15ad70', // h - Emerald
  '#68d0ca', // e - Teal
  '#73bde7', // r - Sky
  '#bf9ff1', // e - Lavender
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

  const colors =
    overrideColors && overrideColors.length > 0
      ? overrideColors
      : SPECTRUM_COLORS;

  return (
    <motion.span
      animate={{ gap: letterGapPx > 0 ? letterGapPx : 0 }}
      transition={{ type: 'spring', stiffness: 320, damping: 26 }}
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
        const isLetterHovered = interactive && hoveredIdx === idx;
        const isWaveActive = interactive && groupHovered;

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

        const isNavWave = size === 'nav' && isWaveActive && !isLetterHovered;

        return (
          <motion.span
            key={`${char}-${idx}`}
            onMouseEnter={interactive ? () => setHoveredIdx(idx) : undefined}
            onMouseLeave={interactive ? () => setHoveredIdx(null) : undefined}
            animate={
              isLetterHovered
                ? {
                    y: size === 'nav' ? -6 : -10,
                    scale: size === 'nav' ? 1.2 : 1.12,
                    rotate: -5,
                    color: targetColor,
                    opacity: targetOpacity,
                  }
                : isNavWave
                  ? {
                      y: [0, -7, -1],
                      scale: [1, 1.16, 1.03],
                      rotate: [0, -6, 0],
                      color: targetColor,
                      opacity: targetOpacity,
                    }
                  : {
                      y: isWaveActive ? -5 : 0,
                      scale: isWaveActive ? 1.05 : 1,
                      rotate: 0,
                      color: targetColor,
                      opacity: targetOpacity,
                    }
            }
            transition={
              isNavWave
                ? {
                    duration: 0.48,
                    delay: idx * 0.032,
                    ease: [0.22, 1, 0.36, 1],
                  }
                : {
                    type: 'spring',
                    stiffness: 340,
                    damping: 20,
                    mass: 0.65,
                    delay: isWaveActive && !isLetterHovered ? idx * 0.025 : 0,
                  }
            }
            className="inline-block will-change-transform"
          >
            {char}
          </motion.span>
        );
      })}
    </motion.span>
  );
}
