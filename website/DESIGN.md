# Design System - Boorusphere Website

Visual, typographic, layout, motion, and accessibility conventions for `website/`. The site mirrors the Android app's color tokens and dark-by-default discipline (`../DESIGN.md`) while presenting them through a calm, grid-aligned editorial layout.

## 1. Visual principles

1. **Follows the system like the app:** A first visit opens in `Night` (Obsidian `#121213`) unless the system prefers light, which opens `Day`, matching the app's `ThemeMode.system` default. A mode picked on the site is stored and wins afterwards.
2. **Borderless tonal blocks over heavy outlines:** In `Night` and `Day` modes, sections, cards, and segmented controls rely on tonal container contrast (`--surface-low`, `--surface-high`, `--bg`), while text inputs maintain `1px` `--line` borders (`>= 3.2:1` edge contrast).
3. **Midnight OLED hairlines:** Pure `#000000` canvas and blocks use subtle `--midnight-low` / `--midnight-high` separation or crisp `1px` `--border` hairlines where shadows would disappear into black pixels.
4. **Real product evidence:** Showcase captures, the 33 theme preview frames, the Tags Blocker artwork + metadata tags, and the preset server templates are sourced directly from the Android app and running emulator builds.
5. **Zero layout shift (`0px` jitter):** Mode toggles, ABI tabs, FAQ columns, and copy feedback occupy fixed or reserved dimensions so interactive state changes never push surrounding UI.

## 2. Color architecture

### Theme modes (`ThemeMode`)

- **`night` (default):** Obsidian `#121213` canvas (`--surface-low: #18181A`, `--surface: #1B1B1D`, `--surface-high: #232326`), soft light ink (`#F1F1F4`).
- **`midnight`:** Pure `#000000` background and primary surfaces for OLED screens; `[[data-mode=midnight]_&]` child overrides keep borderless cards distinguishable (`#141416` resting, `#1C1C20` active) alongside subtle `ring-white/10` notes.
- **`day`:** Neutral off-white surround (`#F6F6F4`) for dark-only editor palettes so warm or dark-tinted themes do not stain content framing, and full light ramps for palettes that define one (`default`, `dracula`, `catppuccin`, `solarized`, `gruvbox`, `oneDark`, `github`, `tokyoNight`, `ayu`).

### Curated palettes & WCAG AA contrast solver (`src/data/palettes.ts`)

Eleven selectable palettes mirror `lib/presentation/theme/color_palettes.dart`:
`Boorusphere` (default), `Dracula`, `Catppuccin`, `Nord`, `Solarized`, `Gruvbox`, `One Dark`, `Monokai`, `GitHub`, `Tokyo Night`, `Ayu`.

`resolveThemeTokens(paletteId, mode)` pushes the resolved values onto `document.documentElement` CSS custom properties (`--bg`, `--surface-low`, `--surface`, `--surface-high`, `--surface-highest`, `--border`, `--line`, `--text`, `--muted`, `--accent`, `--on-accent`, `--accent-text`, `--accent-soft`, `--secondary`, `--tertiary`, `--error`). Text, muted labels, accents, hairlines, and borders are automatically adjusted in RGB luminance toward minimum contrast targets (`4.5:1` for readable text across every surface step; `3.2:1` for primary accent) so arbitrary combinations remain legible.

### Per-section identity accents

Each route in `Navbar` and its matching view pairs a dedicated tokenized accent (`--route-*` / `--on-route-*`, declared in `src/index.css` with high-contrast `[data-mode="day"]` overrides):

| Section / Element | Night Hex | Day Hex | Role |
| --- | --- | --- | --- |
| `screens` (`ShowcaseDeck`) | `#bf9ff1` | `#5b37a8` | `--route-screens` heading, deck accent, nav roll |
| `features` (`Features`) | `#7193ed` | `#244bb5` | `--route-features` heading, primary CTA, nav roll |
| `themes` (`ThemeStudio`) | `#ffc700` | `#8a5a00` | `--route-themes` heading, active darkness mode pill |
| `boards` (`BoardsSection`) | `#15ad70` | `#0b6e44` | `--route-boards` heading, Scan CTA, active filter pill |
| `install` (`InstallSection`) | `#e15e42` | `#a8341c` | `--route-install` heading, active ABI tab pill, download CTA |
| `faq` & Tags Blocker | `#f9c3d6` | `#9e2554` | `--route-faq` heading, Tags Blocker heading & rule chips |

### Feature pastel cards (`Features.tsx`)

Six equal cards in a two- or three-column grid. Solid pastel backgrounds paired with deep ink (`#121213` body, tone-matched deep hue for the one-line list of facts):

| Tone | Surface | Deep Accent Ink |
| --- | --- | --- |
| `lavender` | `#bf9ff1` | `#3b1170` |
| `periwinkle` | `#7193ed` | `#0b1182` |
| `pink` | `#f9c3d6` | `#6e1135` |
| `orange` | `#f78d2c` | `#471d00` |
| `lime` | `#82d25d` | `#0c3b07` |
| `sky` | `#73bde7` | `#08324d` |

### Identity: motif, accent, and why each decoration stays

