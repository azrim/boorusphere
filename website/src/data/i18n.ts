export type Locale = 'en' | 'id';

/** The release the bundled install highlights describe. */
export const HIGHLIGHTS_VERSION = '3.2.1';

export type PastelCardTone =
  | 'lavender'
  | 'periwinkle'
  | 'pink'
  | 'orange'
  | 'lime'
  | 'sky';

export interface PastelFeatureCard {
  id: string;
  num: string;
  status: string;
  tone: PastelCardTone;
  title: string;
  description: string;
  tags: string[];
  sketchNotes: [string, string, string];
}

export interface SiteCopy {
  nav: {
    showcase: string;
    features: string;
    themes: string;
    boards: string;
    install: string;
    faq: string;
    github: string;
    menuOpen: string;
    menuClose: string;
    modeLabel: string;
    modes: {
      day: string;
      night: string;
      midnight: string;
    };
  };
  hero: {
    subtitle: string;
    primaryCta: string;
    secondaryCta: string;
    dockNote: string;
    dockClose: string;
    dockModes: {
      id: 'palette' | 'darkness' | 'grid' | 'engines';
      label: string;
      hint: string;
    }[];
    facts: {
      android: string;
      license: string;
      privacy: string;
      engines: string;
    };
  };
  showcase: {
    heading: string;
    lead: string;
    wideToggleShow: string;
    wideToggleHide: string;
    wideAltDark: string;
    wideAltLight: string;
    closeLightbox: string;
    previousScreen: string;
    nextScreen: string;
    deckCards: {
      id: string;
      status: string;
      title: string;
      num: string;
      description: string;
      src: string;
      tone: 'lavender' | 'periwinkle' | 'pink';
      tags: string[];
    }[];
    allScreensLabel: string;
    screens: {
      id: string;
      src: string;
      title: string;
      caption: string;
    }[];
  };
  features: {
    heading: string;
    lead: string;
    cards: PastelFeatureCard[];
    blockerHandNote: string;
    blockerTitle: string;
    blockerLead: string;
    blockerInputLabel: string;
    blockerPlaceholder: string;
    blockerPresetsLabel: string;
    blockerReset: string;
    blockerVisibleCount: string;
    blockerHiddenTitle: string;
    blockerHiddenBody: string;
    blockerHiddenAction: string;
    blockerSyntax: {
      andLabel: string;
      orLabel: string;
      excludeLabel: string;
    };
    blockerInspectShow: string;
    blockerInspectHide: string;
    blockerParsedLabel: string;
    blockerAnyOfLabel: string;
    blockerEmptyRule: string;
    blockerBlockedBadge: string;
    blockerClickTagHint: string;
    blockerPresetAllLabel: string;
  };
  themes: {
    handNote: string;
    heading: string;
    lead: string;
    modeHeading: string;
    paletteHeading: string;
    darkOnlyNote: string;
    midnightNote: string;
    previewLabel: string;
    previewTitle: string;
    previewRowServer: string;
    previewRowServerSub: string;
    previewRowBlur: string;
    previewRowBlurSub: string;
    previewRowRating: string;
    previewChipSafe: string;
    previewChipQuestionable: string;
    previewChipExplicit: string;
    previewTagArtist: string;
    previewTagCopyright: string;
    previewTagCharacter: string;
    previewTagGeneral: string;
    previewCapturedLabel: string;
    previewExpandLabel: string;
    previewCloseLightbox: string;
  };
  boards: {
    handNote: string;
    heading: string;
    lead: string;
    scanTitle: string;
    scanBody: string;
    scanStep1: string;
    scanStep2: string;
    scanStep3: string;
    enginesTitle: string;
    presetsTitle: string;
    searchLabel: string;
    searchPlaceholder: string;
    allFilter: string;
    emptyTitle: string;
    emptyBody: string;
    clearSearch: string;
    apiKeyLink: string;
    scanInputLabel: string;
    scanInputPlaceholder: string;
    scanAction: string;
    scanDetected: string;
    scanCustomBadge: string;
    scanCustomSearch: string;
    scanCustomTags: string;
    scanCustomPost: string;
    scanFieldSearch: string;
    scanFieldTags: string;
    scanFieldPost: string;
    inspectHint: string;
    engineNotes: {
      danbooru: string;
      gelbooru2: string;
      gelbooru1: string;
      moebooru: string;
      e621: string;
      shimmie: string;
      szurubooru: string;
      philomena: string;
    };
  };
  install: {
    handNote: string;
    heading: string;
    lead: string;
    loadingLabel: string;
    errorNotice: string;
    retryButton: string;
    latestTagLabel: string;
    publishedLabel: string;
    downloadButton: string;
    allReleasesLink: string;
    highlightsToggleOpen: string;
    highlightsToggleClose: string;
    releaseNotesLink: string;
    highlights: string[];
    versionCodeTitle: string;
    stepsTitle: string;
    steps: string[];
    versionCodeBody: string;
    abis: {
      key: 'arm64' | 'armeabi' | 'x86_64' | 'universal';
      label: string;
      recommended?: string;
      audience: string;
      note: string;
    }[];
  };
  faq: {
    handNote: string;
    heading: string;
    lead: string;
    items: {
      q: string;
      a: string;
    }[];
  };
  footer: {
    prompt: string;
    copyAction: string;
    copiedLabel: string;
    tagline: string;
    license: string;
    disclaimer: string;
    links: {
      github: string;
      releases: string;
      changelog: string;
      issues: string;
      sponsors: string;
      license: string;
      translate: string;
    };
  };
}

