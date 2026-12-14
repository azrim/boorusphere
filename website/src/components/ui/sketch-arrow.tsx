import { cn } from '@/lib/utils';

interface SketchArrowProps {
  variant?: 'up-right' | 'down-right' | 'loop-left';
  className?: string;
}

export function SketchArrow({
  variant = 'down-right',
  className,
}: SketchArrowProps) {
  if (variant === 'up-right') {
    return (
      <svg
        aria-hidden="true"
        viewBox="0 0 72 56"
        fill="none"
        className={cn('h-11 w-14 shrink-0', className)}
      >
        <path
          d="M6 48C14 34 26 24 62 12"
          stroke="currentColor"
          strokeWidth="1.75"
          strokeLinecap="round"
        />
        <path
          d="M52 7L64 11.5L56.5 21.5"
          stroke="currentColor"
          strokeWidth="1.75"
          strokeLinecap="round"
          strokeLinejoin="round"
        />
      </svg>
    );
  }

  if (variant === 'loop-left') {
    return (
      <svg
        aria-hidden="true"
        viewBox="0 0 74 58"
        fill="none"
        className={cn('h-12 w-14 shrink-0', className)}
      >
        <path
          d="M62 46C42 48 25 39 29 27C32 19 42 23 38 30C33 38 18 28 16 8"
          stroke="currentColor"
          strokeWidth="1.75"
          strokeLinecap="round"
        />
        <path
          d="M9 15L16 6.5L24 14"
          stroke="currentColor"
          strokeWidth="1.75"
          strokeLinecap="round"
          strokeLinejoin="round"
        />
      </svg>
    );
  }

  return (
    <svg
      aria-hidden="true"
      viewBox="0 0 72 44"
      fill="none"
      className={cn('h-9 w-14 shrink-0', className)}
    >
      <path
        d="M5 10C18 14 23 26 16 25C10 24 15 13 30 16C45 19 54 27 65 34"
        stroke="currentColor"
        strokeWidth="1.75"
        strokeLinecap="round"
      />
      <path
        d="M57 36.5L66.5 34.5L62.5 25.5"
        stroke="currentColor"
        strokeWidth="1.75"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </svg>
  );
}
