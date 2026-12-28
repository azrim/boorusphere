## 3.3.2

* Scheduled backups keep running when Telegram uploads fail, and retries respect the current encryption setting.
* Download metadata no longer retains private media URLs, and older metadata is cleaned on startup.
* Resuming a download starts a fresh transfer to avoid mixing different versions of a file.
* Undo restores every selected favorite, and legacy server migration keeps entries when a write fails.
* Keep browser clearance current across redirects and carry redirect cookies when loading images.
* Retry failed scheduled Telegram backups using the existing archive, and retain session cookies across HTTPS redirects.
* Android Back closes the navigation drawer before prompting to exit.

## 3.3.1

* Each server keeps its own Favorites selection, so batch actions only affect posts on the current tab.
* Infinite scrolling pauses when a board keeps returning the same posts. Tap Next page to continue.
* Swiping to a video activates the player. Seeking is smoother, and a quick swipe past a clip skips the background download.
* Tall thumbnails keep their proportions, blurred previews use less memory, and viewer controls stay readable over bright artwork.
* Large download lists open faster and stay responsive as progress updates arrive.
* Search avoids duplicate requests, server scans skip unnecessary probes, and partial backups process only the data you select.
* Short screens leave room for the keyboard, and page controls fit larger text.
* Filled in missing translations across ten languages and variants.

## 3.3.0

* **Glass chrome**: the search bar floats over the grid as a glass capsule in the page's own tone, the page indicator, back-to-top button, post menu and pop-up dialogs use the same liquid glass, and the viewer's chrome and video controls are drawn as clear lens glass that lets the artwork show through; glass fades through its own blur, and with blur turned off each pane is a solid tint with a drawn rim
* **Thumbnails**: the rating sits as a coloured tab in the top-left corner and the score, format and size share one high-contrast placard at the bottom right that drops whole facts instead of truncating them; the loading skeleton is quieter, and the grid keeps its layout when the column count changes and starts over when its server is edited
* **Performance**: API and image requests go through Cronet over HTTP/2, with plain `http://` boards still served through dart:io and the cookie jar sent with image requests; large pages are decoded on a worker isolate, grid tiles are placed from their known heights and built once per width, thumbnails decode from the served bytes, the image cache index lives in Hive instead of SQLite, resized PNG copies of previews are no longer stored, and short animated frames keep their codec timing
* **Settings**: settings are filed under a hub of categories that fits one screen, every row and title uses sentence case, the System and Material You swatches are drawn as rings, switches stay readable on every palette, and the vertical paging option explains what moves to buttons
* **Favorites**: a select mode with its own action bar for batch save and batch removal with undo, an undo toast for a single unfavorite, and the server strip hides when one server holds all favorites
* **Servers**: Add server leads with the homepage field, a scanned server is named after its host, described plainly with its parsers behind details and saved straight from Scan mode; duplicates are caught inline against the stored entries, the editor stays open until the edit is written, and removing a server drops its browser sessions
* **Home, search and viewer**: a dropped connection leads with Retry while an empty result leads with editing the search, suggestions say "No tags match" and leave the loading state when an answer is dropped, the rating filter uses the filter glyph, fast flicks page before the zoom claims them, and video controls are labelled with timestamps
* **Downloads**: a paused download stays paused on Android 12 and later, stale tasks reconcile with one query at boot, saved file names show decoded, and refusing notifications explains that downloads still save
* **Reliability**: the challenge page stays open when the check gets no answer and a stale browser session carries only its cookies, the home page stays up when the app state box fails to open, and the updater skips its fallback when the releases API refuses

## 3.2.1

* **Downloads**: the downloader now runs on Android's native WorkManager with split progress and status notifications, hardened redirect, pause and content-length handling, guarded rekey and settlement races, coalesced concurrent storage permission prompts, and platform-channel cleanup on engine teardown
* **Haptics**: tactile feedback now acknowledges commits, selections, destructive actions and lock errors behind a single toggle in Settings
* **Servers and onboarding**: a fresh install with no servers shows direct actions to add or scan one, removing the active server falls back to the next server instead of stranding the home screen, bare hostnames normalize cleanly, scan failures diagnose HTTP, TLS and network causes, and percent-encoded templates and negated rating tags no longer fail
* **Viewer**: video and image posts share unified tap-to-toggle chrome, fullscreen hides system bars reliably on Android 16, pinch zoom clamps to sane bounds without trapping swipes, reduced-motion video playback and fling-velocity search dismissal are restored, and non-linear font scaling, scrim contrast and large-screen navigation chrome are fixed
* **Home, drawer and search**: routes opened from the drawer paint an opaque surface over it and defer closing until covered, notice cards stay compact below the search bar, batch selection clears cleanly on navigation and guards batch downloads, and grid columns, infinite-scroll recovery, stale suggestion cancellation and multi-select tag prefix replacement are fixed
* **Settings and locales**: screen-capture blocking now defaults to off so screenshots work out of the box while remaining toggleable under Privacy, the Catppuccin palette spelling is corrected, settings transitions avoid synchronous disk I/O, and Indonesian and Filipino translations are complete
* **Privacy and reliability**: scanner and tag-info logs no longer leak credentials, web clearance challenges guard disposed state and normalize host keys, root router config is memoized, and post-boot failure toasts are guarded

## 3.2.0

* **Cache**: the viewer's on-disk cache now keeps full-size images and GIFs alongside videos, so a post opened once is served locally the next time; the default budget is 512 MB with options up to 2 GB, and an existing cache is carried over. The image cache and the media cache no longer keep two copies of a viewed photo: the bytes the image cache holds are moved into the media cache instead of being downloaded again, so one view costs one download and one disk copy
* **Boards**: a challenge solved in the in-app browser now reaches the image requests too, so thumbnails and the viewer stop replaying the pre-clearance headers; and a cache lookup that answers after the page moved on no longer shows the previous URL's file
* **Motion**: the app's movement language is rebuilt on physics. One module holds the durations, four springs, two curve families and the travel distances, and anything a finger starts (a dismiss, a page snap, a drag release) settles on a spring that inherits the release velocity
* **Transitions**: a page travels in on a spring curve while the page below recedes and scales back; overlay chrome enters and leaves through one shared visibility widget, dialogs scale up over a fading backdrop, and the viewer can be pulled down with the artwork following the finger before it springs back or closes
* **Timeline, search and sheets**: a selected tile settles with a spring, the context menu scales in from the finger, the search panel tracks a downward drag, sheet tabs settle with the swipe's own velocity, and the shimmer runs on one shared period
* **App lock and boot**: the boot cover cross-fades into the app, the lock screen fades in over it, the PIN dots fill with a spring and a wrong code shakes the field
* **Reduced motion**: every spring, travel and stagger collapses under the system's remove-animations setting while a short fade keeps the change visible; DESIGN.md now documents the motion model, its tokens and the rules

## 3.1.11

* **Reduced motion**: the details sheet, back-to-top, the viewer's page steps and the PIN dots honour the system's remove-animations setting: each lands by jump instead of a timed travel, and the sheet snap and back-to-top no longer break when animations are off
* **Viewer**: Back pressed mid double-tap zoom turns the zoom around instead of leaving it stuck, a page step no longer overlaps another or writes after the viewer closes, the slideshow stops when another screen covers the viewer and stays stopped until a deliberate tap, and a download that finishes after the toolbox left no longer crashes
* **Downloads**: a failed redownload keeps its record, progress reads correctly while a batch runs, storage is ready before the first transfer and files are rescanned the moment one completes, duplicate records reconcile into one, and state updates and listener events arrive in order
* **Updater**: an update's APK is integrity-checked on completion, on restore and before install, so a corrupted download is caught before the installer sees it
* **Boards**: e621 credentials travel as HTTP Basic instead of a query parameter, an unnamed server is signed with the dialect its URL proves, the preset picker lists only the bundled presets, a scanned server keeps its resolved origins and saves without a manual engine match, and the suggestion sniffers read structured entries so metatag completions stay on the right parser
* **Search**: a tag panel on a server that answered with an unreadable page now reports the failure instead of claiming the tag has no suggestions, and a sniffed completion keeps the tag category the engine's own reader reports
* **Privacy**: the Referer is derived from the request origin so query-string credentials are never forwarded across redirects, clearance cookies survive a retry without the WebView cookie crash, a stale or rejected clearance token no longer loops the challenge page, and origin matching tells multi-label domains and IP literals apart
* **Feed and chrome**: the loop that skips fully filtered pages stops as soon as the session is disposed, an invisible context-menu row is no longer tappable or read by TalkBack, the slide-fade chrome moves on the standard curve with a short fade when motion is reduced, and DESIGN.md now carries the motion contract every animation follows