export const COPY: Record<Locale, SiteCopy> = {
  en: {
    nav: {
      showcase: 'screens',
      features: 'features',
      themes: 'themes',
      boards: 'boards',
      install: 'install',
      faq: 'faq',
      github: 'GitHub',
      menuOpen: 'Open navigation menu',
      menuClose: 'Close navigation menu',
      modeLabel: 'Appearance mode',
      modes: {
        day: 'Day',
        night: 'Night',
        midnight: 'Midnight',
      },
    },
    hero: {
      subtitle:
        'Your boorus. One quiet app. An Android image board client with automatic engine scanning, ten curated editor palettes, and local-first privacy.',
      primaryCta: 'Download APK',
      secondaryCta: 'See the screenshots',
      dockNote: 'try the app tokens live',
      dockClose: 'Reset interactive stage',
      dockModes: [
        {
          id: 'palette',
          label: 'Palette',
          hint: 'Click to cycle Boorusphere editor palettes across the page',
        },
        {
          id: 'darkness',
          label: 'Darkness',
          hint: 'Switch Night, Midnight AMOLED (#000), and Day surround',
        },
        {
          id: 'grid',
          label: 'Grid',
          hint: 'Cycle timeline column density and card spacing',
        },
        {
          id: 'engines',
          label: 'Engines',
          hint: 'Inspect the 8 booru parser families supported by Scan mode',
        },
      ],
      facts: {
        android: 'Android 7.0+ (API 24)',
        engines: '8 booru engines',
        license: 'BSD 3-Clause OSS',
        privacy: 'Zero tracking, on-device',
      },
    },
    showcase: {
      heading: 'selected screens',
      lead: 'Real Android captures across the feed grid, drawer, full-screen viewer, and tag actions.',
      wideToggleShow: 'Show full 4-panel sheet',
      wideToggleHide: 'Hide full 4-panel sheet',
      wideAltDark:
        'Boorusphere dark mode showcase showing the feed grid, navigation drawer, full-screen viewer, and tags sheet',
      wideAltLight:
        'Boorusphere light mode showcase showing the feed grid, navigation drawer, full-screen viewer, and tags sheet',
      closeLightbox: 'Close screen preview',
      previousScreen: 'Previous screen',
      nextScreen: 'Next screen',
      deckCards: [
        {
          id: 'feed',
          status: 'timeline',
          title: 'grid',
          num: '01',
          description:
            'Score, rating badge, format, and pixel dimensions sit cleanly on every thumbnail.',
          src: '/images/screen-1.webp',
          tone: 'lavender',
          tags: ['Staggered', 'Autocomplete', 'Undo history'],
        },
        {
          id: 'viewer',
          status: 'fullscreen',
          title: 'viewer',
          num: '02',
          description:
            'Single tap hides system bars and chrome. Pinch zoom, page swipes, and pull-to-dismiss.',
          src: '/images/screen-3.webp',
          tone: 'periwinkle',
          tags: ['Gesture', 'Video headers', 'Slideshow'],
        },
        {
          id: 'details',
          status: 'metadata',
          title: 'tags',
          num: '03',
          description:
            'Bulk-select tags to copy, block, append to queries, or launch a related post search.',
          src: '/images/screen-4.webp',
          tone: 'pink',
          tags: ['Batch select', 'Find related', 'Links'],
        },
      ],
      allScreensLabel: 'Inspect every screen full size',
      screens: [
        {
          id: 'feed',
          src: '/images/screen-1.webp',
          title: 'Staggered timeline',
          caption:
            'Score, rating badge, format, and dimensions sit directly on the thumbnail so you can scan before opening.',
        },
        {
          id: 'drawer',
          src: '/images/screen-2.webp',
          title: 'Server drawer',
          caption:
            'Switch boards, jump to favorites or downloads, and toggle light, dark, or midnight themes from one drawer.',
        },
        {
          id: 'viewer',
          src: '/images/screen-3.webp',
          title: 'Distraction-free viewer',
          caption:
            'Single tap hides all chrome including system bars. Pinch to zoom, swipe between posts, or pull down to dismiss.',
        },
        {
          id: 'details',
          src: '/images/screen-4.webp',
          title: 'Details and tag actions',
          caption:
            'Inspect post metadata, bulk-select tags to copy or block, or launch a related search from the post itself.',
        },
      ],
    },
    features: {
      heading: 'built for artwork',
      lead: 'Chrome stays out of the way until called. Every interaction settles with physical spring weight.',
      cards: [
        {
          id: 'grid',
          num: '01',
          status: 'timeline',
          tone: 'lavender',
          title: 'grid',
          description:
            'Score, rating, format, and dimensions sit on every card so decisions happen before you open anything. Search suggestions come straight from the board with undo for deleted queries.',
          tags: ['Staggered', 'Suggestions', 'Undo history'],
          sketchNotes: [
            'SCORE + RATING ON CARD',
            'STAGGERED MASONRY',
            'UNDO DELETED QUERIES',
          ],
        },
        {
          id: 'viewer',
          num: '02',
          status: 'fullscreen',
          tone: 'periwinkle',
          title: 'viewer',
          description:
            'Tap once and all chrome leaves, system bars included. Pinch or double-tap to zoom, play inline video with Referer headers, or run slideshows forward, backward, or random.',
          tags: ['Spring zoom', 'Inline video', 'Slideshow'],
          sketchNotes: [
            'TAP TO HIDE SYSTEM BARS',
            'PULL DOWN TO DISMISS',
            'REFERER + UA HEADERS',
          ],
        },
        {
          id: 'blocker',
          num: '03',
          status: 'expressions',
          tone: 'pink',
          title: 'blocker',
          description:
            'Block tags with real expressions: a space joins terms with AND, ~tag makes a term one of several alternatives, and -tag excludes. When a rule empties a page, Boorusphere names it and offers a direct button to bring posts back.',
          tags: ['AND / OR / NOT', 'Explicit blur', 'Recovery'],
          sketchNotes: [
            'SPACE = AND · ~TAG = OR',
            '-TAG EXCLUDES',
            'NAMES THE ACTIVE FILTER',
          ],
        },
        {
          id: 'downloads',
          num: '04',
          status: 'workmanager',
          tone: 'orange',
          title: 'downloads',
          description:
            'Pause, resume, and retry single or failed files across four concurrent transfers. Files save under Downloads/Boorusphere/ with sidecar records and a gallery-hide toggle.',
          tags: ['4 parallel', 'Sidecar meta', 'Nomedia'],
          sketchNotes: [
            '4 PARALLEL WORKMANAGER',
            'DOWNLOADS/BOORUSPHERE/',
            'ONE-SWITCH .NOMEDIA',
          ],
        },
        {
          id: 'backups',
          num: '05',
          status: 'portable',
          tone: 'lime',
          title: 'backups',
          description:
            'Carry settings, servers, search history, blocked tags, favorites, and download records in one archive. Seal it with a passphrase or schedule copies to your own Telegram bot.',
          tags: ['Passphrase', 'Telegram bot', 'Scheduled'],
          sketchNotes: [
            'SEALED WITH PASSPHRASE',
            'TELEGRAM BOT SCHEDULE',
            'SETTINGS + FAVORITES',
          ],
        },
        {
          id: 'privacy',
          num: '06',
          status: 'on-device',
          tone: 'sky',
          title: 'lockdown',
          description:
            'Protect the app with a PBKDF2 PIN or biometrics with restart-safe throttling, hide from recents, and cap media cache up to 2 GB. Zero accounts, zero analytics.',
          tags: ['PIN + biometric', 'FLAG_SECURE', 'No tracking'],
          sketchNotes: [
            'PBKDF2 200K ITERATIONS',
            'RESTART-SAFE THROTTLE',
            'NO ACCOUNT · NO SERVER',
          ],
        },
      ],
      blockerHandNote: 'type a rule, watch posts filter',
      blockerTitle: 'Test Tags Blocker expressions live',
      blockerLead:
        'This is the same rule syntax as one entry in the app: a space joins terms with AND, ~tag terms form an either-or group, and -tag excludes. Match every post to see the recovery state.',
      blockerInputLabel: 'Tag blocker expression',
      blockerPlaceholder: 'Example: ~undertale ~blue_archive',
      blockerPresetsLabel: 'Sample expressions',
      blockerReset: 'Show all posts',
      blockerVisibleCount: 'visible posts',
      blockerHiddenTitle: 'All posts hidden by Tags Blocker',
      blockerHiddenBody: 'Active rule matched every sample post on this page.',
      blockerHiddenAction: 'Reset blocker rule',
      blockerSyntax: {
        andLabel: 'space = AND',
        orLabel: '~tag = OR',
        excludeLabel: '-tag = exclude',
      },
      blockerInspectShow: 'Inspect blocked',
      blockerInspectHide: 'Hide blocked',
      blockerParsedLabel: 'Parsed rule',
      blockerAnyOfLabel: 'AND any of',
      blockerEmptyRule: 'No active rule. Click any tag on a card or choose a preset.',
      blockerBlockedBadge: 'Blocked',
      blockerClickTagHint: 'Click any tag on a card to add or remove it from the rule',
      blockerPresetAllLabel: 'hide all (recovery)',
    },
    themes: {
      handNote: 'recolours the whole site',
      heading: 'ten curated themes',
      lead: 'Pick Day, Night, or pure black Midnight AMOLED. Switch between Material dynamic color or ten editor palettes that adapt surfaces, hairlines, and actions for readable contrast.',
      modeHeading: 'Darkness mode',
      paletteHeading: 'Curated palettes',
      darkOnlyNote:
        'This palette ships as dark-only in Boorusphere so warm or tinted paper never distorts artwork in Day mode. Day keeps a neutral surround and adapts the accent.',
      midnightNote:
        'Midnight keeps every surface pure #000000 for OLED panels and restores crisp 1px hairlines to separate blocks without shadows.',
      previewLabel: 'Live token preview',
      previewTitle: 'Settings and post tokens',
      previewRowServer: 'Active board',
      previewRowServerSub: 'Danbooru JSON · Auto-detected headers',
      previewRowBlur: 'Blur explicit thumbnails',
      previewRowBlurSub: 'Applies on timeline or everywhere',
      previewRowRating: 'Rating chips',
      previewChipSafe: 'S · Safe',
      previewChipQuestionable: 'Q · Questionable',
      previewChipExplicit: 'E · Explicit',
      previewTagArtist: 'artist',
      previewTagCopyright: 'copyright',
      previewTagCharacter: 'character',
      previewTagGeneral: 'landscape',
      previewCapturedLabel: 'Captured live on Android',
      previewExpandLabel: 'Inspect full screenshot',
      previewCloseLightbox: 'Close theme preview',
    },
    boards: {
      handNote: 'paste any host',
      heading: 'every board',
      lead: 'Ten built-in presets ship with the app. Any other booru is added by address without hand-writing API URLs.',
      scanTitle: 'Preset URL templates',
      scanBody:
        'Paste a bare hostname in Add Server. Scan probes registered parsers, identifies the engine, and configures search, autocomplete, and post templates.',
      scanStep1: '1. Paste hostname (for example, safebooru.org)',
      scanStep2: '2. Scanner probes JSON and XML across 8 engine families',
      scanStep3: '3. Saves search, suggestion, and post templates per server',
      enginesTitle: '8 supported engine families',
      presetsTitle: '10 built-in presets (assets/servers.json)',
      searchLabel: 'Filter preset boards',
      searchPlaceholder: 'Search board or domain...',
      allFilter: 'All',
      emptyTitle: 'No preset boards match this filter',
      emptyBody: 'Clear the search query or switch back to All engines. Any other board can still be added by address inside the app.',
      clearSearch: 'Reset filter',
      apiKeyLink: 'API key page',
      scanInputLabel: 'Hostname to look up',
      scanInputPlaceholder: 'Type a preset host...',
      scanAction: 'Look up',
      scanDetected: 'Preset',
      scanCustomBadge: 'Not a preset',
      scanCustomSearch: 'Add it in the app: Scan probes JSON and XML across 8 parser families',
      scanCustomTags: 'The matching parser supplies the tag autocomplete endpoint',
      scanCustomPost: 'The post web link comes from the same parser',
      scanFieldSearch: 'search',
      scanFieldTags: 'tags',
      scanFieldPost: 'post',
      inspectHint: 'This lookup reads the templates bundled with the app. Click any preset card to see them.',
      engineNotes: {
        danbooru: 'JSON posts and tag autocomplete, optional login + API key',
        gelbooru2: 'XML and JSON API with dapi endpoints',
        gelbooru1: 'Legacy 0.1.x XML endpoints',
        moebooru: 'Classic post.json and tag.json boards',
        e621: 'JSON posts with HTTP Basic auth header support',
        shimmie: 'Danbooru-compat and native Shimmie XML responses',
        szurubooru: 'Self-hosted boards with token header authentication',
        philomena: 'JSON v1 search and tag endpoints',
      },
    },
    install: {
      handNote: 'signed release apks',
      heading: 'install on android',
      lead: 'Sideloaded directly from GitHub Releases and signed with the official certificate. Not distributed on Google Play.',
      loadingLabel: 'Checking latest release on GitHub...',
      errorNotice:
        'Could not fetch live release assets from GitHub API right now. You can still download directly from the Releases page or retry.',
      retryButton: 'Retry',
      latestTagLabel: 'Latest release',
      publishedLabel: 'Published',
      downloadButton: 'Download',
      allReleasesLink: 'GitHub Releases',
      highlightsToggleOpen: 'Show release highlights',
      highlightsToggleClose: 'Hide release highlights',
      releaseNotesLink: 'Read the release notes on GitHub',
      highlights: [
        'Downloads run on Android WorkManager with split progress notifications and safer pause/resume handling.',
        'Haptics acknowledge commits, selections, and lock errors behind a single toggle in Settings.',
        'Screen-capture blocking defaults to off so screenshots work out of the box while remaining toggleable.',
        'Unified tap-to-toggle viewer chrome across images and video, plus complete Indonesian and Filipino locales.',
      ],
      versionCodeTitle: 'Match your APK variant when updating',
      stepsTitle: 'Installing from the APK',
      steps: [
        'Download the APK on the phone itself.',
        'Open it from the download notification or the Files app. Android asks once to allow installs from that app.',
        'Later updates come through the in-app updater, which fetches the split APK for your phone\'s ABI.',
      ],
      versionCodeBody:
        'Android compares versionCode, not versionName. Split APKs carry an ABI offset (arm64-v8a adds +2000), while universal carries the base build number. Keep using the same variant or use the built-in updater.',
      abis: [
        {
          key: 'arm64',
          label: 'arm64-v8a',
          recommended: 'Recommended',
          audience: 'Almost every Android phone from 2017 onward (versionCode +2000).',
          note: 'Smallest download for modern phones and supported directly by the in-app updater.',
        },
        {
          key: 'armeabi',
          label: 'armeabi-v7a',
          audience: 'Older 32-bit Android devices (versionCode +1000).',
          note: 'Pick this only if your device runs a 32-bit ARM ABI.',
        },
        {
          key: 'x86_64',
          label: 'x86_64',
          audience: 'Android emulators and x86_64 Chromebooks (versionCode +4000).',
          note: 'Native ABI build for desktop Android emulators and x86 tablets.',
        },
        {
          key: 'universal',
          label: 'universal',
          audience: 'One APK containing every ABI (base versionCode).',
          note: 'Use for fresh installs when unsure. Do not install over an existing split APK.',
        },
      ],
    },
    faq: {
      handNote: 'from the docs',
      heading: 'straight answers',
      lead: 'Common questions on APK variants, board credentials, backups, and privacy.',
      items: [
        {
          q: 'Which APK should I download?',
          a: 'Start with arm64-v8a; nearly every Android phone since 2017 uses 64-bit ARM. Pick armeabi-v7a for older 32-bit phones, x86_64 for emulators and Chromebooks, or universal as a first-install fallback.',
        },
        {
          q: 'Why does Android refuse to install an update?',
          a: 'Android compares versionCode numbers, not version names. Split builds add an ABI offset (arm64 is +2000) while universal carries the bare build number, so Android treats switching from split to universal as a downgrade. Use the in-app updater or download the exact same variant.',
        },
        {
          q: 'A board asks for an API key or user id. Where do I put it?',
          a: 'Open the server settings for that board inside the drawer and enter your user id (or login) and API key. Credentials stay strictly on your device and are sent only to that specific board.',
        },
        {
          q: 'Why did a search page come back empty?',
          a: 'Most often a per-server rating filter or the Tags Blocker hid the posts. When a filter empties a page, Boorusphere names the active filter and offers a direct button to bring those posts back.',
        },
        {
          q: 'Where do downloaded files go?',
          a: 'Files save into Downloads/Boorusphere/ (optionally inside a folder per board), each paired with a sidecar record. One toggle in settings keeps the folder hidden from your system gallery.',
        },
        {
          q: 'Can I move my setup to a new phone?',
          a: 'Yes. Create a backup archive containing settings, servers, search history, blocked tags, favorites, and optional download records. You can encrypt it with a passphrase or send scheduled backups to your own Telegram bot.',
        },
        {
          q: 'Does Boorusphere collect anything?',
          a: 'No account, no analytics, and no backend server. Requests go straight from your phone to the booru boards you configure. The only optional external upload is a backup to a Telegram bot you own.',
        },
        {
          q: 'How do I add a board that is not in the preset list?',
          a: 'Open Add Server and paste its address. Scan mode reads the site and selects the engine automatically, or you can manually pick from Danbooru, Gelbooru 0.2, Gelbooru 0.1.x, Moebooru, e621, Shimmie, Szurubooru, or Philomena.',
        },
      ],
    },
    footer: {
      prompt: "that's the bottom. grab the latest apk?",
      copyAction: 'Copy domain',
      copiedLabel: 'Copied boorusphere.cv',
      tagline: 'Your boorus. One quiet app.',
      license: 'BSD 3-Clause License, © 2021 Chaldeaprjkt.',
      disclaimer:
        'Boorusphere is an unofficial client and hosts no content. Every post belongs to the board it came from and the people who made it.',
      links: {
        github: 'github',
        releases: 'releases',
        changelog: 'changelog',
        issues: 'issues',
        sponsors: 'sponsors',
        license: 'license',
        translate: 'translate',
      },
    },
  },
  id: {
    nav: {
      showcase: 'layar',
      features: 'fitur',
      themes: 'tema',
      boards: 'board',
      install: 'unduh',
      faq: 'faq',
      github: 'GitHub',
      menuOpen: 'Buka menu navigasi',
      menuClose: 'Tutup menu navigasi',
      modeLabel: 'Mode tampilan',
      modes: {
        day: 'Terang',
        night: 'Gelap',
        midnight: 'Midnight',
      },
    },
    hero: {
      subtitle:
        'Semua booru kamu. Satu aplikasi tenang. Klien image board Android dengan pemindai engine otomatis, sepuluh palet editor kurasi, dan privasi penuh di perangkat.',
      primaryCta: 'Unduh APK',
      secondaryCta: 'Lihat tangkapan layar',
      dockNote: 'coba token aplikasi langsung',
      dockClose: 'Reset panggung interaktif',
      dockModes: [
        {
          id: 'palette',
          label: 'Palet',
          hint: 'Klik untuk mencoba sepuluh palet editor Boorusphere di seluruh halaman',
        },
        {
          id: 'darkness',
          label: 'Gelap',
          hint: 'Ganti mode Gelap, Midnight AMOLED (#000), dan Terang',
        },
        {
          id: 'grid',
          label: 'Grid',
          hint: 'Uji variasi jarak dan kepadatan kolom timeline',
        },
        {
          id: 'engines',
          label: 'Engine',
          hint: 'Lihat 8 keluarga parser booru yang dikenali mode Scan',
        },
      ],
      facts: {
        android: 'Android 7.0+ (API 24)',
        engines: '8 engine booru',
        license: 'Open source BSD 3-Clause',
        privacy: 'Tanpa tracking, lokal',
      },
    },
    showcase: {
      heading: 'tampilan asli',
      lead: 'Tangkapan layar langsung dari build Android: grid timeline, drawer server, viewer layar penuh, dan lembar tag.',
      wideToggleShow: 'Tampilkan lembar 4 panel',
      wideToggleHide: 'Sembunyikan lembar 4 panel',
      wideAltDark:
        'Tampilan mode gelap Boorusphere: feed grid, drawer navigasi, viewer layar penuh, dan panel tag',
      wideAltLight:
        'Tampilan mode terang Boorusphere: feed grid, drawer navigasi, viewer layar penuh, dan panel tag',
      closeLightbox: 'Tutup pratinjau layar',
      previousScreen: 'Layar sebelumnya',
      nextScreen: 'Layar berikutnya',
      deckCards: [
        {
          id: 'feed',
          status: 'timeline',
          title: 'grid',
          num: '01',
          description:
            'Skor, lencana rating, format berkas, dan dimensi piksel tampil langsung di thumbnail.',
          src: '/images/screen-1.webp',
          tone: 'lavender',
          tags: ['Staggered', 'Autocomplete', 'Undo riwayat'],
        },
        {
          id: 'viewer',
          status: 'layar penuh',
          title: 'viewer',
          num: '02',
          description:
            'Ketuk sekali untuk menyembunyikan bar sistem. Cubit zoom, geser halaman, dan tarik turun.',
          src: '/images/screen-3.webp',
          tone: 'periwinkle',
          tags: ['Gestur', 'Header video', 'Slideshow'],
        },
        {
          id: 'details',
          status: 'metadata',
          title: 'tag',
          num: '03',
          description:
            'Pilih banyak tag sekaligus untuk disalin, diblokir, ditambah ke pencarian, atau cari yang terkait.',
          src: '/images/screen-4.webp',
          tone: 'pink',
          tags: ['Pilih massal', 'Cari terkait', 'Tautan'],
        },
      ],
      allScreensLabel: 'Klik layar mana saja untuk ukuran penuh',
      screens: [
        {
          id: 'feed',
          src: '/images/screen-1.webp',
          title: 'Timeline staggered',
          caption:
            'Skor, lencana rating, format berkas, dan dimensi piksel tampil langsung di kartu thumbnail sebelum post dibuka.',
        },
        {
          id: 'drawer',
          src: '/images/screen-2.webp',
          title: 'Drawer server',
          caption:
            'Pindah board, buka favorit atau unduhan, dan ganti tema terang, gelap, atau midnight AMOLED dari satu drawer.',
        },
        {
          id: 'viewer',
          src: '/images/screen-3.webp',
          title: 'Viewer bebas gangguan',
          caption:
            'Ketuk sekali untuk menyembunyikan seluruh chrome termasuk bar sistem. Cubit untuk zoom, geser antar post, atau tarik ke bawah untuk menutup.',
        },
        {
          id: 'details',
          src: '/images/screen-4.webp',
          title: 'Detail dan aksi tag',
          caption:
            'Lihat metadata post, pilih banyak tag untuk disalin atau diblokir, atau mulai pencarian terkait langsung dari tag post.',
        },
      ],
    },
    features: {
      heading: 'karya jadi pusatnya',
      lead: 'Chrome menyingkir sampai kamu memanggilnya. Setiap gestur berhenti dengan inersia pegas alami.',
      cards: [
        {
          id: 'grid',
          num: '01',
          status: 'timeline',
          tone: 'lavender',
          title: 'grid',
          description:
            'Skor, rating, format, dan resolusi tampil di setiap kartu sebelum kamu membuka apa pun. Saran tag datang langsung dari board, lengkap dengan tombol undo riwayat.',
          tags: ['Staggered', 'Saran tag', 'Undo riwayat'],
          sketchNotes: [
            'SKOR + RATING DI KARTU',
            'GRID STAGGERED',
            'UNDO RIWAYAT TERHAPUS',
          ],
        },
        {
          id: 'viewer',
          num: '02',
          status: 'layar penuh',
          tone: 'periwinkle',
          title: 'viewer',
          description:
            'Ketuk sekali dan seluruh bar menghilang termasuk sistem Android. Cubit atau ketuk dua kali untuk zoom, putar video dengan header Referer, atau jalankan slideshow.',
          tags: ['Zoom pegas', 'Video inline', 'Slideshow'],
          sketchNotes: [
            'KETUK SEMBUNYIKAN BAR',
            'TARIK BAWAH TUTUP',
            'HEADER REFERER + UA',
          ],
        },
        {
          id: 'blocker',
          num: '03',
          status: 'ekspresi',
          tone: 'pink',
          title: 'blocker',
          description:
            'Blokir tag memakai ekspresi: spasi menggabungkan istilah dengan AND, ~tag menjadikan istilah salah satu dari beberapa pilihan, dan -tag mengecualikan. Jika aturan mengosongkan halaman, Boorusphere menampilkannya beserta tombol pulihkan.',
          tags: ['AND / OR / NOT', 'Blur eksplisit', 'Pulihkan'],
          sketchNotes: [
            'SPASI = AND · ~TAG = OR',
            '-TAG MENGECUALIKAN',
            'TAMPILKAN FILTER AKTIF',
          ],
        },
        {
          id: 'downloads',
          num: '04',
          status: 'workmanager',
          tone: 'orange',
          title: 'unduhan',
          description:
            'Jeda, lanjutkan, dan ulangi satu atau semua unduhan gagal hingga 4 transfer paralel. Tersimpan di Downloads/Boorusphere/ dengan catatan post dan opsi sembunyi dari galeri.',
          tags: ['4 paralel', 'Catatan post', 'Nomedia'],
          sketchNotes: [
            '4 PARALEL WORKMANAGER',
            'DOWNLOADS/BOORUSPHERE/',
            'SAKELAR .NOMEDIA',
          ],
        },
        {
          id: 'backups',
          num: '05',
          status: 'portabel',
          tone: 'lime',
          title: 'cadangan',
          description:
            'Ekspor pengaturan, server, riwayat, tag terblokir, favorit, dan catatan unduhan ke satu arsip. Bisa dikunci passphrase atau dikirim terjadwal ke bot Telegram milikmu.',
          tags: ['Passphrase', 'Bot Telegram', 'Terjadwal'],
          sketchNotes: [
            'TERKUNCI PASSPHRASE',
            'JADWAL BOT TELEGRAM',
            'SETELAN + FAVORIT',
          ],
        },
        {
          id: 'privacy',
          num: '06',
          status: 'lokal',
          tone: 'sky',
          title: 'privasi',
          description:
            'Kunci aplikasi memakai PIN PBKDF2 atau biometrik dengan batas tebakan anti-restart, sembunyi dari recents, dan batas cache hingga 2 GB. Tanpa akun, tanpa analitik.',
          tags: ['PIN + biometrik', 'FLAG_SECURE', 'No tracking'],
          sketchNotes: [
            'PBKDF2 200K ITERASI',
            'THROTTLE TAHAN RESTART',
            'TANPA AKUN · TANPA SERVER',
          ],
        },
      ],
      blockerHandNote: 'ketik aturan, lihat post tersaring',
      blockerTitle: 'Uji ekspresi Tags Blocker secara langsung',
      blockerLead:
        'Sintaksnya sama dengan satu entri di app: spasi menggabungkan istilah dengan AND, istilah ~tag membentuk grup salah satu, dan -tag mengecualikan. Cocokkan semua post untuk melihat tombol pemulihan.',
      blockerInputLabel: 'Aturan pemblokir tag',
      blockerPlaceholder: 'Contoh: ~undertale ~blue_archive',
      blockerPresetsLabel: 'Contoh ekspresi',
      blockerReset: 'Tampilkan semua post',
      blockerVisibleCount: 'post terlihat',
      blockerHiddenTitle: 'Semua post disembunyikan Tags Blocker',
      blockerHiddenBody: 'Aturan aktif cocok dengan seluruh post contoh di halaman ini.',
      blockerHiddenAction: 'Reset aturan blocker',
      blockerSyntax: {
        andLabel: 'spasi = AND',
        orLabel: '~tag = OR',
        excludeLabel: '-tag = kecualikan',
      },
      blockerInspectShow: 'Lihat terblokir',
      blockerInspectHide: 'Sembunyikan terblokir',
      blockerParsedLabel: 'Aturan terbaca',
      blockerAnyOfLabel: 'AND salah satu dari',
      blockerEmptyRule: 'Belum ada aturan aktif. Klik tag di kartu atau pilih contoh.',
      blockerBlockedBadge: 'Terblokir',
      blockerClickTagHint: 'Klik tag di kartu untuk menambah atau menghapusnya dari aturan',
      blockerPresetAllLabel: 'sembunyikan semua',
    },
    themes: {
      handNote: 'warnai seluruh situs',
      heading: 'sepuluh tema kurasi',
      lead: 'Pilih mode Terang, Gelap, atau Midnight AMOLED hitam pekat. Ganti antara warna dinamis Material You atau sepuluh palet editor yang menyesuaikan permukaan dan kontras teks.',
      modeHeading: 'Mode kecerahan',
      paletteHeading: 'Palet kurasi',
      darkOnlyNote:
        'Palet ini hanya tersedia untuk mode gelap di Boorusphere agar warna kertas hangat tidak memengaruhi gambar saat mode Terang. Mode Terang memakai latar netral dengan aksen adaptif.',
      midnightNote:
        'Mode Midnight menjaga setiap permukaan tetap hitam murni #000000 untuk layar OLED dan mengembalikan garis tipis 1px sebagai pemisah tanpa bayangan.',
      previewLabel: 'Pratinjau token langsung',
      previewTitle: 'Pengaturan dan token post',
      previewRowServer: 'Board aktif',
      previewRowServerSub: 'Danbooru JSON · Header terdeteksi otomatis',
      previewRowBlur: 'Buramkan thumbnail eksplisit',
      previewRowBlurSub: 'Berlaku di timeline atau semua layar',
      previewRowRating: 'Chip rating',
      previewChipSafe: 'S · Aman',
      previewChipQuestionable: 'Q · Dipertanyakan',
      previewChipExplicit: 'E · Eksplisit',
      previewTagArtist: 'artist',
      previewTagCopyright: 'copyright',
      previewTagCharacter: 'character',
      previewTagGeneral: 'landscape',
      previewCapturedLabel: 'Tangkapan langsung dari Android',
      previewExpandLabel: 'Lihat tangkapan layar penuh',
      previewCloseLightbox: 'Tutup pratinjau tema',
    },
    boards: {
      handNote: 'tempel alamat situs',
      heading: 'semua board',
      lead: 'Sepuluh preset siap pakai tersedia bawaan. Board lain cukup ditambahkan lewat URL tanpa merangkai konfigurasi API.',
      scanTitle: 'Template URL preset',
      scanBody:
        'Tempel hostname polos di Add Server. Scanner akan menguji berbagai parser, mengenali engine board, lalu mengisi template pencarian, autocomplete, dan tautan post otomatis.',
      scanStep1: '1. Tempel hostname (misalnya, safebooru.org)',
      scanStep2: '2. Scanner menguji JSON dan XML di 8 keluarga engine',
      scanStep3: '3. Menyimpan template pencarian, saran tag, dan tautan post',
      enginesTitle: '8 keluarga engine didukung',
      presetsTitle: '10 preset bawaan (assets/servers.json)',
      searchLabel: 'Cari board preset',
      searchPlaceholder: 'Cari nama board atau domain...',
      allFilter: 'Semua',
      emptyTitle: 'Tidak ada board preset yang cocok',
      emptyBody: 'Hapus kata kunci atau kembalikan filter ke Semua. Board lain tetap bisa ditambahkan lewat alamat di dalam aplikasi.',
      clearSearch: 'Reset filter',
      apiKeyLink: 'Halaman API key',
      scanInputLabel: 'Hostname untuk dicari',
      scanInputPlaceholder: 'Ketik host preset...',
      scanAction: 'Cari',
      scanDetected: 'Preset',
      scanCustomBadge: 'Bukan preset',
      scanCustomSearch: 'Tambahkan di app: Scan menguji JSON dan XML di 8 keluarga parser',
      scanCustomTags: 'Parser yang cocok menyediakan endpoint autocomplete tag',
      scanCustomPost: 'Tautan post berasal dari parser yang sama',
      scanFieldSearch: 'search',
      scanFieldTags: 'tags',
      scanFieldPost: 'post',
      inspectHint: 'Pencarian ini membaca template bawaan app. Klik kartu preset untuk melihatnya.',
      engineNotes: {
        danbooru: 'Post JSON dan autocomplete tag, mendukung login + API key',
        gelbooru2: 'API XML dan JSON berbasis endpoint dapi',
        gelbooru1: 'Endpoint XML Gelbooru versi 0.1.x',
        moebooru: 'Board klasik berbasis post.json dan tag.json',
        e621: 'Post JSON dengan autentikasi header HTTP Basic',
        shimmie: 'Kompatibel endpoint Danbooru dan XML native Shimmie',
        szurubooru: 'Board self-hosted dengan autentikasi token header',
        philomena: 'Endpoint pencarian dan tag JSON v1',
      },
    },
    install: {
      handNote: 'apk rilis resmi',
      heading: 'pasang di android',
      lead: 'Didistribusikan langsung lewat GitHub Releases dengan tanda tangan sertifikat resmi, tidak tersedia di Google Play.',
      loadingLabel: 'Memeriksa rilis terbaru di GitHub...',
      errorNotice:
        'Gagal mengambil data rilis terbaru dari GitHub API saat ini. Kamu tetap bisa mengunduh langsung lewat halaman Releases atau mencoba lagi.',
      retryButton: 'Coba lagi',
      latestTagLabel: 'Rilis terbaru',
      publishedLabel: 'Dirilis',
      downloadButton: 'Unduh',
      allReleasesLink: 'GitHub Releases',
      highlightsToggleOpen: 'Lihat catatan rilis',
      highlightsToggleClose: 'Sembunyikan catatan rilis',
      releaseNotesLink: 'Baca catatan rilis di GitHub',
      highlights: [
        'Unduhan memakai Android WorkManager dengan notifikasi progres terpisah serta penanganan jeda dan lanjutkan yang lebih aman.',
        'Umpan balik haptik untuk aksi pilih, simpan, dan kesalahan kunci lewat satu sakelar di Pengaturan.',
        'Pemblokiran screenshot kini nonaktif secara bawaan agar tangkapan layar langsung berfungsi, dan tetap bisa diaktifkan di Privasi.',
        'Kontrol viewer seragam antara gambar dan video, serta terjemahan bahasa Indonesia dan Filipino yang lengkap.',
      ],
      versionCodeTitle: 'Samakan varian APK saat memperbarui',
      stepsTitle: 'Memasang dari APK',
      steps: [
        'Unduh APK langsung di ponsel.',
        'Buka dari notifikasi unduhan atau aplikasi Files. Android meminta izin sekali untuk memasang dari aplikasi itu.',
        'Pembaruan berikutnya lewat updater di dalam app, yang mengambil APK split untuk ABI ponselmu.',
      ],
      versionCodeBody:
        'Android membandingkan angka versionCode, bukan nama versi. APK split memiliki offset ABI (arm64-v8a menambah +2000), sedangkan universal memakai nomor build dasar. Gunakan varian yang sama atau pakai updater bawaan aplikasi.',
      abis: [
        {
          key: 'arm64',
          label: 'arm64-v8a',
          recommended: 'Disarankan',
          audience: 'Hampir semua ponsel Android keluaran 2017 ke atas (versionCode +2000).',
          note: 'Ukuran paling ringkas untuk ponsel modern dan didukung langsung oleh updater dalam aplikasi.',
        },
        {
          key: 'armeabi',
          label: 'armeabi-v7a',
          audience: 'Ponsel Android 32-bit lama (versionCode +1000).',
          note: 'Pilih varian ini hanya jika perangkat memakai arsitektur ARM 32-bit.',
        },
        {
          key: 'x86_64',
          label: 'x86_64',
          audience: 'Emulator Android dan Chromebook x86_64 (versionCode +4000).',
          note: 'Build native untuk emulator desktop dan tablet berbasis x86.',
        },
        {
          key: 'universal',
          label: 'universal',
          audience: 'Satu berkas APK untuk seluruh ABI (versionCode dasar).',
          note: 'Cocok untuk instalasi pertama jika ragu. Jangan ditimpa ke atas APK split yang sudah terpasang.',
        },
      ],
    },
    faq: {
      handNote: 'dari dokumentasi',
      heading: 'jawaban langsung',
      lead: 'Pertanyaan umum soal varian APK, kredensial board, cadangan, dan privasi.',
      items: [
        {
          q: 'APK mana yang sebaiknya saya unduh?',
          a: 'Mulai dengan arm64-v8a karena hampir semua ponsel Android sejak 2017 memakai ARM 64-bit. Pilih armeabi-v7a untuk ponsel 32-bit lama, x86_64 untuk emulator dan Chromebook, atau universal untuk instalasi pertama.',
        },
        {
          q: 'Kenapa Android menolak saat memasang pembaruan?',
          a: 'Android membandingkan versionCode, bukan nama versi. Build split memiliki offset ABI (arm64 ditambah 2000), sedangkan universal memakai nomor build asli. Berpindah dari split ke universal terbaca sebagai downgrade oleh Android. Gunakan updater bawaan atau unduh varian yang sama persis.',
        },
        {
          q: 'Board meminta API key atau user id. Di mana mengisinya?',
          a: 'Buka pengaturan server untuk board tersebut di dalam drawer lalu isi user id (atau login) beserta API key. Kredensial tersimpan di perangkatmu dan hanya dikirim ke board itu saja.',
        },
        {
          q: 'Kenapa hasil pencarian tampil kosong?',
          a: 'Biasanya karena filter rating per server atau aturan di Tags Blocker. Saat filter menyembunyikan seluruh post, Boorusphere menampilkan nama filter aktif dan tombol langsung untuk memulihkannya.',
        },
        {
          q: 'Di mana file hasil unduhan disimpan?',
          a: 'Berkas masuk ke folder Downloads/Boorusphere/ (opsional dipisah per server) beserta catatan post-nya. Tersedia satu sakelar di pengaturan agar folder tersebut tidak muncul di galeri ponsel.',
        },
        {
          q: 'Bisakah saya memindahkan data ke ponsel baru?',
          a: 'Bisa. Buat arsip cadangan berisi pengaturan, server, riwayat pencarian, tag terblokir, favorit, dan catatan unduhan. Arsip dapat dikunci dengan passphrase atau dikirim berkala ke bot Telegram milikmu sendiri.',
        },
        {
          q: 'Apakah Boorusphere mengumpulkan data pengguna?',
          a: 'Tidak ada akun, tidak ada analitik, dan tidak ada server kami. Permintaan data dikirim langsung ke board yang kamu tambahkan. Satu-satunya unggahan eksternal opsional adalah cadangan ke bot Telegram milikmu sendiri.',
        },
        {
          q: 'Bagaimana cara menambah board di luar daftar preset?',
          a: 'Buka Add Server dan tempel alamat situsnya. Mode Scan otomatis mengenali engine board tersebut, atau kamu bisa memilih manual dari Danbooru, Gelbooru 0.2, Gelbooru 0.1.x, Moebooru, e621, Shimmie, Szurubooru, atau Philomena.',
        },
      ],
    },
    footer: {
      prompt: 'sudah sampai bawah. unduh apk terbaru?',
      copyAction: 'Salin domain',
      copiedLabel: 'Tersalin boorusphere.cv',
      tagline: 'Semua booru kamu. Satu aplikasi tenang.',
      license: 'Lisensi BSD 3-Clause, © 2021 Chaldeaprjkt.',
      disclaimer:
        'Boorusphere adalah klien tidak resmi dan tidak meng-host konten apa pun. Seluruh karya dimiliki oleh masing-masing board dan pembuatnya.',
      links: {
        github: 'github',
        releases: 'rilis',
        changelog: 'changelog',
        issues: 'lapor bug',
        sponsors: 'sponsor',
        license: 'lisensi',
        translate: 'terjemahkan',
      },
    },
  },
};
