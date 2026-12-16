import * as React from 'react';
import { Glass, type GlassOptics } from '@samasante/liquid-glass';
import { useTheme } from '@/context/ThemeContext';
import { cn } from '@/lib/utils';

interface LiquidGlassSurfaceProps {
  children: React.ReactNode;
  className?: string;
  radius?: number;
  optics?: Partial<GlassOptics>;
  borderless?: boolean;
}

/**
 * Wraps @samasante/liquid-glass with theme-aware tint and Midnight AMOLED compliance.
 * Used strictly on the top navbar across all pages to keep rendering lightweight.
 */
export function LiquidGlassSurface({
  children,
  className,
  radius = 20,
  optics,
  borderless = false,
}: LiquidGlassSurfaceProps) {
  const { mode, tokens } = useTheme();

  if (mode === 'midnight') {
    return (
      <div
        className={cn(
          'transition-colors',
          borderless
            ? 'bg-midnight-sheet/90'
            : 'bg-[var(--bg)] border border-[var(--border)]',
          className,
        )}
        style={{ borderRadius: radius }}
      >
        {children}
      </div>
    );
  }

  const isDay = mode === 'day';

  return (
    <Glass
      radius={radius}
      optics={{
        mapSize: 160,
        frost: 14,
        strength: 0.045,
        depth: 0.35,
        curvature: 0.25,
        dispersion: 0.12,
        specular: isDay ? 0.55 : 0.35,
        brightness: isDay ? 0.12 : -0.14,
        sheen: isDay ? 0.45 : 0.28,
        sheenDark: isDay,
        ...optics,
      }}
      className={cn('relative overflow-hidden transition-colors', className)}
      style={{
        borderRadius: radius,
        backgroundColor: isDay
          ? `${tokens.surface}CC`
          : `${tokens.surfaceHigh}B8`,
        border: borderless ? 'none' : `1px solid ${tokens.border}`,
      }}
    >
      {children}
    </Glass>
  );
}
