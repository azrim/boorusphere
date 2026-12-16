import React, { useState } from 'react';
import { motion } from 'motion/react';
import { SPRING_FLUID, SPRING_TACTILE, useMagnetic } from '@/lib/motion';
import { cn } from '@/lib/utils';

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
  const magnetic = useMagnetic(10, 6);
  const handleMouseMove = magnetic.onMouseMove;

  const handleMouseLeave = () => {
    setHovered(false);
    magnetic.onMouseLeave();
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
        x: magnetic.x,
        y: magnetic.y,
      }}
      whileHover={{ scale: 1.035 }}
      whileTap={{ scale: 0.955 }}
      transition={SPRING_TACTILE}
      className={cn(
        'relative inline-flex min-h-12 items-center justify-center gap-2.5 overflow-hidden whitespace-nowrap rounded-full px-6 py-3 text-xs font-semibold select-none sm:text-sm',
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
        }}
        transition={SPRING_FLUID}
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
        transition={SPRING_FLUID}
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
          transition={SPRING_FLUID}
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
          transition={SPRING_FLUID}
          className="absolute inset-0 inline-block will-change-transform"
        >
          {label}
        </motion.span>
      </span>
    </motion.a>
  );
}
