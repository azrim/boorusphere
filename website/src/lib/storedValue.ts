import { useSyncExternalStore } from 'react';

/**
 * A value kept in localStorage that renders as `serverValue` on the server
 * and during hydration, then switches to the stored value without a
 * hydration mismatch.
 */
export function createStoredValue<T extends string>(
  key: string,
  parse: (raw: string | null) => T,
  serverValue: T,
) {
  const listeners = new Set<() => void>();
  let cached: T | undefined;

  const read = (): T => {
    if (cached === undefined) {
      let raw: string | null = null;
      try {
        raw = localStorage.getItem(key);
      } catch {
        // Storage can be blocked; fall back to the parsed default.
      }
      cached = parse(raw);
    }
    return cached;
  };

  const set = (next: T) => {
    cached = next;
    try {
      localStorage.setItem(key, next);
    } catch {
      // Storage can be blocked; the in-memory value still applies.
    }
    listeners.forEach((listener) => listener());
  };

  const subscribe = (listener: () => void) => {
    listeners.add(listener);
    return () => listeners.delete(listener);
  };

  const useValue = (): T =>
    useSyncExternalStore(subscribe, read, () => serverValue);

  return { useValue, set };
}
