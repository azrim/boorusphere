import { useCallback, useEffect, useState } from 'react';
import { readRelease, type ReleaseInfo } from '@/data/release';

export type { AbiKey, ReleaseInfo } from '@/data/release';
export type ReleaseFetchStatus = 'loading' | 'ready' | 'error';

const RELEASE_JSON_URL = '/release.json';

export function formatBytes(bytes: number | null): string | null {
  if (!bytes || bytes <= 0) return null;
  const mb = bytes / (1024 * 1024);
  return `${mb.toFixed(1)} MB`;
}

async function fetchRelease(signal?: AbortSignal): Promise<ReleaseInfo> {
  const res = await fetch(RELEASE_JSON_URL, { cache: 'no-cache', signal });
  if (!res.ok) {
    throw new Error(`Release metadata HTTP ${res.status}`);
  }
  return readRelease(await res.json());
}

export function useLatestRelease() {
  const [status, setStatus] = useState<ReleaseFetchStatus>('ready');
  const [release, setRelease] = useState<ReleaseInfo>(__RELEASE_SNAPSHOT__);

  const load = useCallback((signal?: AbortSignal) => {
    fetchRelease(signal).then(
      (next) => {
        setRelease(next);
        setStatus('ready');
      },
      (err: unknown) => {
        if ((err as { name?: string })?.name === 'AbortError') return;
        setRelease(__RELEASE_SNAPSHOT__);
        setStatus('error');
      },
    );
  }, []);

  useEffect(() => {
    const controller = new AbortController();
    fetchRelease(controller.signal).then(
      (next) => setRelease(next),
      (err: unknown) => {
        if ((err as { name?: string })?.name === 'AbortError') return;
        setStatus('error');
      },
    );
    return () => controller.abort();
  }, []);

  return {
    status,
    release,
    retry: () => load(),
  };
}
