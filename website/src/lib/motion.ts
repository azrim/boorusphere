import type * as React from 'react';
import {
  useMotionValue,
  useReducedMotion,
  useSpring,
  useTransform,
} from 'motion/react';

export const SPRING_FLUID = {
  type: 'spring' as const,
  stiffness: 320,
  damping: 28,
  mass: 0.8,
};

export const SPRING_TACTILE = {
  type: 'spring' as const,
  stiffness: 420,
  damping: 26,
  mass: 0.7,
};

export const SPRING_GENTLE = {
  type: 'spring' as const,
  stiffness: 220,
  damping: 24,
  mass: 0.9,
};

export const SILK_EASE: [number, number, number, number] = [0.22, 1, 0.36, 1];

export function useMagnetic(strengthX = 8, strengthY = 5) {
  const reducedMotion = useReducedMotion();
  const rawX = useMotionValue(0);
  const rawY = useMotionValue(0);
  const springConfig = { stiffness: 260, damping: 20, mass: 0.5 };
  const x = useSpring(rawX, springConfig);
  const y = useSpring(rawY, springConfig);

  const onMouseMove = (e: React.MouseEvent<HTMLElement>) => {
    if (reducedMotion) return;
    const rect = e.currentTarget.getBoundingClientRect();
    if (!rect.width || !rect.height) return;
    const relX = (e.clientX - rect.left) / rect.width - 0.5;
    const relY = (e.clientY - rect.top) / rect.height - 0.5;
    rawX.set(relX * strengthX);
    rawY.set(relY * strengthY);
  };

  const onMouseLeave = () => {
    rawX.set(0);
    rawY.set(0);
  };

  return { x, y, onMouseMove, onMouseLeave };
}

export function useTilt3D(maxDeg = 7, shiftPx = 4) {
  const reducedMotion = useReducedMotion();
  const relX = useMotionValue(0);
  const relY = useMotionValue(0);
  const springConfig = { stiffness: 240, damping: 22, mass: 0.65 };
  const smoothX = useSpring(relX, springConfig);
  const smoothY = useSpring(relY, springConfig);

  const rotateX = useTransform(smoothY, [-0.5, 0.5], [maxDeg, -maxDeg]);
  const rotateY = useTransform(smoothX, [-0.5, 0.5], [-maxDeg, maxDeg]);
  const x = useTransform(smoothX, [-0.5, 0.5], [-shiftPx, shiftPx]);
  const y = useTransform(smoothY, [-0.5, 0.5], [-shiftPx, shiftPx]);

  const onMouseMove = (e: React.MouseEvent<HTMLElement>) => {
    if (reducedMotion) return;
    const rect = e.currentTarget.getBoundingClientRect();
    if (!rect.width || !rect.height) return;
    relX.set((e.clientX - rect.left) / rect.width - 0.5);
    relY.set((e.clientY - rect.top) / rect.height - 0.5);
  };

  const onMouseLeave = () => {
    relX.set(0);
    relY.set(0);
  };

  return { rotateX, rotateY, x, y, onMouseMove, onMouseLeave };
}