## 3.1.10

* **Flat-first chrome**: day and night separate blocks, notices, the long-press hint, toasts, the context menu and tag chips by tone and shadow alone; their box outlines are gone, and a hairline is reserved for dividers, field underlines and state marks
* **Midnight**: the one theme that keeps a line, now on its menus, sheets, toasts and dialogs too, because black on black has no tone step or shadow to read; the drawer favicon chip and the details-sheet chips carry their hairline there and nowhere else
* **Search bar**: the top edge line is removed; the glass bar closes on its tone and blur, and the query field keeps a hairline on Midnight only

## 3.1.9

* **Palettes**: every curated theme derives its text, muted tone and container labels against all five surface steps, so a supporting line stays readable inside a section and on a selection chip; an accent keeps its hue and is lifted only as far as the 4.5:1 floor requires, a light theme's pale pink or yellow included; and the soft hairline is lifted until it reads as a line instead of dissolving into the block it outlines
* **Actions**: text and outlined buttons, snackbar actions, field errors, destructive confirmations, sheet links and selected checks read a raised-surface accent that clears 4.5:1 on blocks and dialogs while every fill keeps the palette's own colour; the rating chip becomes a filled pill and the Favorites tabs get a label colour
* **Midnight**: the Home search bar and the details-sheet tags paint the page tone with a hairline on the flat black theme instead of the brightest container
* **Theme plumbing**: an unrelated root rebuild no longer restarts the theme cross-fade, bare icons follow the palette's text tone, palette subtitles read System and Material You from the translation files, and DESIGN.md's accent values, curated count and line rules match what the code does

## 3.1.8

* **Downloads**: a pause that lands after the last body byte settles as downloaded when the server's length matches the file, so Resume can no longer ask for bytes past the end; a body the completion guard rejects is deleted before the row turns failed, so Retry starts clean instead of appending onto it; Clear is refused while a download is queued or running; the post viewer picks a post's entry by recency and prefers an in-flight one; and a terminal progress row whose entry is gone is dropped at boot
* **Video cache**: Retry drops the cached copy before fetching again; a body shorter than its announced length is rejected; index rows whose files vanished no longer weigh on the budget or evict live videos, and the settings readout deletes the short files it drops; Clear cancels running transfers before it sweeps; a clip left within two seconds stops its background download while a longer watch finishes; and a load that fails on storage is retried by the next read
* **Image cache**: the tuned 500-object/7-day store is the one the app actually uses now, the old default cache is swept once at boot, the downloader and Settings read the same store, and a Clear that hits a failure says some files could not be removed instead of claiming a clean sweep

## 3.1.7

* **Backups**: a run is refused when a store cannot be read this session (a stand-in box, or a settings box that never opened) instead of writing an archive whose empty entries would clear that store on a later restore; the periodic runner skips the same session, and its clock advances only for a run that carries every store it is responsible for, so a settings-only manual backup no longer postpones the next full one
* **Restore**: an archive is size-checked before it is read, a session that cannot persist the result refuses it up front, and the outcome is reported store by store: a partial restore names what was not restored instead of calling the whole archive invalid, and a failed server-list refresh no longer hides the stores that did land
* **Settings migration**: the recovery handle is closed before the box is reopened with its cipher, so an interrupted migration cannot hand the session a plaintext handle for an encrypted store
* **Feedback**: a second backup or restore that arrives while one runs says so instead of dropping the tap, the Telegram tile checks busy and storage before it starts, and an encryption switch without a passphrase now says scheduled backups are paused instead of promising a prompt that never comes

## 3.1.6

* **Details sheet**: the sheet keeps the height it opened at: a tab swipe slides the panels without moving the edge, a vertical drag is the reader's own resize, and the sheet still opens around the panel it shows
* **Timeline**: the loading skeleton takes the grid's inset and column count, so the first page no longer changes shape when it lands; columns and thumbnail decode size come from the extent the grid is laid out in; and a page emptied by the local filters or the tags blocker names what hid it and offers the one control that brings the posts back
* **Search**: a history row deletes with an 8 s undo that restores it with its count, the stored history keeps its 200 newest searches, a query is counted once per search instead of once per reload, and the multi-select bar wraps so the add button survives a large font scale
* **Feedback**: a failed page step or refresh with posts already on screen answers with a toast instead of an error card below the fold, and selection counts as a layer Back unwinds before it leaves the page
* **Quiet work**: the search panel unmounts once closed and the grid behind it leaves the TalkBack tree; back-to-top fades instead of cutting; menu and search-panel curves are created once and disposed; header requests hash two URLs instead of every tag list on the post; and unknown post dimensions fall back to a square instead of failing the card

## 3.1.5

* **Lock gate**: the PIN is entered on the app's own keypad with a dots row instead of the system keyboard, the biometric prompt is offered once per appearance and stays quiet on a cancel, a spinner marks the check in progress, and the pad asks for the length the PIN was registered with, so a record without one can still be submitted by hand
* **Setup**: registering or changing a PIN keeps its sheet open with the save button spinning while the record is hashed, closes only when the store answers, and reports a failed store there so the PIN stays to retry
* **Throttle**: the failure count and its wait travel in the record, so killing the app no longer resets a run of guesses, and the live wait is measured on a monotonic clock, so moving the system clock neither skips nor stretches it
* **Verifier**: a new PIN is hashed with Android's own PBKDF2 provider at 200k iterations, keeping the entry at a quarter second while raising the offline cost about twenty-five times, an old 8k verifier is upgraded in place after its PIN opens the lock, and API 24/25 or a refused provider falls back to the portable path
* **Reliability**: the unlock verdict no longer waits on the failure ledger, a failed write cannot turn a correct PIN into an error or let a wrong one go uncounted, and a Keystore read refused at boot is retried before the lock is reported off
* **Biometrics**: an open prompt borrows at most ten seconds of absence before the lock engages on return, and a prompt kept across that pause is dismissed rather than re-shown above the cover
* **Viewer**: with the lock cover up, the post viewer drops its wakelock, volume-key capture and fullscreen hold and destroys its video player, so audio and decoders stop behind the gate

## 3.1.4

* **Viewer**: volume keys no longer step between posts by default; the setting stays under Viewer preferences for those who want it back
* **Engines**: a Shimmie board is read in both XML shapes it answers, a server that wants an API key names the credential that is missing instead of calling the reply unparsable, each host is asked for the tag list it actually serves, every engine now carries the page where its key is handed out, a szurubooru account travels as a token header rather than a query parameter, and a Gelbooru entry says which of its two dialects it is asking
* **Add server**: a scan only claims a post page after reading the head of what it fetched, so the challenge a board puts in front of this client (its own title or first heading) is no longer saved as the address of a post, and the boards running Philomena are offered under the name their software uses
* **Presets**: e621, Derpibooru, Ponybooru and rule34.paheal join the boards a fresh install offers, each endpoint having been asked live with this app's own user agent before being written down, and a preset is now held to the same guard as the manual engine list, because it is the third copy of those same templates
* **Post pages**: the pass that repairs a Philomena image link leaves a board whose post page is the bare id alone, which is how Ponybooru serves it, so a working address no longer gets healed into a flood gate

## 3.1.3

* **Viewer chrome**: the app bar band, the toolbox, the gesture feedback and the pause wash take their light and dark tones from the theme palette instead of fixed white and black, so a curated palette tints its own artwork overlays and a disabled download button stays legible on a dark scrim
* **Timeline**: the score, media type, dimensions and rating labels sit on that same plate, the video progress track is visible again in dark themes, and the placeholder shimmer no longer turns into solid black tiles when animations are off
* **Live controls**: a link that cannot be launched greys itself out instead of looking tappable, a saved-server row opens its editor when tapped, and the swipe-mode glyph announces which way posts change
* **Honest states**: an empty or failed changelog says which, the cache row tells measuring apart from measured, a homepage that cannot be opened names its server, and each greyed backup group names the switch that unlocks it
* **Consistency**: destructive clears confirm first, the post context menu stops blurring twice, a long download alias stays inside its card, the licenses separator finally paints the width it declares, and the leftover magic paddings and sizes come from the design tokens