- **Motif:** the spectrum wordmark. Each letter of `boorusphere` takes one hue from the app's own palette (`#BF9FF1`, `#7193ED`, `#F9C3D6`, `#E15E42`) and the feature tones below, so the logo reads as the app's colour system. In `Day` the same hues are darkened to at least `3.2:1` on every Day surface (`SPECTRUM_COLORS_DAY`).
- **Accent:** one per route (`--route-*`). Purpose: wayfinding; the nav link, page heading and that page's primary action share the colour, so the active section is visible without reading. Inside a page, colour marks state (selected tab, active rule chip), never decoration.
- **Pastel feature cards:** one card per real app capability, each tone reused by the screens deck so a feature keeps its colour across pages.
- **Raised navbar:** once anything scrolls under it, the bar takes `--surface-high` (a hairline in `Midnight`) so it stays legible; the sticky header paints `--bg` above it.
- **Backdrop blur:** dialog scrims only, to separate the modal from the page.
- **Capsule chips:** used where the app itself uses chips (tags, rating, format, ABI); feature facts are a plain text line, not chips.

## 3. Typography

- **Display & UI body (`--font-display`, `--font-sans`):** `Parkinsans` (`400`, `600`, `800`), tight negative tracking (`-0.03em`) and `text-wrap: balance` on section titles (`type-section`).
- **Technical readouts (`--font-mono`):** `ui-monospace` (`SFMono-Regular`, `Menlo`, `Monaco`, `Consolas`) with `tabular-nums` on hex color codes (`#121213`), APK filenames, `versionCode` formulas, URL templates, and tag tokens.

## 4. Layout & responsive breakpoints

### Home vs subpage rhythm

- **Home (`/`):** the centred spectrum wordmark stays the poster. The stage (wordmark, pitch, CTAs, facts, token dock) fills the first viewport minus about 10 to 12rem, so the top of a phone in the theme-preview bezel shows under the dock. The dock drives that phone: the 3.2.1 grid by default, the real Settings capture for the active palette and mode under `Palette` / `Darkness`, the server drawer under `Engines`. The toy shows the app instead of standing in for it. Same footer as the subpages.
- **Subpages (`/screens/`, `/features/`, `/themes/`, `/boards/`, `/install/`, `/faq/`):**
  - Top-anchored container geometry standardized across content screens: `max-w-[84rem] px-4 sm:px-6` and `pt-6 pb-12 sm:pt-8 sm:pb-16` so view headings align cleanly without empty dead bands before the footer.

### Navigation bars

- **Desktop (`lg:` `>= 1024px`):** Three-track CSS grid `lg:grid-cols-[1fr_auto_1fr]`. Left brand + `REL`/`API` tags stay flush left (`justify-self-start`), staggered route links stay anchored at exact horizontal center (`justify-self-center`), and right utilities (`EN / ID`, mode button, GitHub link) stay flush right (`justify-self-end`) without pushing navigation items when mode labels change (`Day`, `Night`, `Midnight`).
- **Mobile (`< lg`):** Compact `h-14` top bar with brand, `EN / ID`, mode icon button, and circular tonal menu trigger. Opening renders a spring-animated floating `rounded-[28px]` sheet anchored at `top-3 inset-x-3` with high-contrast `var(--text)` row labels, colored indicator dots, count badges, quick 3-way `Night` / `Midnight` / `Day` selector (inverted high-contrast `bg-[var(--text)] text-[var(--bg)]` active state), and `EN / ID` + `GitHub` pills. Dismissible via close icon, `Escape`, or backdrop click.

### Narrow-viewport (`360px` - `375px`) rules

- Every grid column child (`lg:col-span-*`) and monospace template row sets `min-w-0` so long API paths (`autocomplete.json?search[query]=...`) truncate via `text-overflow: ellipsis` instead of forcing horizontal overflow (`scrollWidth <= innerWidth`).
- ABI selector in `InstallSection` renders a symmetrical `grid-cols-2` two-row layout with `whitespace-nowrap` on `< sm`, transitioning to a single-row `sm:grid-cols-4` pill bar on larger viewports.
- Footer `boorusphere.cv` copy button stays fixed at `40px x 40px` (`h-10 w-10 shrink-0`) while `"Copied boorusphere.cv"` animates inside a reserved `h-5` status container directly underneath so no footer element shifts horizontally or vertically on click.

## 5. Motion and performance rules

- **Shared curve & springs:** Primary deceleration curve `SILK_EASE = [0.22, 1, 0.36, 1]`; tactile pill swaps use spring `layoutId` (`stiffness: 420, damping: 32`) on desktop nav bars, install ABI tabs, board filters, and blocker inspect toggle; dialogs and lightbox previews use spring entrance (`stiffness: 320, damping: 26`) with quick fade/scale exit.
- **Reduced motion:** Root app wraps everything in `<MotionConfig reducedMotion="user">`, and CSS `scroll-behavior` / hover transforms honor `@media (prefers-reduced-motion: reduce)`.
- **No glass or blur on surfaces:** cards, panels and the navbar are solid tonal surfaces; `backdrop-blur` appears only on dialog scrims.
- **Self-hosted type:** Parkinsans ships from `/fonts` with the latin file preloaded and `font-display: swap`; nothing loads from a third party.

## 6. Accessibility checklist

- Interactive controls maintain minimum `36px - 44px` tap targets (`min-h-9` / `min-h-10` / `min-h-11`), explicit `cursor: pointer`, and `2px` `--accent` `:focus-visible` outlines (`outline-offset: 3px`).
- Custom accordions, tabs, and mode toggles expose `role="tablist"` / `role="tab"`, `aria-selected`, `aria-pressed`, `aria-expanded`, `aria-controls`, and `aria-live="polite"` status feedback.
- Dialogs and screenshot lightboxes manage focus via Radix Dialog and support close buttons, `Escape`, and backdrop outside-click dismissal.
