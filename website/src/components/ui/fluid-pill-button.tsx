import React, { useState } from 'react';
import { motion, useMotionValue, useSpring } from 'motion/react';
import { cn } from '@/lib/utils';

const SILK_EASE: [number, number, number, number] = [0.22, 1, 0.36, 1];

interface FluidPillButtonProps {
  href: string;
  onClick?: (e: React.MouseEvent<HTMLAnchorElement>) => void;
  bgColor: string;
  hoverFillColor: string;
  textColor: string;
  icon: React.ReactNode;
  iconHoverOffset?: {
    x?: number;
    y?: number;
    scale?: number;
    rotate?: number;
  };
  label: string;
  className?: string;
}

export function FluidPillButton({
  href,
  onClick,
  bgColor,
  hoverFillColor,
  textColor,
  icon,
  iconHoverOffset = { scale: 1.1 },
  label,
  className,
}: FluidPillButtonProps) {
  const [hovered, setHovered] = useState(false);

  const rawX = useMotionValue(0);
  const rawY = useMotionValue(0);
  const springX = useSpring(rawX, { stiffness: 220, damping: 18, mass: 0.5 });
  const springY = useSpring(rawY, { stiffness: 220, damping: 18, mass: 0.5 });

  const handleMouseMove = (e: React.MouseEvent<HTMLAnchorElement>) => {
    const rect = e.currentTarget.getBoundingClientRect();
    const relX = (e.clientX - rect.left) / rect.width - 0.5;
    const relY = (e.clientY - rect.top) / rect.height - 0.5;
    rawX.set(relX * 10);
    rawY.set(relY * 6);
  };

  const handleMouseLeave = () => {
    setHovered(false);
    rawX.set(0);
    rawY.set(0);
  };

  return (
    <motion.a
      href={href}
      onClick={onClick}
      onMouseEnter={() => setHovered(true)}
      onMouseMove={handleMouseMove}
      onMouseLeave={handleMouseLeave}
      onFocus={() => setHovered(true)}
      onBlur={handleMouseLeave}
      style={{
        backgroundColor: bgColor,
        color: textColor,
        x: springX,
        y: springY,
      }}
      whileHover={{ scale: 1.035 }}
      whileTap={{ scale: 0.955 }}
      transition={{ type: 'spring', stiffness: 320, damping: 20 }}
      className={cn(
        'relative inline-flex min-h-12 items-center justify-center gap-2.5 overflow-hidden rounded-full px-6 py-3 text-xs font-bold tracking-wide select-none sm:text-sm',
        className,
      )}
    >
      {/* Liquid fill sweep rising from the bottom */}
      <motion.span
        aria-hidden="true"
        initial={false}
        animate={{
          y: hovered ? '0%' : '105%',
          scale: hovered ? 1.15 : 0.85,
          borderRadius: hovered ? '0%' : '50%',
        }}
        transition={{ duration: 0.44, ease: SILK_EASE }}
        className="pointer-events-none absolute inset-0"
        style={{ backgroundColor: hoverFillColor }}
      />

      {/* Kinetic icon */}
      <motion.span
        animate={
          hovered
            ? iconHoverOffset
            : { x: 0, y: 0, scale: 1, rotate: 0 }
        }
        transition={{ duration: 0.34, ease: SILK_EASE }}
        className="relative z-10 inline-flex shrink-0"
      >
        {icon}
      </motion.span>

      {/* Dual-layer vertical text roll */}
      <span className="relative z-10 inline-flex overflow-hidden leading-[1.2]">
        <motion.span
          animate={{
            y: hovered ? '-115%' : '0%',
            opacity: hovered ? 0 : 1,
          }}
          transition={{ duration: 0.36, ease: SILK_EASE }}
          className="inline-block will-change-transform"
        >
          {label}
        </motion.span>
        <motion.span
          aria-hidden="true"
          animate={{
            y: hovered ? '0%' : '115%',
            opacity: hovered ? 1 : 0,
          }}
          transition={{ duration: 0.36, ease: SILK_EASE }}
          className="absolute inset-0 inline-block will-change-transform"
        >
          {label}
        </motion.span>
      </span>
    </motion.a>
  );
}
