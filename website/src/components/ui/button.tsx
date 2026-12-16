import * as React from 'react';
import { Slot } from '@radix-ui/react-slot';
import { cva, type VariantProps } from 'class-variance-authority';
import { cn } from '@/lib/utils';

const buttonVariants = cva(
  'inline-flex items-center justify-center gap-2 whitespace-nowrap font-semibold transition-colors duration-150 focus-visible:outline-2 focus-visible:outline-offset-2 disabled:pointer-events-none disabled:opacity-45 select-none',
  {
    variants: {
      variant: {
        primary:
          'bg-[var(--accent)] text-[var(--on-accent)] hover:opacity-92 active:scale-[0.98]',
        tonal:
          'bg-[var(--surface-highest)] text-[var(--text)] hover:bg-[var(--accent-soft)] hover:text-[var(--accent-text)]',
        outline:
          'border border-[var(--line)] bg-transparent text-[var(--text)] hover:bg-[var(--surface-high)]',
        ghost:
          'bg-transparent text-[var(--text)] hover:bg-[var(--surface-high)]',
      },
      size: {
        sm: 'min-h-11 rounded-lg px-3.5 text-sm',
        md: 'min-h-11 rounded-xl px-5 text-sm',
        lg: 'min-h-12 rounded-xl px-6 text-base',
        icon: 'h-11 w-11 rounded-xl p-0',
      },
    },
    defaultVariants: {
      variant: 'primary',
      size: 'md',
    },
  },
);

export interface ButtonProps
  extends React.ButtonHTMLAttributes<HTMLButtonElement>,
    VariantProps<typeof buttonVariants> {
  asChild?: boolean;
}

export const Button = React.forwardRef<HTMLButtonElement, ButtonProps>(
  ({ className, variant, size, asChild = false, ...props }, ref) => {
    const Comp = asChild ? Slot : 'button';
    return (
      <Comp
        ref={ref}
        className={cn(buttonVariants({ variant, size, className }))}
        {...props}
      />
    );
  },
);
Button.displayName = 'Button';
