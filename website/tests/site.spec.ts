import { readFileSync } from 'node:fs';
import { expect, test } from '@playwright/test';
import { readRelease } from '../src/data/release';

const ROUTES = [
  { path: '/', heading: 'Boorusphere' },
  { path: '/screens/', heading: 'selected screens' },
  { path: '/features/', heading: 'what it does' },
  { path: '/themes/', heading: 'ten curated themes' },
  { path: '/boards/', heading: 'boards and engines' },
  { path: '/install/', heading: 'install on android' },
  { path: '/faq/', heading: 'common questions' },
];

const release = JSON.parse(
  readFileSync(new URL('../public/release.json', import.meta.url), 'utf8'),
) as Parameters<typeof readRelease>[0];
const expectedTag = process.env.EXPECTED_RELEASE_TAG || release.tag_name;

for (const route of ROUTES) {
  test(`${route.path} renders without errors or failed requests`, async ({
    page,
  }) => {
    const problems: string[] = [];
    page.on('console', (m) => {
      if (m.type() === 'error') problems.push(`console: ${m.text()}`);
    });
    page.on('pageerror', (e) => problems.push(`page: ${e.message}`));
    page.on('response', (r) => {
      if (r.status() >= 400) problems.push(`${r.status()} ${r.url()}`);
    });
    page.on('requestfailed', (r) => problems.push(`failed ${r.url()}`));

    await page.goto(route.path);
    await page.waitForLoadState('networkidle');
    await expect(
      page.getByRole('heading', { name: route.heading }).first(),
    ).toBeVisible();
    expect(problems).toEqual([]);
  });
}

test('each route ships its own title and canonical URL', async ({ request }) => {
  for (const route of ROUTES.slice(1)) {
    const html = await (await request.get(route.path)).text();
    expect(html).toContain(
      `<link rel="canonical" href="https://boorusphere.cv${route.path}"`,
    );
  }
});

test('the install button downloads the arm64 APK of the snapshot release', async ({
  page,
}) => {
  await page.goto('/install/');
  const link = page.getByRole('link', { name: /Download arm64-v8a/ });
  await expect(link).toHaveAttribute(
    'href',
    new RegExp(
      `/releases/download/${expectedTag}/boorusphere-.*-arm64-v8a\\.apk$`,
    ),
  );
});

test('release builds reject stale and partial uploads until every APK is ready', () => {
  const incomplete = { ...release, assets: release.assets.slice(0, 3) };
  expect(() => readRelease(release, 'v0.0.0')).toThrow(/Expected/);
  expect(() => readRelease(incomplete, expectedTag)).toThrow(/APK/);
  expect(readRelease(release, expectedTag).tagName).toBe(expectedTag);
});

test('unavailable metadata keeps the built links and offers retry', async ({ page }) => {
  await page.route('**/release.json', (route) => route.fulfill({ status: 503 }));
  await page.goto('/install/');
  await expect(page.getByRole('alert')).toBeVisible();
  await expect(page.getByRole('tabpanel').getByRole('link')).toHaveAttribute(
    'href', readRelease(release, expectedTag).assets.arm64.downloadUrl,
  );
  await page.unroute('**/release.json');
  await page.getByRole('alert').getByRole('button').click();
  await expect(page.getByRole('alert')).toHaveCount(0);
});

for (const reducedMotion of ['reduce', 'no-preference'] as const) {
  test(`rapid APK clicks use the current tab with motion ${reducedMotion}`, async ({ page }) => {
    await page.emulateMedia({ reducedMotion });
    await page.setViewportSize({ width: reducedMotion === 'reduce' ? 1280 : 360, height: 800 });
    await page.goto('/install/');
    await page.waitForLoadState('networkidle');
    const panel = page.getByRole('tabpanel');
    const top = await panel.evaluate((el) => el.querySelector('a')!.offsetTop);
    for (const abi of ['universal', 'x86_64', 'armeabi-v7a', 'arm64-v8a']) {
      await page.getByRole('tab', { name: abi }).click();
      const result = await panel.evaluate((el) => {
        const link = el.querySelector('a')!;
        let clicked = '';
        link.addEventListener('click', (event) => {
          event.preventDefault();
          clicked = link.href;
        }, { once: true });
        link.click();
        return { clicked, top: link.offsetTop };
      });
      const filename = `boorusphere-${expectedTag.slice(1)}-${abi}.apk`;
      expect(result.clicked).toContain(`/releases/download/${expectedTag}/${filename}`);
      expect(result.top).toBe(top);
      await expect(panel.getByRole('link')).toHaveAccessibleName(`Download ${abi}`);
      await expect(panel.getByText(filename)).toBeVisible();
    }
  });
}

