const ABI_NAMES = {
  arm64: 'arm64-v8a',
  armeabi: 'armeabi-v7a',
  x86_64: 'x86_64',
  universal: 'universal',
};

export type AbiKey = keyof typeof ABI_NAMES;

interface Snapshot {
  tag_name: string;
  html_url: string;
  published_at: string;
  assets: {
    name: string;
    browser_download_url: string;
    size: number;
    state?: string;
  }[];
}

/** Vite and the client only offer links present in a complete release. */
export function readRelease(json: Snapshot, expectedTag?: string) {
  const { tag_name: tagName, published_at: publishedAt, html_url: htmlUrl } = json;
  if (!/^v\d+\.\d+\.\d+$/.test(tagName) || (expectedTag && tagName !== expectedTag)) {
    throw new Error(`Expected ${expectedTag || 'a release tag'}, received ${tagName}`);
  }
  if (!Array.isArray(json.assets) || !htmlUrl || !Number.isFinite(Date.parse(publishedAt))) {
    throw new Error(`Incomplete release metadata for ${tagName}`);
  }
  const version = tagName.slice(1);
  const pick = (abi: AbiKey) => {
    const name = `boorusphere-${version}-${ABI_NAMES[abi]}.apk`;
    const asset = json.assets.find((a) => a.name === name);
    if (
      !asset ||
      !Number.isSafeInteger(asset.size) ||
      asset.size <= 0 ||
      (asset.state !== undefined && asset.state !== 'uploaded') ||
      !asset.browser_download_url?.endsWith(`/releases/download/${tagName}/${name}`)
    ) {
      throw new Error(`Missing or incomplete APK: ${name}`);
    }
    return { name, downloadUrl: asset.browser_download_url, sizeBytes: asset.size };
  };
  return {
    tagName, version, htmlUrl, publishedAt,
    assets: {
      arm64: pick('arm64'),
      armeabi: pick('armeabi'),
      x86_64: pick('x86_64'),
      universal: pick('universal'),
    },
  };
}

export type ReleaseInfo = ReturnType<typeof readRelease>;