## 3.1.2

* **Downloads**: clearing all records keeps the updater's row, retry all failed counts only real restarts, a size probe falls back to a ranged GET, a partial cached copy rolls back, entry paths are read literally and enqueue and boot repair keep their rows in step, and the downloader port closes with its owner
* **Feed and search**: suggestions re-filter when the same word is typed again, the history write stays off the page fetch, the infinite ceiling resets when the list restarts, a reload returns the viewport to the top even on its first page, and a selection leaves with the posts that leave the grid
* **Viewer**: volume keys and the screen-awake hold follow the visible viewer, video pauses and fullscreen drops when another route covers it, the zoom claim resets on a page change, and a superseded video setup no longer fails late
* **Favorites and messages**: a batch undo still works after the page closes, batch progress stops writing once the page is gone, each Favorites tab keeps its own scroll position, and the newest message replaces the persistent undo instead of queueing behind it

## 3.1.1

* **Cache**: Settings now shows one Cache section instead of separate video-cache and clear-cache rows: the stored video count and size, a size cap of 100 MB, 300 MB, 500 MB or 1 GB that drops the least recently watched videos as soon as it is lowered, and a single confirmed Clear cache action for images and videos

## 3.1.0

Version 3.1 finishes the roadmap after 3.0.0: the download pipeline and the app lock, then the P2/P3 work on the viewer, search, network, feed and tags.

**Highlights since 3.0.0:**

* **Downloads**: pause, resume, retry all failed and a paused filter; a batch keeps four files in flight; files land in per-server folders with sidecar metadata; a finished file is checked against its expected length; a cancel survives a restart; and a backup can carry the download records so Redownload fetches them later
* **App lock**: a PIN or biometrics gate the app behind a recreated navigator, the session survives lock/unlock and a quick file picker, and FLAG_SECURE keeps the recents preview blank
* **Blocks**: the tags blocker evaluates AND, OR and negation expressions in the feed, suggestions, queries and the syntax hint
* **Viewer**: slideshow with play/pause, forward/backward/random and a 3–15 s interval; volume keys step between posts; a double-tap seeks 2–15 s; autoplay and mute follow the content setting and stop on a sheet or a new post
* **Video cache**: watched videos stay on disk under a 300 MB LRU cap with two downloads in flight, replay from the local file with the request headers, reject failures or HTML, and clear from Settings behind a confirmation and a size readout
* **Search**: suggestions cache per server and word, several tags can be picked before the list closes, tags carry their category's colour and icon, history shows its use count, and the feed can hide favourited or downloaded posts without upsetting paging
* **Network**: requests queue per host, a 429 waits out Retry-After under a cap and retries once, a Cloudflare challenge opens a clearance web view, auth headers follow each engine's capability, and 401/403/429 read per engine
* **Feed**: an optional infinite mode accumulates and dedupes pages with a loading footer, a memory cap and a back-to-top button; paged stays the default
* **Tags**: a tag sheet from the viewer shows category, count, a short wiki, aliases and related tags per engine, with a TTL cache and a friendly message when an engine cannot answer
* **Reliability**: the updater keeps its task across screens and restarts, a refused retry recovers, paging restarts when the result window moves, onboarding opens the preset's timeline, a missing server offers Change server, and a single-tag history entry outranks a multi-tag one

## 3.0.0

Version 3 is the pass that gave the app one visual language, moved the home screen onto the drawer's own vocabulary, and made the caches that keep a booru usable either work or say why they cannot.

**Highlights since 2.0.23:**

