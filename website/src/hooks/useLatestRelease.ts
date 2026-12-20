import { useCallback, useEffect, useState } from 'react';

export type AbiKey = 'arm64' | 'armeabi' | 'x86_64' | 'universal';

export interface ApkAssetInfo {
  abi: AbiKey;
  name: string;
  downloadUrl: string;
  sizeBytes: number | null;
}

export interface ReleaseInfo {
  tagName: string;
  version: string;
  publishedAt: string | null;
  htmlUrl: string;
  body: string | null;
  assets: Record<AbiKey, ApkAssetInfo>;
  isFallback: boolean;
}

export type ReleaseFetchStatus = 'loading' | 'ready' | 'error';

const RELEASES_PAGE = 'https://github.com/azrim/boorusphere/releases/latest';
const RELEASE_JSON_URL = '/release.json';

interface ReleaseSnapshotAsset {
  name: string;
  browser_download_url: string;
  size: number;
}

export interface ReleaseSnapshotResponse {
  tag_name: string;
  html_url?: string;
  published_at?: string;
  body?: string;
  assets?: ReleaseSnapshotAsset[];
}

const ABI_PATTERNS: Record<AbiKey, string> = {
  arm64: 'arm64-v8a',
  armeabi: 'armeabi-v7a',
  x86_64: 'x86_64',
  universal: 'universal',
};

/**
 * Maps a GitHub release payload onto the four APK variants. A variant the
 * payload lacks points at the release's conventional asset name.
 */
function toReleaseInfo(
  json: ReleaseSnapshotResponse,
  isFallback: boolean,
): ReleaseInfo {
  const version = json.tag_name.replace(/^v/, '');
  const base = `https://github.com/azrim/boorusphere/releases/download/${json.tag_name}`;
  const assets = Array.isArray(json.assets) ? json.assets : [];
  const pick = (abi: AbiKey): ApkAssetInfo => {
    const pattern = ABI_PATTERNS[abi];
    const hit = assets.find(
      (a) => a.name.endsWith('.apk') && a.name.includes(pattern),
    );
    if (hit) {
      return {
        abi,
        name: hit.name,
        downloadUrl: hit.browser_download_url,
        sizeBytes: hit.size,
      };
    }
    const name = `boorusphere-${version}-${pattern}.apk`;
    return { abi, name, downloadUrl: `${base}/${name}`, sizeBytes: null };
  };
  return {
    tagName: json.tag_name,
    version,
    publishedAt: json.published_at || null,
    htmlUrl: json.html_url || RELEASES_PAGE,
    body: json.body || null,
    isFallback,
    assets: {
      arm64: pick('arm64'),
      armeabi: pick('armeabi'),
      x86_64: pick('x86_64'),
      universal: pick('universal'),
    },
  };
}

/** The release.json the site was built with, inlined by vite.config.ts. */
function buildFallbackRelease(): ReleaseInfo {
  return toReleaseInfo(__RELEASE_SNAPSHOT__, true);
}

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
  return toReleaseInfo((await res.json()) as ReleaseSnapshotResponse, false);
}

export function useLatestRelease() {
  const [status, setStatus] = useState<ReleaseFetchStatus>('ready');
  const [release, setRelease] = useState<ReleaseInfo>(buildFallbackRelease);

  const load = useCallback((signal?: AbortSignal) => {
    fetchRelease(signal).then(
      (next) => {
        setRelease(next);
        setStatus('ready');
      },
      (err: unknown) => {
        if ((err as { name?: string })?.name === 'AbortError') return;
        setRelease(buildFallbackRelease());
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
