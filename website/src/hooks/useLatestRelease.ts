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

function buildFallbackRelease(): ReleaseInfo {
  const ver = '3.2.1';
  const base = `https://github.com/azrim/boorusphere/releases/download/v${ver}`;
  return {
    tagName: `v${ver}`,
    version: ver,
    publishedAt: '2026-12-10T11:39:12Z',
    htmlUrl: `https://github.com/azrim/boorusphere/releases/tag/v${ver}`,
    body: null,
    isFallback: true,
    assets: {
      arm64: {
        abi: 'arm64',
        name: `boorusphere-${ver}-arm64-v8a.apk`,
        downloadUrl: `${base}/boorusphere-${ver}-arm64-v8a.apk`,
        sizeBytes: 26924763,
      },
      armeabi: {
        abi: 'armeabi',
        name: `boorusphere-${ver}-armeabi-v7a.apk`,
        downloadUrl: `${base}/boorusphere-${ver}-armeabi-v7a.apk`,
        sizeBytes: 25218211,
      },
      x86_64: {
        abi: 'x86_64',
        name: `boorusphere-${ver}-x86_64.apk`,
        downloadUrl: `${base}/boorusphere-${ver}-x86_64.apk`,
        sizeBytes: 28490461,
      },
      universal: {
        abi: 'universal',
        name: `boorusphere-${ver}-universal.apk`,
        downloadUrl: `${base}/boorusphere-${ver}-universal.apk`,
        sizeBytes: 74447869,
      },
    },
  };
}

interface ReleaseSnapshotAsset {
  name: string;
  browser_download_url: string;
  size: number;
}

interface ReleaseSnapshotResponse {
  tag_name: string;
  html_url?: string;
  published_at?: string;
  body?: string;
  assets?: ReleaseSnapshotAsset[];
}

function matchAbiAsset(
  assets: ReleaseSnapshotAsset[],
  pattern: string,
  abi: AbiKey,
  fallback: ApkAssetInfo,
): ApkAssetInfo {
  const hit = assets.find(
    (a) => a.name.endsWith('.apk') && a.name.includes(pattern),
  );
  if (!hit) return fallback;
  return {
    abi,
    name: hit.name,
    downloadUrl: hit.browser_download_url,
    sizeBytes: hit.size,
  };
}

export function formatBytes(bytes: number | null): string | null {
  if (!bytes || bytes <= 0) return null;
  const mb = bytes / (1024 * 1024);
  return `${mb.toFixed(1)} MB`;
}

export function useLatestRelease() {
  const [status, setStatus] = useState<ReleaseFetchStatus>('ready');
  const [release, setRelease] = useState<ReleaseInfo>(buildFallbackRelease);

  const load = useCallback(async (signal?: AbortSignal) => {
    try {
      const res = await fetch(RELEASE_JSON_URL, {
        cache: 'no-cache',
        signal,
      });
      if (!res.ok) {
        throw new Error(`Release metadata HTTP ${res.status}`);
      }
      const json = (await res.json()) as ReleaseSnapshotResponse;
      const fallback = buildFallbackRelease();
      const version = json.tag_name.replace(/^v/, '');
      const assets = Array.isArray(json.assets) ? json.assets : [];

      setRelease({
        tagName: json.tag_name,
        version,
        publishedAt: json.published_at || fallback.publishedAt,
        htmlUrl: json.html_url || RELEASES_PAGE,
        body: json.body || null,
        isFallback: false,
        assets: {
          arm64: matchAbiAsset(
            assets,
            'arm64-v8a',
            'arm64',
            fallback.assets.arm64,
          ),
          armeabi: matchAbiAsset(
            assets,
            'armeabi-v7a',
            'armeabi',
            fallback.assets.armeabi,
          ),
          x86_64: matchAbiAsset(
            assets,
            'x86_64',
            'x86_64',
            fallback.assets.x86_64,
          ),
          universal: matchAbiAsset(
            assets,
            'universal',
            'universal',
            fallback.assets.universal,
          ),
        },
      });
      setStatus('ready');
    } catch (err) {
      if ((err as { name?: string })?.name === 'AbortError') return;
      setRelease(buildFallbackRelease());
      setStatus('error');
    }
  }, []);

  useEffect(() => {
    const controller = new AbortController();
    void load(controller.signal);
    return () => controller.abort();
  }, [load]);

  return {
    status,
    release,
    retry: () => void load(),
  };
}