* **Design system**: set the app in Geist on a single type scale with tabular figures for counts, and a four-rung elevation ladder: a block takes the container tone, chrome that floats takes a shadow, and menus, sheets and dialogs lift in turn
* **Palettes**: a preset now recolours the whole app from its own surface ramp, adds Tokyo Night and Ayu, keeps the warm paper palettes dark-only, and holds midnight surfaces pure black under a hairline instead of a shadow
* **Surfaces**: one section block for the drawer, settings, server pages and About (signed with the same lockup as the drawer) and for every empty or error notice, so a section reads as one block instead of a stack of cards
* **Messages**: every message is now one floating toast above the search bar, kept clear of the bar's measured height instead of a strip at the screen edge, and dialogs and primary buttons answer the same way everywhere
* **Home**: the drawer is rebuilt as a brand header, server cards and Library/Preferences sections with live counts and a pinned version footer, its rows run one step denser, it opens from the search bar's leading chip and stays swipeable on gesture-nav phones, the long-press is taught once, and a new install opens on the preset list
* **Search**: the bar floats as a glass surface over the grid while the bar itself stays opaque, keeps the last suggestion above its measured height, reloads the feed when the rating changes, starts a new query at the top, and draws the first page as a grid of shimmering tiles instead of a spinner
* **Suggestions and history**: ranked by match position, the bar keeps its focus and ripples while the list changes, clearing the history asks first, and the repeated query is kept out of it
* **Timeline**: cards carry score, rating, media type, top tag and dimensions as overlays that scale with the tile width, the tag pill takes its category's colour, a long-press opens a glass quick-action menu where the finger pressed, and the selection ring paints over the image instead of shrinking it
* **Pagination**: pages replace the endless scroll, the controls stop at the end of the result set, and the pill that moves between them is sized from the bar so it stays clear of it at large font sizes
* **Viewer**: swipe and pinch hand the arena over cleanly, a zoom resets before back leaves the viewer, videos stream instead of downloading first and offer a retry when playback fails, and the download size reads as an indeterminate pill until it is known
* **Sheets**: every sheet shares one shell, the post details sheet opens at three quarters as a glass panel, splits into Details, Tags and Links that swipe into each other, stays readable over a bright image with its values right-aligned, and one-value choices (rating, download filter, parser) open in the same sheet
* **Forms**: labels sit above their fields with the examples in the hint, the tags blocker gets a label and a submit control, save stays pinned under the form, and a failed save names the field it could not accept
* **Settings**: the pages share one section and slider widget, show which language, palette and swipe mode are active, and announce their section labels as headings
* **Servers**: the add-server page offers Scan and Manual modes, the scanner sends the credentials it needs and bounds each probe, requests follow the configured API address, Rule34 points at its own API host, Safebooru is back on its own autocomplete endpoint, removing a server asks first, a duplicate name is refused, and a stale active id is repaired
* **Cloudflare**: a challenged server is cleared once in a web view whose cookie and user agent are then reused for the API and the image CDN
* **Downloads**: progress draws as a bar, deleting asks first, clearing leaves the files alone, a cancelled task keeps its row so it can be retried, and a filter that matched nothing is named instead of called an empty library
* **Batch selection**: a batch saves as individual files in the Downloads folder, its progress shows on the home screen, and every post in it can be favourited
* **Data**: the server and settings boxes are encrypted, the server box migrates without losing the old copy, backups can take a passphrase, a backup now carries the server credentials it used to drop, restore reads the picked archive and only validated data, and the Telegram backup actually sends and records when it last ran
* **Translations**: the search history, backup frequency, error messages and server reset copy that still shipped English now follow the app language
* **Reliability**: a search response with no posts reads as an empty result while an unreadable one still says so, a media URL is no longer double-encoded on its way to the request, a box or a bootstrap step that fails no longer strands the app at launch, the updater installs the APK it downloaded, and Android's predictive back is on
* **Performance**: thumbnails and placeholders decode at the size they are drawn, the session keeps one HTTP client, and per-item work left the fetch, scroll and progress paths
* **Accessibility**: controls carry names (including the viewer's playback controls), every target is at least 48 dp, timeline cards fold their overlays into one label, and the app honours the platform's reduce-motion setting

## 2.0.23

* **Fix**: replace discontinued `flutter_markdown` with `flutter_markdown_plus`
* **Fix**: remove deprecated `use_if_null_to_convert_nulls_to_bools` lint rule
* **Refactor**: introduce design tokens and enforce design token discipline across presentation layer
* **Chore**: upgrade Android build tooling for Flutter 3.44 compatibility, resolve all analyze/format/test issues

## 2.0.22

* **Feature Multiple Select and Batch Download**: Long press on any post thumbnail to enter selection mode, tap to toggle selection. Use the bottom action bar to download selected posts as ZIP, add to favorites, or clear selection.
* **Feature Color Palettes**: add preset color palettes for theme accent colors (Dracula, Catpuccin, Nord, Solarized, Gruvbox, One Dark, Monokai, GitHub, Material You)
* **Feature Related Posts**: add related posts button in post toolbox to find similar posts based on tags
* **Chore**: update dependencies, fix code formatting, fix code analysis errors

## 2.0.21

* **Fix Danbooru post image failing to load on reopen**: add cache-busting query parameter to the image URL, ensuring fresh network requests when reopening posts. This replaces the aggressive cache eviction approach that was causing issues.
* **Performance**: add LRU cache eviction with max 500 objects
* **CI**: only build APK on tag push, not on every commit to main
* **Chore**: remove unused imports

## 2.0.20

* Version bump

## 2.0.19

* **Fix image caching issue**: use unique timestamp in key to force fresh image load
* **Fix invalid package installation**: bump version code to 84 (was 83) to allow APK updates from v2.0.17

## 2.0.18

* *Skipped*: version bump removed the build number suffix, causing version code to drop below 83 and breaking APK installation

## 2.0.17

* **Fix in-app updater "failed to download"**: user report after v2.0.15: the updater advertised an update but the download 404'd. Root cause: `AppVersionRepo.fetch()` queried `https://github.com/azrim/boorusphere/raw/main/pubspec.yaml` to detect the latest version. But `pubspec.yaml` on `main` advertises the new version as soon as the version-bump commit lands, which is BEFORE the `Build APK` workflow uploads the corresponding APK assets to the matching GitHub Release. During that ~10 min build window, the updater would happily advertise version X and then 404 on the GitHub Release download URL because no `boorusphere-X.Y.Z-*.apk` asset existed yet.
* **Fix**: query the GitHub Releases API (`https://api.github.com/repos/azrim/boorusphere/releases/latest`) instead. A release only exists once `softprops/action-gh-release` has uploaded the APKs at the very end of `Build APK`, so anything `releases/latest` returns is guaranteed to have a downloadable APK. We additionally verify the running architecture's APK is in the release's `assets` list; defends against partial uploads (network hiccup mid-upload, runner timeout, etc.). `pubspec.yaml` is kept as a fallback **only** when the Releases API call errors (network failure, DNS, rate limit); if the API responds successfully but the response doesn't contain a usable release, we return `AppVersion.zero` rather than fall back to pubspec, since falling back would re-introduce the original race.
* **No effect on the URL the updater downloads**: the asset URL is still derived from `gitUrl/releases/download/v$version/boorusphere-$version-$kAppArch.apk`. We just no longer advertise versions for which that URL doesn't yet exist.

## 2.0.16

* **Fix swipe up/down silently dying after a 2nd pinch at scale = 1**: user report: *"after zooming out using pinch until original size, if I zoom out again at original size, the swipe up and down gesture is doing nothing. when I close and open the post again, it back to normal."* The custom `_SinglePointerVerticalDragRecognizer` (used in both `_PostImageGestureOverlay` and `_PostVideoSwipeOverlay`) maintained a local `_activePointers` set / counter to self-reject on multi-touch. When a 2nd pointer landed, we called `resolve(GestureDisposition.rejected)` and returned **without** calling `super.addAllowedPointer(event)` for the 2nd pointer, meaning Flutter never tracked it in our recognizer, so we **never received its up/cancel events**, but we'd already added the pointer ID to `_activePointers`. The ID leaked. The next single-finger gesture would see `_activePointers` count ≥ 1 stale entry, exceed the multi-touch threshold, and self-reject silently. Closing and reopening the post created a fresh recognizer instance, which is why it "fixed itself".
* **Why a pinch at scale = 1 was the trigger**: at any other scale the parent `ValueListenableBuilder<Matrix4>` toggles `isZoomed` on the scale crossing 1.01 → `RawGestureDetector`'s gesture map drops/re-adds `_SinglePointerVerticalDragRecognizer` → fresh instance with empty `_activePointers`. But pinching at scale = 1 doesn't change scale (capped at min 1.0), so the recognizer instance survives and the leaked ID accumulates.
* **Fix**: explicitly `_activePointers.remove(event.pointer)` on the multi-touch yield path before `return` so the never-tracked pointer doesn't leak. The first pointer (which IS tracked and IS in arena) continues to be cleaned up via `rejectGesture` / `didStopTrackingLastPointer` as usual. Both `post_image.dart` and `post_video.dart` recognizers updated; the video version was additionally migrated from `int` counter to `Set<int>` to match the image version's semantics.

## 2.0.15

* **Page-snap animation now resolves in ~80 ms instead of ~280 ms**: user report: *"the swipe gesture is done, I swipe and release my finger. but the animation isn't done immediately ... but the user will be doing another gesture like swipe up, because in their eyes it's already done ... that make any gesture is considered as swipe left or right gesture."* While the snap is animating, `Scrollable` is in a `BallisticScrollActivity`. As soon as the user touches down (even before they move) the drag recognizer's `_handleDragDown` fires, holds the ballistic, and the `HorizontalDragGestureRecognizer` is immediately a contender for the next motion. Any horizontal jitter at the start of a follow-up gesture wins the arena and the page continues animating from the frozen position. Shortening the snap to ~80 ms (essentially imperceptible) collapses the window for follow-up gesture confusion.
* **How**: `_GentlePageScrollPhysics` now overrides `spring` with a stiff, slightly under-damped `SpringDescription(mass: 0.3, stiffness: 800, ratio: 0.95)`: `ω = √(k/m) ≈ 51.6 rad/s`, settle time `≈ 4/ω ≈ 80 ms`. Combined with a permissive `Tolerance(distance: 3 px, velocity: 5 px/s)` so the simulation declares "done" within human-imperceptible bounds (default tolerance is roughly 0.4 px / 20 px/s, which keeps the simulation alive past the point any human could perceive motion). Net: snap is essentially instant.

## 2.0.14

* **Pinch-to-zoom now wins gesture arena over horizontal page swipe**: previously, when starting a pinch on a post image, finger 1's slight horizontal motion at gesture start could let `PageView`'s built-in `HorizontalDragGestureRecognizer` claim the arena before `InteractiveViewer`'s `ScaleGestureRecognizer` accumulated the second finger, so the page would side-swipe instead of zooming. The fix wraps `PostImage`'s render tree in a `Listener` that observes pointer events at the engine level. The moment a second pointer lands, we synchronously force `onZoomChanged(true)` → `controller.canSwipeListenable` flips → the wrapping `ListenableBuilder` rebuilds `PageView` with `NeverScrollableScrollPhysics` → `Scrollable._updatePosition()` runs on `didUpdateWidget` and recreates the position, cancelling any in-flight horizontal drag. The arena is then free for `ScaleGestureRecognizer` to win pinch-zoom uncontested. Also handles the way out: when the last finger lifts, we re-evaluate scale and re-enable swipe only if the user did not actually end up zoomed (e.g., a two-finger tap that never resolved into a pinch).
* **No effect on single-finger gestures**: tap, double-tap, single-pointer vertical-drag-for-swipe and the existing horizontal page swipe all behave identically; the pointer-count guard only kicks in on multi-touch.

## 2.0.13

* **Tone down horizontal page swipe sensitivity**: previous post-viewer used the framework default `PageScrollPhysics`, which committed a page change at any drag past 50 % of page width AND on any fling above ~20–50 px/s. In practice that meant a casual / accidental horizontal swipe (e.g., near the edge of the screen) would page-flip mid-browse. Custom `_GentlePageScrollPhysics` now requires either: a drag past **60 %** of page width, OR a deliberate fling above **400 px/s**. Below either threshold the page snaps back to where it came from. Existing pinch-to-zoom multi-touch yield is unaffected (the physics swap on `canSwipeListenable` still drops to `NeverScrollableScrollPhysics` while zoomed).

## 2.0.12

* **Restore working swipe-up / swipe-down gestures on post viewer**: 2.0.5 moved all vertical-drag handling out of `PostImage` / `PostVideo` and up to a new route-level `_PostViewerPullToDismissShell`. The intent was to add an elastic pull-to-dismiss visual on top of the existing fast-fling-up / fast-fling-down behavior. In practice the route-level `VerticalDragGestureRecognizer` could not reliably win the gesture arena over `InteractiveViewer`'s built-in scale recognizer at scale = 1 (the scale recognizer claims pure-vertical drags greedily even when no scaling is happening), so the entire swipe-up / swipe-down family silently went dead. 2.0.8's threshold tuning didn't help because the recognizer was never firing in the first place.
* **Fix**: revert to the proven per-surface gesture wiring used in v2.0.4. Vertical drag is now owned by `_PostImageGestureOverlay` (inside `PostImage`'s Stack) and `_PostVideoSwipeOverlay` (inside `PostVideo`'s Stack). Both are layered above `InteractiveViewer` / the video surface using `Positioned.fill` + `HitTestBehavior.translucent` and self-reject on multi-touch so pinch-to-zoom is uncontested. `EnhancedPostViewer` wires `onSwipeUp = expandSheet` and `onSwipeDown = Navigator.maybePop()` directly to those overlays.
* **Velocity threshold lowered to 250 px/s** (from 500) so a casual flick lands the gesture, matching the 2.0.8 intent. The elastic pull-to-dismiss visual from 2.0.5 is gone; gesture correctness took priority over the visual flair.
* **Architecture**: `_PostViewerPullToDismissShell` and `_PullToDismissDragRecognizer` are removed entirely. `flutter/foundation.dart` and `flutter/gestures.dart` imports also dropped (no longer used in the post viewer file).

## 2.0.11

* **Fix the "blinking pill" while a post image is loading**: 2.0.9 removed a `Shimmer` overlay from the in-app updater's download progress bar, which was a fine cleanup but did not match what users were actually seeing. The real culprit was the **post-image loading pill** in `_PostImageStatus`: its `AnimatedSwitcher` child carried a `ValueKey('loading-$loadPercent')` that incremented on every percent tick (`1% → 2% → 3% → …`). Each percent change triggered a fresh 200 ms cross-fade-in/out cycle on the pill, which combined with 5–10 progress events per second during a download produced the visible flicker. The switcher now keys only on load-state TYPE (`loading` / `completed` / `failed`), not on percent; the percent text and progress value update in place inside a stable `_PostImageLoadingPill` widget so the row no longer cross-fades during normal download.
* **No behavior change to completed / failed transitions**: those still cross-fade smoothly because their state-type key still changes.

## 2.0.10

* **CI now signs release APKs with a stable release keystore**: prior CI builds fell through to Flutter's default debug-style signing because no `key.properties` was provided. Each CI runner generated a different ad-hoc debug key, so two CI builds couldn't install on top of each other and an existing real-keystore install couldn't be upgraded by a CI build at all (Android refused with *"App not installed as package conflicts with an existing package"*). The `Build APK` workflow now reads four `ANDROID_*` GitHub Secrets (`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`), decodes the keystore into `android/app/release.jks`, and writes `android/key.properties` so the existing release `signingConfig` in `android/app/build.gradle` picks it up. Falls back to a CI warning + debug signing if any secret is missing, so old PRs / forks that don't have the secrets won't break.
* **`.gitignore` updated** to exclude `android/key.properties`, `android/app/release.jks`, and any other `*.jks` / `*.keystore` so the keystore can never accidentally be committed.
* **First install caveat**: because v1.x and v2.0.0–v2.0.9 weren't signed with this new keystore, the first v2.0.10+ install will require uninstalling the existing app once. From that install forward every CI build installs on top cleanly.

## 2.0.9

* **In-app updater progress bar no longer "blinks"**: the download progress UI on the About page used to overlay a `Shimmer`-driven sweep on top of the `LinearProgressIndicator` with a 700 ms period. The intent was a "loading" affordance on top of the determinate bar, but combined with the bar's own value-update repaints it read as a flicker / blink. The Shimmer is removed; the bar is now just the plain `LinearProgressIndicator(value: progress.progress.ratio)` clipped to a 16-px pill, which already conveys download progress unambiguously.
* **Percent text is now right-aligned in a fixed 48-px slot** so the digit count flipping `9% → 10% → 99% → 100%` no longer reflows the row width. Reduces the perceived "jitter" of the percentage label as the download proceeds.

## 2.0.8

* **Pull-to-dismiss thresholds retuned for casual gestures**: the route-level `_PostViewerPullToDismissShell` introduced in 2.0.5 was too conservative: it required either pulling 120 logical px down OR a release velocity above 500 px/s for either swipe-up (open details) or swipe-down (dismiss) to fire. In practice that meant a "normal" flick that an Instagram/Reddit-style app would land registered as nothing on Boorusphere, and the only way to dismiss a post via gesture was an aggressive whip. The dismiss-distance threshold drops from **120 → 80 logical px**, and the fling-velocity gate drops from **500 → 250 px/s**. Net effect: a moderate flick now opens details on swipe-up and dismisses on swipe-down, while the elastic snap-back on slower drags still preserves the "you can pull around without committing to dismiss" affordance.
* **No architectural change**: vertical drag is still owned exclusively by the route-level shell (no per-surface recognizers re-introduced), so the pinch-to-zoom multi-touch yield from 2.0.5 still holds. While zoomed past 1× the shell still suspends entirely so `InteractiveViewer`'s pan owns single-finger drag uncontested.

## 2.0.7

* **In-app update flow now shows the changelog inline**: when a newer version is detected and the user lands on the About page, the new version's CHANGELOG.md entry is now rendered directly above the Download button; no more "tap *View changelog* → push another route → tap back" round-trip. The inline changelog is sourced via `ChangelogType.git` (the same path the dedicated changelog page uses for "What's new in the upcoming version") so even pre-Release builds delivered to Telegram can show what they ship.
* **Compact card UI**: changelog rendered inside a `surfaceContainerHighest` card capped at 320 logical px tall, with vertical scroll when the entry is long. Reuses the existing `ChangelogDataView` widget so bullet styling stays consistent with the full-screen `ChangelogPage`.
* **Graceful network failure**: if the GitHub raw fetch fails or the version isn't found in the fetched markdown, the inline section silently collapses (no spinner stuck, no error notice); the Download / Install button is unaffected so the user can still proceed with the update. Loading state shows a small `CircularProgressIndicator` while the fetch is in-flight.
* **Removed redundant "View changelog" button** from the updater stack since the changelog is now visible inline. Users who want the full multi-version history can still reach it via the existing "Changelog" `ListTile` further down on the About page.

## 2.0.6

* **Search history dedup + reorder-on-reuse**: searching the same term twice (e.g. "hololive" → switch posts → "hololive" again) used to silently no-op when the query already existed in history, leaving stale entries pinned wherever they originally landed. `UserSearchHistoryRepo.save()` now deletes any prior occurrences of the trimmed query (across all servers) before `add()`-ing the fresh entry, so the most recent search always rises to the top of the recent-searches list. The existing UI already iterates the Hive `Map<int, SearchHistory>` in descending key order (`historyList[length - 1 - index]`); combined with Hive's auto-incrementing keys, the new entry wins the top slot automatically. The internal `isExists` helper is removed since it is no longer needed.

## 2.0.5

* **Pull-to-dismiss in the post viewer**: a slow downward drag on a post now elastically translates and shrinks the entire post viewer body (the details sheet stays pinned). On release, if the drag has accumulated past 120 logical px **OR** the release velocity exceeds 500 px/s downward, the route is popped; otherwise the body snaps back to origin via a 250 ms ease-out-cubic animation. Backdrop fades from solid black to ~40 % opacity over the first ~360 px so the dismiss feels distinct from a page-swipe.
* **Vertical-drag ownership consolidated to a single route-level shell**: every fast-fling-up (open details), fast-fling-down (dismiss), and slow-pull-down (elastic dismiss) gesture is now handled by `_PostViewerPullToDismissShell` directly. `PostImage` and `PostVideo` no longer mount per-post `_SinglePointerVerticalDragRecognizer`s; the per-image overlay only owns tap + double-tap, and the per-video overlay only owns tap-to-toggle-controls. This removes the gesture-arena ambiguity that two competing `VerticalDragGestureRecognizer`s would otherwise create. Pinch-to-zoom still wins multi-touch uncontested via the same multi-touch-rejection pattern.
* **Shell suspends while zoomed**: the shell consults `controller.canSwipeListenable` (the same listenable that swaps the `PageView`'s scroll physics on zoom) and unmounts its drag recognizer entirely while a post is zoomed past 1×. `InteractiveViewer`'s pan recognizer therefore wins single-finger drags uncontested while zoomed, with no risk of accidentally triggering pull-to-dismiss while the user is panning around a zoomed image.

## 2.0.4

* **Video posts: gesture parity with images + explicit details button**: `PostVideo` previously had no swipe wiring at all: `enhanced_post_viewer.dart` only passed a no-op `onToolboxVisibilityChange` callback, so single-finger swipe-up (open details) and swipe-down (dismiss) silently dropped on video posts even though they worked on photo / GIF posts. The video player now mounts a velocity-based `_PostVideoSwipeOverlay` (single-pointer, multi-touch-rejecting `VerticalDragGestureRecognizer` mirroring the `PostImage` recognizer) on top of the existing tap-to-toggle-controls `GestureDetector`. Tap and vertical-drag don't conflict in the gesture arena (tap fires on quick release without movement; drag fires on sufficient vertical motion), so toggling the video controls and swiping to dismiss / open details now work side-by-side. Threshold matches images (500 px/s).
* **Details button in `PostToolbox` and the video toolbox**: opening details was previously gated entirely on the swipe-up gesture, which is invisible to new users and was completely missing from the video path. Both toolboxes now render an `info_outline` `IconButton` (i18n `details`) on the leading edge of the action row when the parent passes `onShowDetails`. Wired in `enhanced_post_viewer.dart` to the same `expandSheet` closure that the swipe-up gesture invokes, so the two paths converge on the same `DraggableScrollableController.animateTo(0.5)` call.
* **CI: cache `~/.pub-cache` keyed on `pubspec.lock`** *(rolled in from the in-flight 2.0.3 cycle, no separate Release was cut)*: every `Analyze and test` and `Build APK` run was cold-downloading ~300 packages from pub.dev (~45 s overhead). Added `actions/cache@v4` between the Flutter setup step and `flutter pub get`. The cache key is `${{ runner.os }}-pub-${{ hashFiles('**/pubspec.lock') }}` with a soft `${{ runner.os }}-pub-` restore-key so PRs that touch `pubspec.lock` still get a partial restore. Subsequent `flutter pub get` and `dart pub global activate grinder` runs reuse the cached package archives without re-downloading.

## 2.0.3

* **CI: cache `~/.pub-cache` keyed on `pubspec.lock`**: every `Analyze and test` and `Build APK` run was cold-downloading ~300 packages from pub.dev (~45 s overhead). Added `actions/cache@v4` between the Flutter setup step and `flutter pub get`. The cache key is `${{ runner.os }}-pub-${{ hashFiles('**/pubspec.lock') }}` with a soft `${{ runner.os }}-pub-` restore-key so PRs that touch `pubspec.lock` still get a partial restore. Subsequent `flutter pub get` and `dart pub global activate grinder` runs reuse the cached package archives without re-downloading.

## 2.0.2

* **Page-swipe lock while zoomed actually engages now**: 2.0.1 replaced the `ListenableBuilder`-driven physics swap with a custom `_PageViewerScrollPhysics` whose `shouldAcceptUserOffset` consulted `canSwipeListenable` directly, on the assumption Flutter's `Scrollable` re-evaluates that on every pointer-down. It doesn't: `Scrollable` only re-runs `physics.shouldAcceptUserOffset(position)` inside `_updatePosition()` (which fires on `didUpdateWidget`). Because the `PageView` was built once and pinned, `setCanDrag()` was never called again and the `HorizontalDragGestureRecognizer` stayed installed permanently, letting the user page to the next post even while the current image was zoomed. Reverted to the `ListenableBuilder` wrapping the `PageView`: the underlying `PageView` State preserves across rebuild, but the swap from `PageScrollPhysics` to `NeverScrollableScrollPhysics` triggers `didUpdateWidget`, which un-installs the drag recognizer correctly.
* **CI: skip oversize APKs in Telegram delivery**: Telegram bot `sendDocument` is hard-capped at 50 MB. The universal APK introduced in 2.0.1 is ~62 MB (it bundles every ABI) and tripped a 413 on the post-merge Build APK run, which in turn blocked the `Attach APKs to GitHub Release` step from firing on a tag push. The Telegram delivery loop now skips any APK > 49 MB with a clear log line; the universal APK still ships via the workflow artifact + GitHub Release path. Per-ABI splits continue to be delivered to Telegram unchanged.

## 2.0.1

Follow-up gesture fixes against 2.0.0 + universal APK in CI.

* **Double-tap-to-zoom-out fix**: 2.0.0 stripped the entire single-finger gesture overlay (tap + double-tap + swipe) the moment the image zoomed past 1× scale. That was the easiest way to give `InteractiveViewer`'s single-finger pan recognizer the full gesture arena, but it also stripped the double-tap recognizer, leaving the user no way to recover from a zoom except pinching back. Tap and double-tap are now mounted at every zoom level; only swipe-up / swipe-down are suppressed while zoomed.
* **Reactive `PageView` swipe-lock**: the post viewer used to wrap its `PageView` in a `ListenableBuilder` watching `canSwipeListenable` and toggling between `PageScrollPhysics()` and `NeverScrollableScrollPhysics()`. Every zoom/zoom-out rebuilt the entire `PageView`, which in practice left the underlying `Scrollable` in an ambiguous state, manifesting as "after swipe to next post, gestures are dead until the settle finishes". Replaced with a custom `_PageViewerScrollPhysics` that gates `shouldAcceptUserOffset` on the listenable; the `PageView` is now built once and its drag-acceptance is consulted reactively on every pointer-down.
* **Universal APK in CI**: the `apkrelease` grind task now also runs `flutter build apk` (no `--split-per-abi`) so every tagged release attaches a universal APK alongside the per-ABI ones, giving users who don't know their device ABI a fallback download. `bin/renameapks.dart` is generalised to map every known source filename onto the user-facing `boorusphere-X.Y.Z-{abi|universal}.apk` name.

## 2.0.0

Major version bump consolidating the UI tech-debt + render-bottleneck modernization shipped across 1.9.2 – 1.9.6 and the gesture-stack rewrite below.

**Highlights since 1.9.0:**

* **Render correctness pass** (Phase B + C, 1.9.1 → 1.9.2): timeline rebuild storm fixed (post-list selectors no longer silently miss updates thanks to `List.unmodifiable` emissions); per-frame `ImageFilter` allocations hoisted out of the hot path; useless `RepaintBoundary` removed; `Hero.flightShuttleBuilder` closure hoisted to top-level so we don't allocate per visible thumbnail per build; pinch-zoom now disables `PageView` swipe.
* **State graph cleanup** (Phase D): `PostViewerController` consolidated to a single `ValueNotifier<PostViewerState>` + selectors (11 notifiers → 1 + 3); `searchBarControllerProvider` migrated to a real `Provider.family`; `homeDrawerControllerProvider` got a real default factory; `app_theme.dart` rewritten to drop a singleton notifier that mutated its own field without notifying Riverpod.
* **Image-stack migration** (Phase E): `extended_image` dropped entirely. Timeline + favicons + downloads + post-placeholder migrated to `cached_network_image`; explicit-content blur uses the framework's `ImageFiltered` instead of `extended_image`'s painter hooks. Post viewer rebuilt on `InteractiveViewer` + `TransformationController` for pinch zoom + pan, with double-tap zoom rebuilt via `Matrix4Tween`.
* **M3 drawer** (Phase F.1): `Scaffold.drawer` adopted; manual slide animation, `vector_math` dependency, and the bespoke `HomeDrawerController` wrapper are gone (-202 LOC).
* **Gelbooru video playback** (1.9.3): pass the post-headers factory to `VideoPlayerController.networkUrl` via `httpHeaders` so hotlink-protected video CDNs accept the request, mirroring the Kropatz fork.
* **README** (1.9.4): full rewrite covering current 1.9.x feature surface and the GitHub Actions APK build + Telegram delivery pipeline.
* **Release plumbing** (1.9.5): `Build APK` workflow granted `contents: write` so `v*` tags can attach APKs to the GitHub Release.
* **Pinch-to-zoom gesture fix** (this release): the post viewer wrapped the entire `PageView` in a `GestureDetector` with vertical-drag callbacks for swipe-up-for-details / swipe-down-to-dismiss; its `VerticalDragGestureRecognizer` aggressively claimed gestures with any vertical component, beating `InteractiveViewer`'s `ScaleGestureRecognizer` to the gesture arena and silently dropping pinch input. The gesture surface is rewritten so each post page owns its own gesture stack, swipe-up/swipe-down ride on a custom `_SinglePointerVerticalDragRecognizer` that synchronously rejects itself the moment a second pointer joins, and the per-page overlay is taken out of the gesture path entirely while the image is zoomed.

## 1.9.5

* CI: grant `contents: write` to the `Build APK` workflow so tagged releases can attach APKs to the GitHub Release. Without this permission `softprops/action-gh-release` fails with HTTP 403 on `v*` tag pushes.

## 1.9.4

* Documentation: full README rewrite covering current 1.9.x features (engine-based server adder, post details sheet, Telegram backup integration, etc) and a new section documenting the GitHub Actions APK build + Telegram delivery pipeline.

## 1.9.3

* Fix Gelbooru and similar boorus failing to play normal videos (.mp4 / .webm). The video player now sends the same headers (Referer, User-Agent) that image requests already use, so servers that hotlink-protect their video CDN no longer reject the playback request.

## 1.9.2

* Pinch-zoom on a post now disables horizontal page-swipe so panning a zoomed image won't accidentally swipe to the next post
* Search suggestions now show single-word matches before multi-word ones (typing "h" now shows `hololive` before `hololive_girl_tall`)
* Drawer rebuilt on top of Material's standard drawer (smoother animation, native gesture handling)
* Post viewer rebuilt on `cached_network_image` + `InteractiveViewer` (drops the unmaintained `extended_image` dependency)
* Timeline thumbnails migrated to `cached_network_image` for better cache behavior
* App theme rewrite removes a silent provider-contract violation that could leave the theme stale across rebuilds
* Internal performance: removed per-frame rebuild storm during drawer animation, removed per-thumbnail closure allocations, removed redundant `RepaintBoundary`s
* CI: `Build APK` workflow builds split-per-abi APKs and posts them to a configured Telegram chat on every push to `main`

## 1.9.1

* Add server switch from search bar icon
* Keep search bar UI stable when scrolling
* Fix tag append action not working correctly
* Make only server list scrollable in drawer

## 1.9.0

* Add new server add page with booru engine selector
* Replace scanner with engine selector in server editor
* Fix Gelbooru tag suggestions using autocomplete2 endpoint
* Fix server migrations running after backup restore
* Improve post viewer and details sheet performance
* Add blur and transparency effects to UI elements

## 1.8.2

* Fix post viewer showing wrong content when swiping
* Fix video player not playing on non-first posts
* Fix download button showing wrong state after downloading
* Fix grid size icon not reappearing after scrolling to top
* Fix cache downloads not showing on downloads page
* Improve post viewer and timeline performance
* Show all backup settings even when disabled
* Update dependencies

## 1.8.1

* Fix download failing when cached quality differs from download quality
* Fix download button showing wrong state on different posts

## 1.8.0

* Add Telegram backup integration
  - Automatically backup your data to Telegram on a schedule (daily, weekly, or monthly)
  - Manual "Backup now" button to send backup instantly
  - Test connection to verify your bot token and chat ID
* Faster downloads using cached content
  - Downloads now use already-loaded images instead of re-downloading
  - Shows notification when download completes from cache
* Fix app updater not downloading updates correctly
* App now restarts after importing backup to apply changes
* Various bug fixes and improvements

## 1.7.0

* New post details experience
  - Swipe up on any post to see details, tags, and source info
  - Details slide up smoothly from the bottom of the screen
  - Select multiple tags at once to copy, block, or search them together
  - Swipe down or drag the handle to close details
* Improved gesture controls
  - New gesture settings page to customize swipe behavior
  - Choose between horizontal or vertical swipe to browse posts
  - Smoother animations throughout the app
* Better app performance
  - Fixed various memory and rendering issues
  - Reduced lag when scrolling through posts
  - Updated to latest Flutter libraries

## 1.6.0

* Add swipe gestures for better navigation
  - Swipe down to close search bar
  - Swipe up on images to open post details
  - Smooth animations that follow your finger
* Faster and smoother search experience
  - Search bar opens instantly without lag
  - Search history shows immediately when typing
  - Better performance with large suggestion lists
* Remove confusing Home button from side menu
* Fix search handle position on phones with notches
* Fix various app warnings and improve stability

## 1.5.4

* integrate server management into home drawer

## 1.5.3

* fix: remove automatic parser persistence to prevent overwriting manual selection
* fix(e621): handle API response format change with stricter validation
* chore: update repository URLs to azrim/boorusphere
* feat: add Windows batch script for release builds

## 1.5.2

* add API credentials (user ID and API key) support for servers
* add Rule34.xxx to default servers
* add GIF and video overlay indicators in timeline
* add exit button to home drawer
* fix: improve GIF detection by checking MIME type
* fix: handle GIF type in post viewer switch statement

## 1.5.1

* Maybe fix download issue

## 1.5.0

* Update Flutter
* Add ability to add an api key before scanning server

## 1.4.10

* Add easy way to append api key to server URLs

## 1.4.9

* Add german translation - Thanks @LorenorZorro3000

## 1.4.8

* Fix download indicator

## 1.4.7

* Add post count to tag suggestions
* Support for autocomplete.php (Safebooru and others)

## 1.4.6

* Stream videos instead of waiting for the full download
* Hide pause overlay on initial video load

## 1.4.5

* Fix backstack exit got blocked by the double back-tap prompt
* Fix update app button did not work properly

## 1.4.4

* Fix unable to exit app with double back-tap

## 1.4.3

* Update th-th, ja-jp, and uwu translation (@rinme)
* Fix download failed on danbooru (@makisukurisu)
* Update Flutter to 3.22.2

## 1.4.2

* Add zh-TW translation (@xperiazu21)
* Add zh-Hans translation (@History-exe)
* Update UK translation (@CakesTwix)

## 1.4.1

* Fix BooruOnRails web post url scanning
* Fix downloading images that has special characters name
* Fix scanning issues on realbooru
* Improve scanning mechanism
* Initial support for Szurubooru
* Japanese and Thai translation update (by @rinme)
* Update flutter to 3.10.5

## 1.4.0

* Add warning popup when using menu > clear all on Downloads screen
* Fix built-in updater did not works (bug since 1.3.8)
* Fix search suggestion and history filtering method
* Fix some jank on homepage caused by unnecessary layout rebuilds
* Optimize search screen UI performance
* Show recent changelog after updating the app
* Update flutter to 3.10.4

## 1.3.9
* Fix video player keeps playing when navigating to the next screen
* Apply high-framerate workaround for crappy OS such as OxygenOS
* Cleanup previous routes when pressing Home on sidebar
* Fix some UI performance issue

## 1.3.8
* Update flutter to 3.10.1
* Add UwUgish (or UwUnglish? oh my lord...) language (by @rinme and @Tienisto)

## 1.3.7
* Fix search suggestion text is not properly decoded/unescaped
* Relax search suggestion fetching update
* Update Turkish translation (by @kyoyacchi)
* Update Ukrainian translation (by @CakesTwix)

## 1.3.6
* DownloadsPage: add option to filter downloads by status
* Several UI updates, fixes, and improvement
* Update Indonesian language

## 1.3.5
* Fix backup archive creation after 1.3.2 (caused by download quality selection)

## 1.3.4
* Add buffering indicator to the video player
* Add pull-to-refresh on home screen
* Fix backup archive creation after 1.3.0 (caused by rating selection)
* Fix restoring large backup archive
* Update flutter to 3.7.7

## 1.3.3
* Update Turkish translation (by @kyoyacchi)

## 1.3.2
* Add option to select default quality when downloading
* Add support for booru-on-rails
* Add support for parsing post score
* Fix wrong page number starting point causing some of content to be missing
* Improve image zoom scaling algorithm
* Improve search suggestion
* Improve thumbnails rendering and limit it's height on very long picture (such as manga)
* Improve server url scanner
* Update Japanese and Thai translation (by @rinme)
* Update Ukrainian translation (by @CakesTwix)

## 1.3.1
* Add support for "rating:sensitive" parse and selection
* Fix buggy back-stack on search screen and homepage's sidebar
* Fix rating selection query compatibility issue
* Fix some UI bug on favorites-page's content viewer
* Update Bahasa Indonesia

## 1.3.0
* Add rating selection to search screen
* Add settings to only blur content on timeline
* Fix favorites page bottom bar
* Fix restore data permission on Android 12
* Initial support for backstack navigation
* Remove safe-mode on settings page (replaced with rating selection)

## 1.2.9
* Fix loading danbooru image on unstable connection
* Update Flutter to 3.7.0

## 1.2.8
* Add Russian translation (by @wheremyfiji)
* Add Ukrainian translation (by @CakesTwix)
* Update Flutter engine to 3.3.10

## 1.2.7
* Add Filipino language (by @maisans-maid)
* Add Japanese language (by @rinme)
* Add Turkish language (by @kyoyacchi)
* Fix add-button did not replace typed word on search screen
* Fix Keyboard Incognito settings always keep getting reset
* Fix nomedia creation issues
* Fix video player late fullscreen exit
* Improve tag blocker mechanism
* Initial support for backup and restore app data
* Update Indonesia translations
* Update Thai translations (by @rinme and @altinat)

## 1.2.6
* Add Thai language (by @altinat)
* Improve and fix several issues on video player
* Fix download status and progress not showing properly
* Keep screen awake when opening post viewer

## 1.2.5
* Add support for Incognito Keyboard mode (Settings -> Safe Mode -> Incognito Keyboard)
* Fix scanner is being blocked on some site (such as e621)
* Fix video player crash while loading source

## 1.2.4
* Fix parser error when post(s) contains a tag ended with percent

## 1.2.3
* Add support for Shimmie2-powered boorus
* Fix tags encoding issues
* Fix searching tag that has been blocked resulting in endless loading
* Other small bugfix and improvement on server scanner and parser

## 1.2.2
* Add Indonesian language (Bahasa Indonesia)
* A lot code architectural changes for more maintainable codebase
* Settings: add option to switch language (currently only English and Indonesian)
* Fix crash issues when tyring to update app due to missing permission
* Small UI fixes and improvements

## 1.2.1
* Fix tag suggestion for E621
* Fix settings > server > show original content not saved properly
* Fix metadata parsing issues on konachan and yandere
* Fix broken Gelbooru (XML) parser
* Fix content not properly loaded on Moebooru-based websites


## 1.2.0
* Add support for parsing E621
* Add settings to show original content on post preview
* Update flutter engine to 3.3.7 (actual fix for downloader crashing issues on Android 13)

## 1.1.9
* Fix favorite button color on day mode UI
* Fix video post did not recognized as video on rule34
* Preload previous and next post (only applied to photo post, not video)

## 1.1.8
* Fix flutter engine crashing when downloading files on Android 13

## 1.1.7
* Remove problematic Android 13 notification workaround (for some unknown reason it leads to app crashing on production build)

## 1.1.6
* Add option to disable UI Blur (might helps on low-end devices)
* Add support for Favorite posts
* Add workaround for downloader notification issues on Android 13
* Fix app update version checker
* Fix several UI issues
* Handle API origin redirection when scanning server
* Improve tag suggestion result

## 1.1.5
* Fixup load more button keep trying to load page endlessly

## 1.1.4
* Add support for custom server API address
* Add support for in-app-update
* Fix load-more did not work occasionally especially when post limit is at below 40
* Fix server data editing issues
* Fix several UI inconsistency
* Parse categorized tags for server that supports it (like danbooru)

## 1.1.3
* Revamp several UI elements
* Fix app cannot be closed after using "search tag" or "add tag to current search"
* Fix search history did not sorted properly
* Fix placeholder image did not get de-blurred after clicking show button
* Fix video player state inconsistency issues
* Improve double-back to close consistency

## 1.1.2
* Add option to clear image cache at settings
* Add option to hide downloaded media from gallery at settings
* Add option to set posts limit per load at settings
* Add changelogs viewer at about page
* Auto-load-more content on post viewer
* Downloads: Add option to redownload media when the file is missing
* Fix content loading issues 3dbooru (make sure to clear cache at settings after updating)
* Fix duplicated content issues while parsing api result
* Fix fullscreen restoration issues on Android 9 and below
* Improve search suggestion handling
* Various UI fixes and improvement

## 1.1.1
* Add download dialog and allow for downloading sample image (if exists)
* Add option to group downloaded files by server on Downloads page
* Add Settings option to blur content that rated as explicit
* Add support for Safebooru tag suggestion
  (you may need to reset server at Server -> "Reset to default" to update it)
* Add support for scanning old Danbooru v1.13.0 API (for example: 3dbooru)
* Add support for various booru post details (rating, sample image, resolution, art source)
* Add support to display sample image (lower version of original image) if exist
* Fix pause button can't be used while loading video
* Improve API parser stability
* Improve server scanning methods
* Several UI fixes and improvement
* Show preview image on Downloads page

## 1.1.0
* Add support for Android 13 themed icon
* Add option to edit existing server data
* Allow any server except last to be removed
* Add download progress indicator on Downloads Page
* Add About Page
* App icon update
* Fix all history did not show up on blank input
* Fix downloaded content did not appears on android gallery
* Fix duplicated tags when using append button on search suggestion
* Fix filename display issues on Downloads Page
* Fix retry button did not retry the current page

## 1.0.9
* New feature: Download content directly from the app!
* New UI: Material Design 3 with wallpaper-based color theme for Android 12
* Add more option to manipulate search tags on the floating action button
* Fix parsing Gelbooru API result
* Fix crashing when a server is removed
* Fix video player cannot be muted early
* Fix various UI-related issues
* Improve API transactions stability

## 1.0.8
* Fix clicking URLs did not open external browser
* Fix some minor issues on suggestion, favicon, and custom server scanning.

## 1.0.7
* New feature: Custom booru server
* UI Layout and theming improvement
* Fix deprecated code and update dependencies

## 1.0.6
* Add double back trigger to close app
* Improve search suggestion handling
* Improve video player implementation
* Update several deprecated code and dependencies
* and many other improvement under the hood

## 1.0.5
* Add copy-to-clipboard button to links on the post info page
* Add clear-all button for the search history
* Fix blocked tag list cannot be scrolled
* Fix safe mode for Danbooru
* Muting video volume is now persistent
* New pitch black theme option for the dark mode
* Now you can search the tag directly when selecting the list of tags on the post info page
* Several minor fix and enhancements for the UIs
* Update several deprecated code and dependencies

## 1.0.4
* Add a feature for blocking a particular tags from search result and history
* Several UI Improvement on Search bar (tag suggestion and history) and sidebar
* Now History entries can be removed by swipe it left
* Search suggestion and history entries on-click behaviour are changed, from adding to the search bar to directly search the particular entry.
* However, + button is added because it's really handy for searching multiple tags like before.
* Sidebar now shows the server's web icon instead of basic globe icon

## 1.0.3
* Properly sort search history from latest entry down to the oldest entry
* Fix similar search query are being saved to history (the already saved one are still exists, we have to manually clear it)
* Improve thumbnail quality especially on 2x and 3x grid
* Migrate Tags UI from flutter_tags to simple TextButton
* Update app dependencies

## 1.0.2
* Auto-scroll to the last opened post when go back to home
* Fix Search bar color did not updated when changing theme
* Implement simple update checker based on pubspec.yaml
* Improve Search suggestion behavior
* Make tags safe from being covered by floating action button
* Migrate video player from video_player package to better_player
* Theme switcher can also be persist and has an option to respect system theme
* Beautify drawer menu
* Show displayed source info on the Post Detail (for video post that has zip source)

## 1.0.1
* New Feature: Tag Search History
* Breaking changes: Migrate the settings storage from SharedPreferences to Hivedb.
  any changes on previous version not be preserved (selected server, grid number, safe mode).
* Improved Post tags UI

## 1.0.0
* Initial release
