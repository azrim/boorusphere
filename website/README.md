# Boorusphere Website

Official static site for **Boorusphere**, the Android image board client, hosted on GitHub Pages at [boorusphere.cv](https://boorusphere.cv).

## Stack

- **Framework:** React 19 + TypeScript 5.8 + Vite 6
- **Styling:** Tailwind CSS v4 (`@tailwindcss/vite`) with live CSS custom properties driven by React context
- **Motion & UI:** `motion` (Framer Motion), Radix UI dialog (`@radix-ui/react-dialog`) for the mobile menu and lightboxes, `iconoir-react`
- **Floating navbar refraction:** `@samasante/liquid-glass` (used strictly on the scrolled top navbar across subpages)

## Local development

Run commands from the repository root (`pnpm --dir website ...`) or inside `website/`:

```bash
pnpm --dir website install
pnpm --dir website dev         # local dev server with HMR
pnpm --dir website typecheck   # tsc -b --noEmit
pnpm --dir website build       # typecheck + production bundle into website/dist/
pnpm --dir website preview     # serve production build (e.g. --port 4173)
```

## Views and interactive modules

Navigation uses client-side hash routing (`src/hooks/useActiveView.ts`) so GitHub Pages serves every route without server rewrites:

| Route | Component | Highlights |
| --- | --- | --- |
| `#/` | `Hero` | Non-scrollable single-viewport landing stage with `FluidPillButton` CTAs, interactive token dock (`PALETTE`, `DARKNESS`, `GRID`, `ENGINES`), and live board readout |
| `#/screens` | `ShowcaseDeck` | Choreographed fanned 3-card deck, toggleable 4-panel Day/Night showcase sheet, and keyboard-navigable lightbox (`ArrowLeft` / `ArrowRight` / `Escape` / outside-click) |
| `#/features` | `Features` & `TagsBlockerWorkbench` | Six pastel feature cards, plus a live Tags Blocker evaluator that reads a rule with the app's syntax (space = AND, `~tag` = either-or group, `-tag` = exclude) against 6 real Safebooru captures |
| `#/themes` | `ThemeStudio` | Live Night / Midnight OLED / Day mode switcher, 11 curated palettes updating page tokens in real time, and 33 real Android Settings captures with zoom lightbox |
| `#/boards` | `BoardsSection` | Preset lookup showing the real `assets/servers.json` URL templates (unknown hosts point to Scan in the app), 8 engine-family capability chips, search bar, and sliding category filters across 10 preset boards |
| `#/install` | `InstallSection` | Direct APK selector (`arm64-v8a`, `armeabi-v7a`, `x86_64`, `universal`) reading live release metadata, synced `versionCode` offset matrix, and expandable release highlights |
| `#/faq` | `FaqSection` | Two-column independent accordion cards covering APK variants, `versionCode` upgrades, credentials, downloads, backups, and privacy |

## Directory structure

```
website/
  index.html                  # Document root, Parkinsans font, metadata, JSON-LD and no-JS fallback (`%RELEASE_*%` placeholders)
  package.json                # Package manifest and scripts
  pnpm-workspace.yaml         # Standalone pnpm workspace lock scope (esbuild build allow)
  vite.config.ts              # Vite + React + Tailwind v4, manual chunks, release.json injection
  public/
    CNAME                     # Custom domain record (boorusphere.cv)
    404.html                  # Static not-found page GitHub Pages serves for unknown paths
    release.json              # Static release snapshot consumed by useLatestRelease
    images/
      logo.png, favicon.png
      showcase-dark.webp, showcase-light.webp, screen-1.webp..screen-4.webp (720x1600)
      og-image.jpg            # 1200x630 social card
      themes/                 # 33 Android captures: {night,midnight,day}-{palette}.png
      blocker/                # 6 Safebooru JPEG captures (640px wide) for Tags Blocker
  src/
    App.tsx                   # Root MotionConfig, ThemeProvider, LocaleProvider, hash view switch
    index.css                 # @theme fonts, dark architectural grid, midnight hairlines
    context/
      ThemeContext.tsx        # Persists mode & palette and writes CSS variables to :root
      LocaleContext.tsx       # English-first bilingual EN / ID toggle synced to <html lang>
    data/
      palettes.ts             # Boorusphere + 10 editor palettes & WCAG contrast solver
      boards.ts               # 10 preset servers (with real search/tags/post templates) + 8 engines
      blockerSamples.ts       # 6 Safebooru posts with verbatim Android metadata tags & presets
      themeScreenshots.ts     # Maps (palette, mode) -> /images/themes/*.webp
      i18n.ts                 # Complete EN and ID copy dictionaries
    hooks/
      useActiveView.ts        # Hash router state (#/, #/screens, #/features, #/themes, #/boards, #/install, #/faq)
      useLatestRelease.ts     # Reads /release.json; falls back to the release.json inlined at build time
    components/
      ui/                     # Primitives: brand-wordmark, fluid-pill-button, liquid-glass-surface, button
      sections/               # Page views: Navbar, Hero, ShowcaseDeck, Features, TagsBlockerWorkbench, ThemeStudio, BoardsSection, InstallSection, FaqSection, Footer
```

## Release snapshot and deployment

- **No runtime GitHub API 403 errors:** The browser client fetches same-origin `/release.json` instead of calling unauthenticated `api.github.com` endpoints from visitors' browsers.
- **Automated deployment:** [`.github/workflows/deploy-website.yml`](../.github/workflows/deploy-website.yml) runs on pushes touching `website/**`, whenever a new GitHub Release is `published`, or manually via `workflow_dispatch`. Before `vite build`, CI refreshes `website/public/release.json` via the GitHub Releases API authenticated with `secrets.GITHUB_TOKEN` (falling back safely to the committed snapshot if unavailable) and deploys `website/dist` to GitHub Pages.
- **One version source:** `vite.config.ts` reads `public/release.json` at build time, so the JSON-LD `softwareVersion`, the no-JS arm64-v8a link and the fetch fallback follow the refreshed snapshot. The install highlights in `src/data/i18n.ts` are written by hand for `HIGHLIGHTS_VERSION`; until that constant and the list are updated, other releases show a link to their GitHub release notes instead.
- **CI isolation:** `.github/workflows/ci.yml` ignores `website/**` so Flutter/Dart CI checks are unaffected by website commits.