test('FAQ loads only its section before navigating to themes', async ({ page }) => {
  const scripts: string[] = [];
  page.on('request', (request) => {
    if (request.resourceType() === 'script') scripts.push(request.url());
  });
  await page.goto('/faq/');
  await page.waitForLoadState('networkidle');
  expect(scripts.some((url) => /FaqSection-/.test(url))).toBe(true);
  expect(scripts.some((url) => /ThemeStudio-|Features-|InstallSection-/.test(url))).toBe(false);
  await page.locator('nav a[href="/themes/"]').click();
  await expect(page.getByRole('heading', { name: 'ten curated themes' })).toBeVisible();
});

for (const theme of ['day-default', 'midnight-dracula']) {
  test(`themes requests only the selected preview for ${theme}`, async ({ page }) => {
    await page.emulateMedia({ colorScheme: 'light' });
    if (theme === 'midnight-dracula') {
      await page.addInitScript(() => {
        localStorage.setItem('boorusphere-mode', 'midnight');
        localStorage.setItem('boorusphere-palette', 'dracula');
      });
    }
    const previews: string[] = [];
    page.on('request', (request) => {
      const { pathname } = new URL(request.url());
      if (pathname.startsWith('/images/themes/')) previews.push(pathname);
    });
    await page.goto('/themes/');
    await page.waitForLoadState('networkidle');
    expect(previews).toEqual([`/images/themes/${theme}.webp`]);
  });
}

test('the tag blocker reads rules like the app', async ({ page }) => {
  await page.goto('/features/');
  const count = page.getByText(/\d \/ 6 visible posts/);
  const rule = page.getByLabel('Tag blocker expression');
  const cases: [string, string][] = [
    ['~undertale ~blue_archive', '4 / 6'],
    ['long_hair -twintails', '5 / 6'],
    ['blonde_hair twintails', '4 / 6'],
    ['long_hair ~undertale', '6 / 6'],
    ['~1girl ~undertale ~blue_archive ~no_humans', '0 / 6'],
  ];
  for (const [value, visible] of cases) {
    await rule.fill(value);
    await expect(count).toHaveText(new RegExp(`^${visible}`));
  }
});

test('old hash links land on their path', async ({ page }) => {
  await page.goto('/#/faq');
  await expect(page).toHaveURL(/\/faq\/$/);
  await expect(
    page.getByRole('heading', { name: 'common questions' }),
  ).toBeVisible();
});

test('no route overflows a 360 px screen', async ({ page }) => {
  await page.setViewportSize({ width: 360, height: 740 });
  for (const route of ROUTES) {
    await page.goto(route.path);
    await page.waitForLoadState('networkidle');
    const overflow = await page.evaluate(
      () => document.documentElement.scrollWidth - window.innerWidth,
    );
    expect(overflow, route.path).toBeLessThanOrEqual(0);
  }
});

test('the not-found page works without JavaScript', async ({ browser }) => {
  const context = await browser.newContext({ javaScriptEnabled: false });
  const page = await context.newPage();
  await page.goto('/404.html');
  await expect(
    page.getByRole('heading', { name: 'Page not found' }),
  ).toBeVisible();
  await expect(page.getByRole('link', { name: 'Choose your APK' })).toHaveAttribute(
    'href',
    '/install/',
  );
  await context.close();
});

test('each route is prerendered with its content', async ({ request }) => {
  for (const route of ROUTES) {
    const html = await (await request.get(route.path)).text();
    const root = html.slice(html.indexOf('<div id="root">'));
    expect(root.length, route.path).toBeGreaterThan(2000);
    expect(root, route.path).not.toContain('<!--$?-->');
    if (route.path !== '/') {
      expect(root, route.path).toContain(route.heading);
    }
  }
});

test('the install page offers the APK without JavaScript', async ({ browser }) => {
  const context = await browser.newContext({ javaScriptEnabled: false });
  const page = await context.newPage();
  await page.goto('/install/');
  await expect(
    page.getByRole('heading', { name: 'install on android' }),
  ).toBeVisible();
  await expect(
    page.getByRole('link', { name: /Download arm64-v8a/ }),
  ).toHaveAttribute('href', /arm64-v8a\.apk$/);
  await context.close();
});

test('stored Day mode and Indonesian hydrate without errors', async ({ browser }) => {
  const context = await browser.newContext();
  await context.addInitScript(() => {
    localStorage.setItem('boorusphere-mode', 'day');
    localStorage.setItem('boorusphere-lang', 'id');
    localStorage.setItem('boorusphere-palette', 'dracula');
  });
  const page = await context.newPage();
  const problems: string[] = [];
  page.on('console', (m) => {
    if (m.type() === 'error' || m.type() === 'warning') problems.push(m.text());
  });
  page.on('pageerror', (e) => problems.push(e.message));
  for (const path of ['/', '/screens/', '/install/']) {
    await page.goto(path);
    await page.waitForLoadState('networkidle');
  }
  await expect(page.locator('html')).toHaveAttribute('data-mode', 'day');
  await expect(page.locator('html')).toHaveAttribute('lang', 'id');
  await expect(
    page.getByRole('heading', { name: 'pasang di android' }),
  ).toBeVisible();
  expect(problems).toEqual([]);
  await context.close();
});

