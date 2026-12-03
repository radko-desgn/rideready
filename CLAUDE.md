# RideReady — Codebase Guide

> For Claude Code sessions. Everything needed to work on RideReady without re-deriving context.

## What This Is

RideReady is a mobile-first MTB suspension calculator — riders enter their weight, fork/shock model, and riding style to get recommended PSI and damping settings. All app logic lives in a single `index.html` file: CSS in `<style>`, HTML in `<body>`, JavaScript in `<script>`. No build tools, no npm, no modules.

---

## File Structure

```
index.html              — entire app (CSS + HTML + JS, ~11 000 lines)
CLAUDE.md               — this file
FEATURES.md             — human-readable feature summary (regenerate with /features)
vercel.json             — Vercel SPA rewrite (all routes → index.html; static files such as /assets and /fonts are served first) + long-cache headers (png/jpg/webp/svg/ico/woff2)
mtb_suspension_data.json — reference copy of suspensionData (not used by app)
bike-parts.png          — old Figma sprite for bike part icons (no longer used; icons are an inline SVG sprite)
bike-parts-transparent.png — alternate sprite (no longer used)
logo.png                — app logo
assets/terrains/        — Setup hero photos (WebP, 960 wide): terrain-xc-dry, terrain-trail-mixed, terrain-enduro-dh-wet
assets/bikes/           — Setup hero bike cut-outs (WebP with alpha, facing RIGHT so the rear shock shows): xc-hard, xc-soft, trail, enduro, downhill. All on one 652×548 canvas, scaled to the same rear-wheel size, with the ground line and front-tyre contact point in the same place (keep that if you replace one)
assets/brand/           — logo lockup keyed out of logo-new.png (transparent WebP): logo-mark (ring + mountain + fork), logo-wordmark (RIDE SETUP), and -light variants (white parts → near-black ink) for light surfaces. logo-new.png itself stays as is (favicon / OG)
fonts/                  — self-hosted woff2 (latin, variable): big-shoulders-display-latin, instrument-sans-latin (OFL 1.1)
design-directions/      — design reference (mockups + source art); not loaded by the app, don't edit
supabase/migrations/    — SQL to run in the Supabase SQL editor (e.g. 2026-11-24_my_garage.sql)
.paul/                  — PAUL project management (STATE.md, ROADMAP.md, PROJECT.md, phases/)
.claude/commands/       — Claude Code slash commands (/features, /suspension-data, /seo-pages)
```

---

## Data Model

### `suspensionData` (~line 2750)

Global JSON const. Shape:

```js
suspensionData = {
  version: "2.0",
  brands: {
    rockshox: { forks: [Model, ...], shocks: [Model, ...] },
    fox:      { forks: [...], shocks: [...] },
    dvo:      { forks: [...], shocks: [...] },
    ohlins:   { forks: [...], shocks: [...] },
    manitou:  { forks: [...], shocks: [...] },
  }
}
```

**Model object fields:**

| Field | Type | Notes |
|-------|------|-------|
| `model` | string | Display name, e.g. `"Lyrik"` |
| `series` | string | e.g. `"Trail"`, `"XC"`, `"DH"` |
| `travel_mm` | number[] | Available travel options, e.g. `[140, 150, 160]`. Forks only. |
| `air_spring` | string | e.g. `"DebonAir+"`, `"FLOAT EVOL"` |
| `sag_percent` | `{min, max}` | Target sag range, e.g. `{min:25, max:30}` |
| `max_pressure_psi` | number | Upper safe limit |
| `pressure_chart` | PressureEntry[] | Weight → PSI lookup (see below) |
| `formula_psi` | `"weight_lbs"` \| undefined | If present, overrides pressure_chart |
| `damping` | DampingObj \| undefined | Damping adjuster info |
| `volume_spacers_supported` | boolean | Optional |
| `secondary_chamber` | object | Optional — Öhlins, DVO Topaz dual-valve models |
| `setup_notes` | string | Optional — model-specific notes shown in UI |

**PressureEntry:**
```js
{ min_kg: 60, max_kg: 70, min_psi: 85, max_psi: 95 }
// Interpolate linearly within range
```

**DampingObj:**
```js
{
  damper: "Charger 3",           // display name
  rebound?:     ClickAdjuster,
  rebound_lsr?: ClickAdjuster,   // low-speed rebound
  rebound_hsr?: ClickAdjuster,   // high-speed rebound
  lsc?:         ClickAdjuster,   // low-speed compression
  hsc?:         ClickAdjuster,   // high-speed compression
  compression?: { label: string }, // mode label only (e.g. "Open / Pedal / Lock")
  ride_style_adjust?: {
    xc_trail:    { rebound?: delta, lsc?: delta, hsc?: delta },
    all_mountain: { ... },
    enduro_dh:   { ... },
  }
}
```

**ClickAdjuster:**
```js
{
  starting_clicks: [
    { min_kg: 60, max_kg: 80, clicks: 8 },
    ...
  ],
  total_clicks: 18
}
```

**Damper names in the dataset** (from all brands):
- RockShox: Charger 2/2.1, Charger 3, Motion Control, Motion Control Silver/Gold, Kwik-Toggle/TPC, Kwik-Toggle/Motion Control, ABS+ DH, ABS+ Jump Stack, Thru Shaft, Thru Shaft/RCT3, RCT3, Coil
- Fox: GRIP, GRIP2, GRIP2 (Factory/Performance Elite), FIT4, FLOAT DPS, FLOAT X, FLOAT X2, DHX/VAN RC, FLOAT DHX Air
- DVO: D1/D1 SL, D1 SL (DH), VTT-6P (Expert)/TPC+ (Pro), IPA, IPA+HSC, IPA (Incremental Platform Adjust), Jade X/Standard, T3
- Öhlins: Öhlins 36mm TTX Air Cartridge, Öhlins TTX Air Cartridge, TTX Twin-Tube (3 variants)
- Manitou: TPC (Expert)/TPC+ (Pro)

### `tyreData` (~line 2630)

```js
tyreData = {
  brands: {
    maxxis: { models: ["Assegai", "Minion DHF", ...] },
    ...
  },
  modifiers: {
    terrain: { hardpack: -3, mixed: 0, loam: +2, ... },
    rider_style: { ... },
    insert: { none: 0, insert: -3 },
    mullet: { ... }
  }
}
```

### `SYMPTOM_FIXES` (~line 3497)

```js
[{
  id: 'harsh-bumps',
  label: 'Harsh on small bumps',
  icon: 'activity',              // sprite name → #i-activity (see Icons convention)
  component: 'Fork & shock',     // 'Fork' | 'Rear shock' | 'Fork & shock' | 'Tyres'
  fixes: [
    { title: 'Reduce high-speed compression (HSC)', detail: '...' },
    ...  // 3 fixes per symptom, ordered: quickest trailside first
  ]
}]
// 6 entries total
```

### `BRAND_LABELS` (~line 2755) and `RS_LABELS` (~line 3180)

```js
const BRAND_LABELS = { rockshox: 'RockShox', fox: 'Fox', dvo: 'DVO', ohlins: 'Öhlins', manitou: 'Manitou' };
const RS_LABELS = { xc_trail: 'XC / Trail', all_mountain: 'All Mountain', enduro_dh: 'Enduro / DH' };
```

---

## Key Functions

### Calculator

| Function | Line | Description |
|----------|------|-------------|
| `renderSetupSheet()` | | **Live** Suspension output (no Calculate button any more). Valid = rider weight 20–200 + a fork or shock: fills `#fork-result` / `#shock-result` with `buildPartSheetHTML`, shows `#setup-sheet`, sets `pendingCalc`, rebuilds the Roaster only when the parts change (`roasterKey`), calls `syncPrimaryBar()`. Invalid: hides the sheet, `pendingCalc = null`. Shows no errors. `calculate()` is now just an alias (old callers that "calculate" after loading a save) |
| `buildPartSheetHTML(type, sel, weightKg, opts)` | | One part of the setup sheet: Air pressure (or "Coil, no air to set"), Sag (fork mm via `sagMmText`, shock %, with the `.sag-help-btn` → `openSagVerify`), the counting direction **once** if every dial shares `count_from` (else one `.jc-dir-row` per dial), each dial as `n / total` with its code (REB/LSR/HSR/LSC/HSC), compression mode, then a `<details class="jc-more">` with reference data and notes. Re-rendered HTML is diffed (`dataset.html`) so focus and the open drawer survive. `opts.saved = { psi, damping }` shows a stored setup's own numbers (garage Full specs) |
| `partPsi(model, weightKg, adjust, weather = currentWeather)` | | PSI = `computePSI` + bike-weight adjustment (× `WEATHER_COLD.psiFactor` 1.05 when cold), capped at `max_pressure_psi`. Shared by the hero readout, the sheet and `pendingCalc` |
| `setWeather('warm' \| 'cold')` / `currentWeather` / `WEATHER_COLD` | | **Weather**, shared by both calculators (not persisted; a loaded save sets it). No manufacturer publishes per-model warm/cold values (Fox measures its charts at 21–24 °C), so Cold (under ~10 °C) is a rule applied to every model by its dials (owner-approved Dec 2026, from Fox manuals + Singletracks / Pinkbike cold-weather guidance and the gas law): air +5% (pump at home, right on the cold trail), rebound (REB / LSR, not HSR) 1 click faster and LSC 1 click softer, signed by the dial's `count_from` (`clickDir`: fully_closed +1, fully_open / center −1; sweep / lever unchanged); tyres +1 psi (`weatherMod`, in the "How we got" tally). Saves store it: `damping_snapshot.weather` / tyre `data.weather`; tickets add "Cold" to the meta |
| `renderTyreSheet()` / `buildTyreSheetHTML()` | | Same for Tyres (`#tyre-sheet`, `pendingTyreCalc`): one Pressure line per tyre and a "How we got N psi" drawer with the modifier tally. `calculateTyres()` is an alias |
| `renderSetupSheets()` | | Both sheets. Called at the top of `renderHeroReadout()`, so every trigger that refreshes the hero (inputs, setters, value/checked setters, sub-tab switch, unit) refreshes the sheets |
| `syncPrimaryBar()` / `onPrimary(tab)` | | The "Save setup" bar (`.th-primary`, Big Shoulders): `aria-disabled` until valid; label "Save changes" while editing, "Update setup" while a save is loaded, else "Save setup". A tap while muted runs `validateSuspension()` / `validateTyres()` (error card + focus on what's missing); valid → `updateLoadedSave()` or `openSaveNameRow()` / `openTyreSaveNameRow()`. Enter in a weight field validates and blurs (it no longer opens the save prompt) |
| `setPressureUnit(unit)` / `fmtPressure(psi)` | | One PSI \| BAR switch (in each sheet's stub) for the hero and both sheets; localStorage `rr_pressure_unit`. BAR = 2 decimals |
| `computePSI(model, weightKg)` | ~3133 | Returns PSI number — uses `formula_psi` if present, else `interpolatePSI()` |
| `interpolatePSI(chart, weightKg)` | ~2826 | Linear interpolation within matching pressure_chart weight range |
| `getClicksForWeight(startingClicks, weightKg)` | ~3189 | Finds base clicks for a given weight from ClickAdjuster |
| `applyStyleDelta(clicks, total, delta)` | ~3198 | Applies ride style delta to base clicks, clamped to 0–total |
| `computeDampingSnapshot(model, weightKg, { rideStyle, isEBike, weather })` | ~3140 | Returns compact `{ damper, rebound, lsc, hsc, rideStyle, weather, ... }` for saving (cold clicks per `WEATHER_COLD`). Defaults to `currentRideStyle`; `isEBike` adds the same +1 rebound the result card shows (before this, e-bike saves stored one click less than the card displayed) |
| `sagMmText(model)` | | Fork sag in mm at max travel (`"38–51mm"`) or null; shared by `buildPartSheetHTML` and the garage specs sheet |

### Tab System

| Function | Line | Description |
|----------|------|-------------|
| `switchTab(tab)` | ~4025 | Activates `#tab-{tab}` + `#nav-{tab}` (sets `aria-current`) and `#app-content[data-tab]` (Setup hides the shared `<header>`, its hero has the logo); calls `renderFixitTab()` or `renderGarage()` as needed; tapping Garage while on a bike page returns to the list; leaving the Garage closes the ⋯ menu / rename |
| `renderFixitTab()` | ~4036 | Lazy render — populates `#fixit-inner` from `SYMPTOM_FIXES`; runs once (`fixitRendered` guard) |
| `toggleSymptom(id)` | ~4073 | One-open accordion for Fix It cards; closes previous via `openSymptomId` |

**Tabs:** `setup` | `garage` | `fixit` | `settings` (nav order; 4 items since the Saved tab was folded into the Garage, Dec 2026; labels 0.72rem Instrument Sans, which still fits "Settings" at 320px; active item = red-orange text + red-orange marker on the top edge). Nav icons: Setup `gauge`, Garage `bike`, Saved `bookmark`, Feel `lightbulb`, Settings `settings`
Each tab: `#tab-{name}` panel + `#nav-{name}` button. `.tab-panel.active` and `.nav-btn.active` toggled by `switchTab()`.

**Setup sub-tabs:** `switchSetupSubTab('suspension' | 'tyres')`: the Suspension | Tyres switch in the hero's top bar (`.th-seg`, a `role="tablist"`; ←/→/Home/End move between the tabs). Sets `setupSubTab` and calls `updateHeroArt()`.

### Launch splash

`#splash` (static HTML right after `<body>`, CSS block "Launch splash" at the end of `<style>`) shows on **every app open** (owner request, Dec 2026): the logo mark drops in and settles into its sag (`splashMark`, the same suspension motion as the garage's `gbSag`), the wordmark wipes in, then the slogan **"Set it. Ride it."** ("Ride it." in `--ember-ink`). It fades out after ~1.2 s (`splashOut`); a tap or any key skips it; it removes itself on `animationend` (4 s safety timeout). Reduced motion: still, gone after 0.7 s. A one-line inline script before it applies the stored light theme so it never flashes dark, and the light / dark logo files swap by `body.light-theme`. Decoration only (`aria-hidden`). Skipped when `navigator.webdriver` is true, so Playwright tests and crawlers get the app at once (to test the splash, override `Navigator.prototype.webdriver` in an init script). The first-visit onboarding welcome (`#onb-welcome`) is separate and still shows after it.

### Setup screen ("Trailhead")

Concept: the sign at the top of the trail. A full-bleed terrain photo fades into the page; the bike cut-out (facing right, rear triangle and shock in view, only the front wheel may run off the right edge) stands on the sheet's crisp top edge with a ground shadow; a trail-sign plate names the terrain with its grade marker; the ride style is the big condensed headline. Below the edge, the "sheet" is a mechanic's **job card** (structure spec by the ui-designer agent, Dec 2026; reordered Dec 2026 at the owner's request so the ride comes first). Three groups, 32px apart (no step numbers, owner removed them): **The ride** (`#grp-ride`: `#ride-suspension` = Ride style; `#ride-tyres` = Ride style + Terrain; `switchSetupSubTab` shows the right one; then the shared **Weather** Warm \| Cold track), **Rider & bike** (Riding picker line, then the weight cells), **Fork & shock** / **Wheels & tyres** (Wheel size label + 27.5″ \| 29″ \| Mullet, then one `.th-panel.th-tyre-panel` per tyre). Then the action row (status line, red-orange **SAVE SETUP** bar, Reset, error card) and, after a 32px break, the **setup sheet** (`.jc`, a ticket with a perforation) that renders live. Four controls only: line (`.th-line`: label · dotted `.th-lead` · value · `.th-chev`), cell (`.th-wfield`: label over value or switch; `.th-cell-pick` for width, `.th-cell-toggle` for switches), grade track (`.th-grades`), primary bar (`.th-primary`). Spacing tokens `--space-1..6` (4/8/12/16/24/32). There is no Calculate button: the hero readout and the sheet both follow every input live. Motion on Setup is limited to the hero swap (see `swapHeroImg`) and the readout flash. Compact by design: at 390×844 the Suspension form through the Save bar fits one screen (hero 262px since Dec 2026; the ride-first order makes the page longer, so the bar sits lower: `html { scroll-padding-bottom }` keeps focused controls above the fixed nav). CSS: the "Job card" block at the very end of `<style>`.

Layout of `#tab-setup`: `#setup-hero` (`.th-hero`: photo `#hero-photo`, bike `#hero-bike`, top bar with `h1.th-logo` (logo mark `alt="RideSetup"` + wordmark `alt=""`, the white version in both themes since it sits on the photo) + `.th-seg`, then `.th-trailhead` with `#hero-terrain` and `h2#hero-headline`) → `.th-sheet` (group 1 `#grp-rider` with `#riding-bar` + `.th-weights`, then `#subtab-suspension` (parts, ride style, `.th-actions`, `#setup-sheet`, `<details id="roast-section">`) and `#subtab-tyres` (wheels & tyres, trail, `.th-actions`, `#tyre-sheet`)). `#loaded-banner` / `#edit-banner` / `#tyre-loaded-banner` are `.th-status` lines inside `.th-actions`; show them with `style.display = ''` (CSS makes them flex).

**"Riding" picker (`#riding-bar`, `.th-ride`, top of the sheet, shared by both sub-tabs):** shown only to signed-in riders (or the localhost dev garage) with at least one bike. `renderRidingBar()` draws the trigger (a `.th-line`: "Riding ····· name") and a menu of garage bikes plus "No bike". `chooseRidingBike(id)` → `setActiveBike(id)` (fills both calculators) + `bikeRideToast`; `''` clears the active bike and calls `restorePinnedWeights()` (pinned rider / bike weight + e-bike). `renderGarage()` calls `renderRidingBar()` first, so every garage change (load, sign-out, ride, edit, delete) keeps it in sync; `loadGarageSaveById` calls it directly. Escape / outside click close it like any `.cs-wrap`.

**Shared rider row (`.th-weights`, top of the sheet under the Riding picker, above both sub-tabs):** the app's only rider weight input `#weight-input` (pin `#weight-pin-btn`, "Remember my weight"), `#bike-weight-input` (pin `#bike-weight-pin-btn`) and `#ebike-toggle`. Both calculators read these; Tyres has no weight input of its own any more (`#tyre-weight-input` and `onTyreWeightInput()` are gone). `inputmode="decimal"`, 20px text (18px under 375px). `fitWeightInput(el)` sizes each input to its text so "kg" sits after the number (the inputs' `value` setter is wrapped, so programmatic fills resize too). Errors: `setFieldInvalid(id, invalid, describedBy)` puts `.is-invalid` on the `.th-wfield` + `aria-invalid`; `validateSuspension()` / `validateTyres()` and `onWeightBlur()` set it, `onWeightInput()` / `onBikeWeightInput()` clear it (bike weight outside 5–60 is only flagged; the sheets fall back to 14 kg for an empty field, as before).

| Function | Description |
|----------|-------------|
| `heroArtFor({ rideStyle, forkSeries, shockSeries })` | **Pure.** → `{ terrain, bike }` keys. Terrain from `RIDE_STYLE_TERRAIN` (xc_trail → xc-dry, all_mountain → trail-mixed, enduro_dh → enduro-dh-wet); bike from the fork's series via `bikeForSeries()`, else the shock's, else `RIDE_STYLE_BIKE` (xc-soft / trail / enduro). **The hero follows the Suspension selections only**: the Tyres sub-tab shows the same hero, and tyre picks never change it |
| `bikeForSeries(series, hasShock)` | Series starting "XC" → `xc-hard` (no shock) / `xc-soft`; Trail, Trail/XC, Trail/All-Mountain → `trail`; Trail/Enduro, Enduro → `enduro`; Enduro/DH, DH, DH/Downhill → `downhill`; anything else (Fat/Plus, Jump/Street/Park) → null |
| `updateHeroArt()` | Reads the calculator state, swaps photo + bike (`swapHeroImg(img, src, 'photo' \| 'bike')` decodes first, so no blank frame), the plate (`HERO_TERRAINS` name + `#g-*` marker) and the headline (the ride style). Called from `selectOption`, `clearSuspensionSelection`, `setRideStyle` and `resetAll` only (so loading a save or a garage bike updates it too); not from `switchSetupSubTab` or any Tyres control. No-op until `heroReady` is set at the end of the script |
| `renderHeroReadout()` / `heroReadoutModel()` / `queueHeroReadout()` | **Hero readout.** Once a fork or shock is picked and the rider weight is 20–200, the ride-style headline is visually hidden (it stays the focus target and the heading for screen readers) and `#hero-readout` shows, per part: name in its colour (`--hero-gold` / `--hero-teal`, dark in both themes) + "PSI", the big number, and only the click adjusters that part has (Rebound or LSR/HSR, LSC, HSC). The plate then reads "Ride style · 85 kg". Same numbers as the result cards: `computePSI` + `bikeWeightPsiAdjust()` (shared with `calculate()`) and `computeDampingSnapshot` (ride style, e-bike +1 rebound). Coil shocks show "Coil". It re-renders from `updateHeroArt()` and, via `queueHeroReadout()` (one per frame), from the weight inputs' `value` setters / `input` events and the e-bike switch's `checked` setter / `change`, so code fills (garage bike, saves, pinned weights) update it too. A value that changed (same part) flashes `--hero-ember` once, only when `heroShouldAnimate()` |
| `swapHeroImg(img, src, kind)` / `heroShouldAnimate()` | Hero motion: the old image stays on top as a cloned ghost and leaves while the real `<img>` shows the new one. Photo: ghost fades out (520 ms), new photo settles from scale 1.04 (900 ms). Bike: ghost rides out right (340 ms, ease-in-quart), new bike rolls in from the left (560 ms, ease-out-quart). The sign + headline fade up when their text changes. Only animates within 1.5 s of a pointer/key input while Setup is the active tab, so Garage loads, saves and startup swap instantly; never with reduced motion. Web Animations API, transform/opacity only |
| `setPressed(id, on)` | `.active` + `aria-pressed` together for the grade / wheel-size buttons |
| `focusSetupHeading()` | After a hop to Setup (New setup, Load in Setup) focuses `#hero-headline` (`tabindex="-1"`), never an input, so no soft keyboard opens |

**Icons on the choice buttons** (Dec 2026, replacing the trail-grade markers there): ride styles / bike categories use custom trail-profile symbols `i-rs-xc` (rolling), `i-rs-trail` (peaks: Trail and All Mountain), `i-rs-enduro` (descent), `i-rs-dh` (drop); terrain uses Lucide `i-droplet-off` / `i-droplet` / `i-droplets`; weather `i-sun` / `i-snowflake`. The grade markers stay on the hero plate, Garage cards and Saved group headings (the trail-sign idea). **Headline** (owner, Dec 2026): one line (`white-space: nowrap`), 42px / 30px `.is-long` (34 / 24 under 375px); the white terrain plate is hidden until the readout shows (`.th-trailhead:not(.has-readout) .th-plate`), where it labels the numbers. **Hero intro** `#hero-intro` (owner request, an exception to the no-helper-text rule): one line on what the app is for under the headline, hidden once the readout shows.

Images: only the default hero photo is in the HTML with `fetchpriority="high"`; the others load when `updateHeroArt()` first needs them. All hero art is decoration (`alt=""`, `aria-hidden`); generated, illustrative images, not real places or products.
**Bike page sub-tabs:** `switchSavedSubTab('suspension' | 'tyres')` (Suspension | Tyres on a Garage bike page, see "Garage (UI)")

### Sag Modal

| Function | Line | Description |
|----------|------|-------------|
| `openSagVerify(btn)` | ~2967 | Reads `data-sag-*` attrs from trigger button, populates modal, opens it |
| `closeSagVerify()` | ~2988 | Removes `.open`, resets corrector input/result |
| `calcSagCorrection()` | ~2996 | Live PSI correction: `deviation = measuredPct - targetMid`; `correction = round(deviation)` |

Trigger button `data-*` attrs: `sag-min`, `sag-max`, `sag-mm` (forks only), `sag-travel-max` (forks only).
Modal backdrop ID: `#sag-modal-backdrop`. Content target: `#sag-modal-body`.

### Bike editor and specs modals (My Garage)

Static shell `#bike-modal-backdrop` > `#bike-sheet` (bottom sheet, `role="dialog"`), same pattern as the sag modal: `openBikeEditor(btn)` reads `btn.dataset.bikeId` (none = new bike), fills the form and stores the id on `backdrop.dataset.bikeId`; `closeBikeEditor()` removes `.open` and resets errors. While open: `#app-content` is `inert`, Tab is trapped, Escape closes an open picker first and then the sheet, and focus returns to the trigger (looked up by its `data-focus-key`, since cards re-render). The form is built from Setup's job-card components (spec: ui-designer, Dec 2026): "Copy from Setup" (`.be-fill`), then groups **The bike** (Name / Brand / Model / Year cells `.th-wfield.be-cell`, then Category as a 4-way grade track: XC \| Trail \| Enduro \| DH; All Mountain dropped Dec 2026, old rows coerce to Trail, and a Trail bike sets Setup's All Mountain ride style), **Rider & bike** (`.th-weights`: rider in kit, bike, e-bike; the kg inputs fit their text via `fitBikeKgInputs()`), **Fork & shock** and **Wheels & tyres** (`.th-line` pickers reusing the Setup dropdown component + data with `<button>` options, width / tubeless / insert cells), then **Delete bike** (`#be-delete-btn`, edit mode only → `deleteFromEditor()`). Category and wheel size are real radio groups (`.be-radios`: visually hidden `<input>` + `label.th-grade-btn`). Errors: `p.be-error#be-err-{field}` under each group, `.is-invalid` on the cell / `.has-error` on a line. Foot: `.th-reset` Cancel + `.th-primary#be-save-btn` (label in `#be-save-label`). `visualViewport` pins the sheet above the iOS soft keyboard.

`#specs-modal-backdrop` (Full specs) uses the same sheet classes and the same Escape / focus-trap handler, which acts on whichever `.bike-modal-backdrop.open` is showing.

### Saves

| Function | Line | Description |
|----------|------|-------------|
| `renderSaves({ refresh = true })` | | Async — fetches `saves` from Supabase into `cachedSaves` (skip with `refresh: false`, e.g. to regroup once the garage loads), then `renderSavedList('suspension')`. Localhost dev garage: `devSuspensionSaves()` in-memory fakes, no Supabase call. Guests and signed-out riders (`!hasSavedAccount()`) get the guest state (`renderSavedGuest()`), never a blank tab. First fetch shows a blank book + sr-only "Loading your setups…"; a fetch error shows "Couldn't load your setups" |
| `renderTyreSaves({ refresh = true })` | | Same for `tyre_saves` / `cachedTyreSaves` / `renderSavedList('tyre')` (dev: `devTyreSaves()`) |
| `refreshSavedTickets()` | | Re-render every ticket from the caches (both Saved lists + `renderGarage()` when the Garage shows). Called after anything that changes the loaded / editing state: `loadSaveNoEdit`, `unloadSave`, `updateLoadedSave`, `editSaveInSetup`, `cancelEdit`, `loadTyreSaveById`, `unloadTyreSave`, rename |
| `deleteSavedSetup(kind, id)` (`deleteSave(id)` / `deleteTyreSave(id)` wrap it) | | Confirm names the setup ("…Your numbers stay in Setup." when it's loaded), the ticket `<li>` leaves with `.removing` (skipped under reduced motion), DB delete (dev: in memory), then clears `loadedSaveId` / `editingId` / `loadedTyreSaveId` **and hides their Setup banners**. Focus: next ticket's ⋯, else previous, else the active tab; Cancel puts it back on the ⋯ |
| `editSaveInSetup(id)` (`startEditName` is an alias) | | "Edit in Setup": `setActiveBike(save.bikeId)` when that bike exists (so it also fills the Tyres calculator, as Load in Setup does), clears `loadedSaveId`, loads the setup, Editing banner, Setup › Suspension, `focusSetupHeading()` |
| `openReplaceSheet(name, dbRow, onDone, { items, max, kind })` | | At the cap: `role="dialog"` sheet, "All 5 {suspension\|tyre} slots are full", one `<button aria-label="Replace {name}">` per setup (meta = bike · relative time), Esc / Keep them all closes. `onDone(replaceId, oldName)`; both callers toast "“new” replaced “old”." |
| `syncSavedBanners()` | | Puts the cached names into `#loaded-banner-name` / `#edit-banner-name` / `#tyre-loaded-banner-name` (after a rename or refetch) |
| `importLocalTyreSaves()` | ~8054 | One-time move of old localStorage `tyre_saves` into the account (up to the cap); then removes the key and sets `rr_tyre_saves_imported_v1` |
| `showWhatsNew()` / `WHATSNEW_VERSION` | | One-time "What's new" card for riders who already onboarded; bump the version (now `garage-v1`: setups on bikes, weather, ride-first Setup) and edit `#whatsnew-backdrop`'s list to announce a release. Test scripts set `rr_whatsnew` to the current version |
| `showGuestSavePrompt(context)` | ~6854 | Register/login hint (confirm modal, primary tone) shown whenever a signed-out user tries to save, delete a save or use the garage. `context`: `'save'` \| `'garage'` |
| `openConfirm({ …, cancelLabel, tone, onCancel })` | ~5599 | Shared confirm modal. `tone: 'primary'` for non-destructive prompts; `onCancel` fires on Cancel/Escape |

### Garage (data layer)

| Function | Line | Description |
|----------|------|-------------|
| `garageStore.list / get / create / update / remove` | ~6498 | Supabase-only bike CRUD (all wrapped in `withTimeout`). Guests: reads resolve empty, writes show the register hint and reject (`err.code = 'auth_required'`). `create` pre-checks `MAX_BIKES`. `remove` counts linked saves, confirms with the count, deletes (DB cascades the saves), refreshes both save lists. DB errors are toasted inside the store |
| `normaliseBike(raw)` | ~6298 | → `{ bike, unresolved }` or null. Clamps ranges, coerces enums, fills defaults; keeps unknown model refs but lists them in `unresolved` |
| `validateBike(bike)` | | → `{ ok, errors }`, errors keyed by field. Run on editor input *before* normalising |
| `bikeToRow` / `rowToBike` | | camelCase `BikeProfile` ↔ `bikes` row |
| `setActiveBike(id)` / `applyBikeToCalculators(bike)` | | Active bike (localStorage `rr_active_bike`) pre-fills both calculators via the existing setters; returns unresolved parts |
| `loadGarage()` / `clearGarageState()` | ~6709 | Called from the auth handler on sign-in / sign-out |
| `findModel` / `findTyreModel` | | Exact name match, then `MODEL_ALIASES` (`{ 'old name': 'new name' }`) for renamed models |
| `friendlyDbError(err, prefix)` / `dbErrorCode(err)` | | Maps `garage_full` / `saves_full` / `tyre_saves_full` trigger errors to friendly copy |
| `devGarageActive()` / `devGarage` / `devBikeRows()` | | **Localhost only**: hostname is localhost/127.0.0.1, nobody signed in, not in guest mode. `garageStore` then runs against an in-memory store seeded with 3 bikes (enduro, e-bike, XC hardtail with an unresolved fork) linked to the dev fake saves (Enduro Rig: "Dry Trail", "Bike Park", "Wet Roots"; Wild E: "Trail Mix"; the hardtail: none). The fakes are computed with the calculator's own functions (`devCalcSave`, `devTyrePsi`) so their numbers match what Setup shows for the same inputs. Delete cascades into `devSuspensionSaves()` / `devTyreSaves()`. Never calls Supabase. `requireAccount('garage')` treats it as signed in |

### Garage (UI)

Concept (spec: ui-designer, Dec 2026; reworked Dec 2026 at the owner's request: **the Saved tab is gone, setups live on their bike**; no hooks, no hanging, no "Riding" / "Ride this bike"). `#garage-inner` is the list: head (`MY GARAGE`, "n of 5 bikes", Add bike) and one plain card per bike (thumbnail stage left; name tag, make · year, category marker + e-bike right; a `.gb-count` row "2 suspension · 1 tyre ›" with a warning icon when a part is no longer listed). The whole card is one button (`button.gb-open` laid over it, `aria-label` = name + counts; the tag's clip-path rules out a stretched link). A card opens the bike's page `#garage-bike` (`garageBikeId`): back link "‹ My garage", a big header card (`.gb-card.is-active`: stage, name plate, make, category, missing-part status + Edit, **NEW SETUP** bar → `startSetupForBike`, edit icon), then that bike's setups behind `#saved-seg` Suspension \| Tyres (counts per bike), then the Build sheet drawer. Setups saved before bikes were required (no `bike_id`, or a bike that's gone) show on a "Without a bike" card (`GARAGE_NO_BIKE`) only while there are some. Tapping Garage in the nav while on a bike page goes back to the list. The shared header's tagline is hidden on the Garage.

| Function | Description |
|----------|-------------|
| `renderGarage()` | Shows the bike page when `garageBikeId` is set and still exists (`renderGarageBike()`), else the list: guest pitch (signed out / guest), placeholder while `garageLoading`, empty state (+ the "Without a bike" card), or head + `.gb-list` of cards. At 5 the Add button is `aria-disabled` + `#garage-full-note`. Re-runs on every change (no run-once guard) |
| `openGarageBike(id)` / `closeGarageBike()` / `renderGarageBike()` | Open a bike's page (or `GARAGE_NO_BIKE`), focus `#gbike-title`; back to the list with focus on that card (`open-{id}`). `renderGarageBike` draws `#gbike-head`, `#gbike-build` and both setup lists |
| `isNoBikeSave(s)` / `bikePageSaves(list)` / `setupCountText(s, t)` | Which setups belong to the open page; "2 suspension · 1 tyre" / "No setups yet" |
| `startSetupForBike(kind)` | NEW SETUP / "Set one up" on a bike page: drop any loaded / edited setup, `setActiveBike` (fills both calculators), Setup on that sub-tab. The new setup's save prompt then defaults to this bike |
| `garageCardHTML(bike, i, enter)` / `garageNoBikeCardHTML(counts)` / `garageMadeHTML(b)` / `garageMetaHTML(b)` | List card (see concept). Focus keys: `open-{id}` (list), `new-{id}`, `edit-{id}`, `fix-{id}`, `gbike-title` (bike page) |
| `bikeStory(bike)` | The bike's linked setups `{ susp, tyres, n, last }` (list counts) |
| `garageBuildHTML(bike, miss)` / `buildSummary(bike)` / `toggleBikeBuild(id)` | Build sheet drawer: Setup's sheet lines (`.gb-row` + `.th-lead`): rider in kit, bike, fork, shock, wheels, front, rear; missing parts in ember with "No longer listed". Open state in `garageOpenBuild`. Both drawers go through `toggleGarageDrawer(kind, id)` |
| `loadGarageSave(btn)` / `loadGarageSaveById(kind, saveId, bikeId)` | "Load in Setup" (Garage, Saved, specs sheet): `setActiveBike(bikeId)` first (bike weight, e-bike, parts; skipped when `data-bike-id` is empty), then the existing `loadSaveNoEdit` / `loadTyreSaveById` (switch to Setup › Suspension / Tyres), toast. A setup that's already loaded or being edited (`isSaveLoaded`) only opens Setup, so a second tap never overwrites what the rider changed since |
| `ticketHTML(kind, s, b, meta, cols, opts)` / `suspTicketHTML(s, b, opts)` / `tyreTicketHTML(s, b, opts)` | The job ticket, shared by the Garage drawer and Saved. `kind` 'suspension' \| 'tyre'; `b` may be null (`data-bike-id=""`). `opts.level` = name heading tag (Garage h5, Saved h4); `opts.loaded` = plate name (`--grade-sel-bg` + ember underline) and the right stub becomes `.gb-tk-btn.is-loaded` "Loaded in Setup" → `openSetupFromSaved(kind)` (no reload), shown in the Garage drawer too; `opts.saved` (Saved only) = ⋯ button `#sv-more-{kind}-{id}`, `<li id="tk-{kind}-{id}">`, relative time appended to the meta, the inline rename form while `renaming` matches. Focus keys: Garage `specs-{id}` / `load-{id}`, Saved `specs-sv-{kind}-{id}` / `load-sv-{kind}-{id}` / `sv-more-{kind}-{id}` (prefixed because both tabs hold the same ticket in the DOM) |
| `openSaveSpecs(btn)` / `closeSaveSpecs()` / `loadSaveFromSpecs()` | "Full specs" sheet, static shell `#specs-modal-backdrop` (`data-save-id`, `data-save-kind`, `data-bike-id`): title + one meta line (`#specs-eyebrow.specs-meta-line`), body `.specs-parts` of `.jc-part` blocks, foot = one `.th-primary` LOAD IN SETUP. Suspension: `suspensionSpecsHTML` = `buildPartSheetHTML(…, { saved: { psi, damping } })`, i.e. the **saved** PSI and clicks, not recalculated (no sag-help button). Tyres: `tyreSpecsHTML` = pressure, wheel, width, tubeless, insert per tyre (`sheetLine`) |
| `bikePhotoHTML(key, { cls, outline })` / `bikeArtFor(bike, opts)` / `bikeArtKey({ category, fork, shock })` | The Garage uses the **same WebP cut-outs as the Setup hero** (`/assets/bikes/{key}.webp`), standing on the bottom edge. `bikeArtKey` picks like `heroArtFor`: the fork's series (`bikeForSeries`), then the shock's, then the category (`categoryBikeKey`). Markup `.gb-art` > `.gb-shadow` / `.gb-bike` > `img.gb-frame`; `.is-active` / `.on-floor` sag the frame (`scaleY(.972)`). `outline: true` renders `.gb-silhouette` (CSS mask of the cut-out) for the empty / guest states. Used by the cards, empty / guest states and the Setup Riding menu |
| `deleteGarageBike(id)` / `deleteFromEditor()` | From the editor's Delete bike: close the sheet, then `garageStore.remove` (confirm names the bike and what goes with it, cascade) → leave animation → re-render. Kept the bike → focus returns to its Edit button |
| `openBikeEditor(btn)` / `closeBikeEditor()` / `submitBikeEditor()` | See "Bike editor and specs modals". Submit runs `validateBike` (inline errors, focus first invalid, live re-validation afterwards), then `garageStore.create/update`; DB errors are toasted by the store and the sheet stays open. Editing the active bike re-applies it to the calculators |
| `fillBikeFromCalculator()` | "Copy from Setup": rider/bike weight, e-bike, fork, shock, tyres (+ width, tubeless, insert, wheel size) and a category derived from the two ride styles. The empty state shows a "Copy from Setup" button when Setup has a part picked (`setupHasParts()`) |
| `escHtml(v)` / `prefersReducedMotion()` | Helpers used by the garage UI |

### Bike page setups (formerly the Saved tab)

Concept "The ticket spike" (spec: ui-designer, Dec 2026), now inside the Garage bike page: every setup is the job ticket (`ticketHTML` with `opts.saved`), in one ticket book (`.sv-book`, `.jc-perf` tear lines between tickets). `#saved-seg` (WAI-ARIA tabs, ←/→/Home/End) switches `#saved-suspension-panel` / `#saved-tyres-panel`; each ticket has the ⋯ menu (`#saved-menu`, parked under `#garage-bike`), inline rename, Full specs | Load in Setup, loaded state. Under the book: the slot line ("2 slots free · Set one up", the 5 + 5 caps are per account) or the full sentence. The old ids (`saved-list`, `savedsub-*`, `saved-count-*`) are kept.

**Every setup lives on a bike** (owner, Dec 2026). The save prompt (`#save-name-row` / `#tyre-save-name-row`) has a Bike `<select>` (`fillSaveBikeSelect`: the calc's bike, else the active bike, else the first; plus "New bike…"); `confirmSave` / `confirmTyreSave` take `pickedSaveBike(kind)`. With no bike yet (`saveNeedsBike` → `startBikeFirstSave(kind)`): Save switches to the Garage and opens the new-bike sheet filled from Setup (`fillBikeFromCalculator`) with a **Your setup › Setup name** group (`#be-setup-grp`, `firstSaveKind`), title "Add your bike", button "Save bike & setup"; `submitBikeEditor` creates the bike, links the calc to it (without re-applying the bike), saves the setup and opens the bike's page. Edit in Setup keeps the setup's bike. Localhost dev garage (signed out): `devConfirmSave` saves into the in-memory fakes so the whole flow can be tried.

| Function | Description |
|----------|-------------|
| `savedListHTML(kind)` / `renderSavedList(kind)` | Groups + tickets + slot line, or the empty state; `kind` 'suspension' \| 'tyre'. `renderSavedList` parks the ⋯ menu first and keeps keyboard focus on the same `data-focus-key` across the re-render |
| `savedGhostHTML(kind)` / `savedEmptyHTML(kind)` / `savedGuestHTML()` / `savedLoadingHTML(kind)` / `savedErrorHTML(title, sub)` | The blank-book states (Garage empty-state type: `.garage-empty-title`, `.garage-empty-sub`, `.garage-cta`) |
| `renderSavedGuest()` / `showSavedTabs()` / `hasSavedAccount()` | Guest state (hides `#saved-seg`); tabs back for an account; `currentUser` or the localhost dev garage |
| `isSaveLoaded(kind, id)` | Suspension: `loadedSaveId` or `editingId`; tyres: `loadedTyreSaveId`. Drives the loaded ticket on both tabs |
| `openSetupFromSaved(kind)` | Slot line, empty CTA and the loaded stub: Setup on the matching sub-tab + `focusSetupHeading()`, no reload |
| `updateSavedCounts()` | The open bike's counts per tab ("2", sr ", 2 saved"); called from `updateSavedNavBadge()`, which (the nav badge is gone) also re-renders the garage list when it shows |
| `toggleSavedMenu(btn)` / `openSavedMenu(btn, focus)` / `closeSavedMenu({ restoreFocus })` / `parkSavedMenu()` / `onSavedMenuKey(e)` / `savedMenuAction(act)` | ⋯ menu, menu-button pattern, one static shell `#saved-menu` (`role="menu"`, `data-save-id` / `data-save-kind`, `aria-labelledby` = the trigger) moved after the trigger on open and back under `#tab-saved` on close. Items: **Unload** (only while loaded, not while editing), **Rename**, **Edit in Setup** (suspension only; tyres have no edit mode), separator, **Delete**. Keys: trigger Enter/Space/↓ open on the first item, ↑ on the last; in the menu ↑/↓ wrap, Home/End, Esc closes onto the trigger, Tab closes and moves on. Outside pointerdown closes. Opens below; `.is-up` flips it above the ticket when it would run under the nav. Enter inside `#tab-saved` never reaches the global Enter listeners |
| `startRename(kind, id)` / `submitRename(e)` / `cancelRename()` / `validateRename(form)` | Inline rename (`renaming = { kind, id }`; the ticket renders `form.sv-rename`: input "Setup name" maxlength 60, SAVE, ✕). Empty → "Give this setup a name.", over 60 → "Shorten the name to 60 characters." (`aria-invalid` + `aria-describedby` → `.sv-rename-err[role=alert]`, clears while typing); unchanged → closes quietly; Esc cancels. Saves `update({ name })` on `saves` / `tyre_saves` (suspension doesn't send `updated_at`; the tyre trigger bumps it, mirrored in the cache), dev fakes in memory. Then `syncSavedBanners()`, `refreshSavedTickets()`, focus on the ⋯, toast "Renamed to “name”." Failure: `friendlyDbError(err, "Couldn't rename the setup")` |

Ride history (`openHistoryModal`, `.hist-open-btn`) is out of scope: the code stays, nothing on Saved opens it.

### Searchable dropdowns

`makeSearchablePanel(panel, label)` turns any `.cs-panel` into a type-to-filter list: options move into a `role="listbox"` under a sticky `.cs-search` combobox. Matching is case- and accent-insensitive (`foldText`, so "ohlins" finds Öhlins); every typed word must appear in "brand group + model + series", across all brand groups ("fox 38", "coil", "zeb"). Groups with no hits hide; zero hits shows `.cs-empty` ("No matches…"). Keys: ↑/↓ move `.cs-active` (`aria-activedescendant`), Enter picks (and never reaches the global Enter-to-calculate listener), Esc clears the query and then closes the panel with focus back on the trigger. Call `csPanelOpened(wrap)` right after adding `.open` (`toggleDropdown`, `toggleTyreDropdown`, `toggleBikePicker` do). **Touch:** `csPanelOpened` focuses the search only after a mouse or keyboard open (`csLastInput`, set by capture-phase `pointerdown` / `keydown`); after a touch tap focus stays on the trigger, so no soft keyboard pops up until the rider taps the search field. That tap (`click`, not `focus`, so the page never moves under the finger) runs `keepCsPanelInView`: scrolls the trigger to the top of the visual viewport (temporary bottom padding `csRoom` lets a short page scroll; released by `syncPickerExpanded` when the picker closes) and caps the panel's `max-height` to the space above the keyboard / bottom nav, refitting on `visualViewport` resize. Used on Setup's fork, shock and tyre-model panels and the bike editor's fork / shock / tyre pickers; width lists stay plain. `selectOption` now shows names through `suspensionName()` (no more "Fox Fox 38")

**`BikeProfile`** (JSDoc typedef in the Garage section):
```js
{
  id, name /* 1–60 */, brand, model /* ≤60 or null */, year /* 1990–2100 or null */,
  category: 'xc'|'trail'|'all_mountain'|'enduro'|'dh', isEbike,
  bikeWeightKg /* 5–60, 2 dp */, riderWeightKg /* 20–200, 2 dp */,   // kg only
  suspension: { fork: {brand, model}|null, shock: {brand, model}|null }, // brand key + display name
  tyres: { wheelConfig: '27.5'|'29'|'mullet',   // 26" removed Dec 2026
           front: {brand, model, widthIn, tubeless, insert}|null, rear: {…}|null },
  schemaVersion, createdAt, updatedAt,
  unresolved?  // runtime only: ['fork'|'shock'|'front'|'rear'] whose model can't be found
}
```
Category maps (next to `RS_LABELS`): `BIKE_CATEGORY_TO_RIDE_STYLE` (xc/trail→xc_trail, all_mountain, enduro/dh→enduro_dh) and `BIKE_CATEGORY_TO_TYRE_STYLE` (all_mountain→trail, others 1:1).

**`TyreSave`** (`cachedTyreSaves` entry): `{ id, name, weightKg, bikeId, wheelSize, terrain, rideStyle, front, rear, createdAt, updatedAt }`, where each wheel is `{ brand, model /* name string */, widthIn, tubeless, insert, psi }`. Everything from `wheelSize` on lives in the row's `data` jsonb. `loadTyreSaveIntoForm` also accepts the old shape (model object, `width`).

---

## Global State

| Variable | Line | Type | Description |
|----------|------|------|-------------|
| `pendingCalc` | ~5303 | object \| null | Set live by `renderSetupSheet()` (null while invalid) — `{ weightKg, bikeWeightKg, isEBike, bikeId, rideStyle, fork?: {brand, model, psi, damping}, shock?: {...} }` |
| `pendingTyreCalc` | | object \| null | Set live by `renderTyreSheet()` — a `TyreSave` minus id/name/timestamps, with `bikeId` |
| `currentUser` | ~5304 | object \| null | Supabase user object; set in `onAuthStateChange` |
| `cachedSaves` | ~5518 | array | `SuspensionSave[]` fetched from DB (each has `bikeId`) |
| `cachedTyreSaves` | ~6238 | array | `TyreSave[]` fetched from DB |
| `cachedBikes` / `activeBikeId` | ~6236 | array / string \| null | Garage bikes; active bike id (persisted in `rr_active_bike`, cleared on sign-out or when that bike is deleted) |
| `garageLoading` / `garageSeenIds` / `garageAnim` / `rideSwitchTimer` | Garage UI | bool / Set / object / timer | Garage UI state: loading placeholder, cards already animated in, one-shot `{ drop, lift }` ids for the signature animation, pending hop to Setup |
| `beDraft` | Garage UI | object \| null | Bike editor picker state while the sheet is open |
| `currentRideStyle` | ~3179 | string | `'xc_trail'` \| `'all_mountain'` \| `'enduro_dh'` |
| `setupSubTab` / `heroReady` | Setup hero | string / boolean | Visible Setup sub-tab (`'suspension'` \| `'tyres'`; the global Enter key calculates that one); `updateHeroArt()` waits for `heroReady` |
| `fixitRendered` | ~4035 | boolean | Guard — `renderFixitTab()` runs only once (the Garage tab deliberately has no such guard) |
| `openSymptomId` | ~4072 | string \| null | Currently expanded Fix It accordion card ID |
| `loadedSaveId` | ~3371 | string \| null | Suspension save ID currently loaded into the calculator |
| `editingId` | ~3781 | string \| null | Save ID currently being edited |
| `loadedTyreSaveId` | | string \| null | Tyre save ID currently loaded into the Tyres calculator |
| `savedSubTab` / `renaming` | Saved tab | string / object \| null | Visible Saved sub-tab (`'suspension'` \| `'tyres'`); `{ kind, id }` while a ticket shows the inline rename field |

---

## Patterns

### Modal Pattern (established Phase 5)
```
Static HTML shell with a single ID (#sag-modal-backdrop)
  ↓
Trigger button has data-* attrs (sag-min, sag-max, sag-mm, sag-travel-max)
  ↓
openX(btn) reads btn.dataset.*, populates modal innerHTML, stores on backdrop.dataset, adds .open class
  ↓
closeX() removes .open, resets inputs
```
Follow this pattern for any new modals — do not create per-card modal instances.

### Lazy Tab Render
```js
let tabRendered = false;
function renderTab() {
  if (tabRendered) return;
  tabRendered = true;
  // ... build DOM
}
```
Used by `renderFixitTab()`. Apply to any new tab with non-trivial DOM.

### Ride Style Delta Calculation
```js
const base = getClicksForWeight(adjuster.starting_clicks, weightKg);
const delta = d.ride_style_adjust?.[currentRideStyle]?.[key] || 0;
const result = applyStyleDelta(base, adjuster.total_clicks, delta);
// Positive delta = more damping; negative = less
```

### PSI Formula Override
```js
if (model.formula_psi === 'weight_lbs') return Math.round(weightKg * 2.2046);
// Otherwise: interpolatePSI(model.pressure_chart, weightKg)
```
Always check for `formula_psi` before using pressure_chart.

---

## Supabase

- Client init: ~line 2626 — `supabase.createClient(SUPABASE_URL, SUPABASE_ANON_KEY)`
- Auth listener: `supabaseClient.auth.onAuthStateChange(...)` — sets `currentUser`, calls `applyAuthState()`
- **Accounts only:** saved setups, saved tyres and the garage are for registered users. Guests (and anyone signed out) can't save; they get `showGuestSavePrompt()`. There is no local garage and no guest→account migration.
- **Migration:** `supabase/migrations/2026-11-24_my_garage.sql` creates `bikes` and `tyre_saves`, adds `saves.bike_id`, the cap triggers and RLS. Run it in the Supabase SQL editor before deploying code that uses the garage. It is idempotent and PG 13+ safe.
- **Caps (per user, 5 each):** `MAX_BIKES`, `MAX_SAVES`, `MAX_TYRE_SAVES`. Enforced by `before insert` triggers (`enforce_user_row_cap`, advisory-locked) that raise `garage_full` / `saves_full` / `tyre_saves_full`; the client pre-checks and opens the replace sheet.

`saves`:
```js
{
  id:               uuid (PK),
  user_id:          uuid (FK → auth.users),
  bike_id:          uuid | null,  // (bike_id, user_id) → bikes(id, user_id) ON DELETE CASCADE
  name:             string,
  weight_kg:        number,
  ride_style:       string,
  fork_brand:       string | null,
  fork_model:       string | null,
  shock_brand:      string | null,
  shock_model:      string | null,
  damping_snapshot: jsonb,  // { fork: {psi, damping}, shock: {psi, damping} }
  history:          jsonb,  // ride log: [{ id, date, psi, feel, component }]
  created_at:       timestamp,
  updated_at:       timestamp,
}
```

`bikes` (RLS: own rows only, `(select auth.uid()) = user_id`):
```js
{
  id: uuid (PK), user_id: uuid (default auth.uid(), FK → auth.users ON DELETE CASCADE),
  name: text (1–60), brand: text|null (≤60), model: text|null (≤60), year: smallint|null (1990–2100),
  category: 'xc'|'trail'|'all_mountain'|'enduro'|'dh', is_ebike: bool,
  bike_weight_kg: numeric(5,2)|null (5–60), rider_weight_kg: numeric(5,2)|null (20–200),
  suspension: jsonb object, tyres: jsonb object, schema_version: smallint,
  created_at, updated_at,  // updated_at set by touch_updated_at trigger
  unique (id, user_id)     // target of the composite FKs
}
```

`tyre_saves` (RLS as bikes; replaced localStorage `tyre_saves`):
```js
{
  id: uuid (PK), user_id: uuid (as bikes), bike_id: uuid|null (composite FK, ON DELETE CASCADE),
  name: text (1–60), weight_kg: numeric(5,2)|null, data: jsonb object,  // see TyreSave
  created_at, updated_at,
}
```

Deleting a bike deletes every save and tyre save linked to it (DB cascade). `confirmSave` writes `bike_id` only when the calc has one, so an edit with no active bike keeps the save's existing link; replacing a slot takes the new calc's link.

---

## Theming ("Trailhead", re-based on the logo)

Palette taken from the logo (`logo-new.png`): near-black charcoal neutrals (a slight warm bias, no green cast), bone/white ink, and the logo's red-orange **`#eb3a18`** (sampled from the logo pixels) as THE accent, for the CTA, active nav marker, active states, the headline slash and the selected-grade underline. Part accents: **gold = fork / front tyre**, **teal = shock / rear tyre**. Grade markers (green circle, blue square, black diamond) are semantic and unchanged. Dark is the default; `body.light-theme` swaps in white/paper surfaces + near-black ink with the same red-orange (text uses the darkened `--ember-ink`). `applyTheme(light)` toggles the class, `toggleTheme()` flips it, the choice is stored in localStorage `suspension_theme`.

**Tokens are declared on `:root, body`, not just `:root`.** A token that refers to another (`--bg: var(--base-1)`) resolves where it's declared, so it's re-declared on `body`, where `body.light-theme`'s palette reaches it. Keep any new alias token in a `:root, body` block.

Palette tokens (dark / light):

| Token | Dark | Light | Use |
|-------|------|-------|-----|
| `--base-0` | `#0a0909` | `#ecebe8` | Nav, deepest layer |
| `--base-1` | `#121110` | `#f8f7f4` | Page + the sheet |
| `--base-2` | `#1c1b1a` | `#edece8` | Boards, cards |
| `--base-3` | `#272524` | `#e0ded9` | Tracks, pressed boards, inset fields |
| `--base-4` | `#312f2d` | `#d6d4ce` | Board hover |
| `--rule`, `--edge` | `#2e2c2a`, `#4d4a47` | `#d9d6d0`, `#a9a59f` | Hairlines; the sheet's crisp top edge |
| `--post`, `--post-hi` | `#3b2c22`, `#5b4535` | `#8a6c52`, `#a8896b` | Timber sign post |
| `--ink`, `--ink-2`, `--ink-3` | `#f4f1ec`, `#cbc7c1`, `#a29e98` | `#141312`, `#393633`, `#5a5652` | Text |
| `--ember` | `#eb3a18` | same | The logo red-orange: fills (CTA, active marks, underlines) |
| `--ember-hi` | `#f4532f` | `#d63212` | Fill hover |
| `--ember-ink` | `#ff5a36` | `#b42a0d` | Red-orange as text (4.5:1 on page, cards and tints) |
| `--on-ember` | `#0b0a0a` | same | Text / icons on ember, gold and teal fills (white on `#eb3a18` is only 4.1:1) |
| `--ember-tint`, `--ember-line` | | | Tinted banners / dashed save strip |
| `--gold` | `#e8b84a` | `#7a5800` | Fork / front tyre |
| `--teal` | `#4fc3b4` | `#0d6b60` | Shock / rear tyre |
| `--ok` | `#6cc28a` | `#1f7a3f` | Success |
| `--plate`, `--plate-ink`, `--plate-rule` | `#f1ede6`, `#141312`, `#cdc7bd` | same | Trail-sign plate (it sits on the photo) |
| `--grade-green`, `--grade-blue` | `#3aa865`, `#4b8ae6` | same | Grade markers |
| `--grade-sel-bg`, `--grade-sel-ink` | plate / plate-ink | ink / base-1 | Selected state of every tab / grade button / unit switch: a plain fill, **no ember underline** (owner, Dec 2026). The hero's Suspension \| Tyres tab uses `--plate` / `--plate-ink` (it sits on the photo). Name plates (Garage "Riding" tag, Saved loaded name) keep their ember underline |
| `--hero-ink`, `--hero-ink-2`, `--hero-ember` (`#ff6a47`), `--hero-base`, `--hero-panel`, `--hero-panel-hi`, `--glass-line`, `--glass-track`, `--scrim-a/b/c`, `--danger-hero` | | | Anything on the photo: **dark in both themes** |
| `--hero-h` (262px), `--hero-fade`, `--hero-fade-from`, `--trailhead-bottom` | | | Photo band; it fades into the page colour; light starts the fade later and lifts the headline above it (4.5:1 measured on the worst pixel) |
| `--font-display`, `--font-ui` | | | Big Shoulders Display / Instrument Sans with fallback stacks |
| `--ok-tint/-line`, `--danger-bg/-line`, `--focus` (= ember-ink), `--nav-bg`, `--switch-*` | | | Tints, focus ring, nav, toggle switch |

Older semantic tokens are remapped onto the palette, so screens that haven't been restyled pick it up: `--bg` (base-1), `--surface` (base-2), `--surface2` (base-3), `--surface3`, `--border`, `--border-strong`, `--text`, `--text-secondary`, `--text-muted`, `--text-faint`, `--orange` (= ember), `--orange-dk`, `--orange-text` (= ember-ink), `--accent` / `--shock-accent` (= teal), `--fork-accent` (= gold), `--tyre-front` (gold), `--tyre-rear` (teal), `--on-accent` (= on-ember), `--danger`, `--scrim`, `--shadow-pop`, plus the chip / damping / input tokens. `--radius` 6 / `--radius-sm` 4 / `--radius-xs` 3.

**Type voice:** Big Shoulders (uppercase) only for the ride-style headline, the trail-sign plate, PSI / click numbers, the Save setup bars, hang tags and the page title. Every other label and button is Instrument Sans 600, sentence case, no letter-spacing, nothing under 12px (the "Type voice + one shape language" block at the very end of `<style>` sets this for all screens; add new label classes to its selector lists). Write label copy in sentence case ("Rear shock", "Low-speed rebound"). No glass / backdrop blur (panels on the photo are solid `--hero-panel`), no text glow, no coloured side stripes, no boxes inside cards: spec lines use dotted leaders (`.result-card .chip`, `.gb-row`). Corners: `--radius` 6 / `--radius-sm` 4 / `--radius-xs` 3, bottom sheets 10px at the top. Desktop is a plain 430px column with hairline sides, not a phone mockup.

Fonts are self-hosted (`/fonts`, `@font-face` at the top of `<style>`, `font-display: swap`, OFL noted there): Big Shoulders Display 700–900 for headings, labels and big numbers; Instrument Sans 400–700 for UI and body (`font-variant-numeric: tabular-nums` on body). Only the display font is preloaded. No Google Fonts link.

**Logo:** `.th-logo` = `<img class="th-logo-mark">` (`/assets/brand/logo-mark.webp`, 36px tall, `alt="RideSetup"`) + `<img class="th-logo-word">` (`logo-wordmark.webp`, 14px tall, `alt=""`); smaller under 390 / 375px. On light surfaces use the `-light` files.

**Reusable Trailhead components** (CSS block "Trailhead (Phase 1)" at the end of `<style>`): `.th-logo`, `.th-plate` + `.th-grade` (`<use href="#g-green|g-blue|g-black|g-dblack">`, `.th-grade-2` for the double diamond), `.th-headline` (+ `.is-long`, `.th-slash`), `.th-glass` (solid panel on the photo), `.th-seg` / `.th-seg-btn` (segmented tabs on a solid panel; active = `--hero-panel-hi` + ember underline). Form + sheet components are in the "Job card" block (see Setup screen above): `.th-group`/`.th-group-h`, `.th-field-k`, `.th-panel`, `.th-line-wrap`/`.th-line`/`.th-line-k`/`.th-lead`/`.th-chev`, `.th-weights`/`.th-cells`/`.th-wfield`, `.th-grades` + `.th-grade-btn`, `.th-actions`/`.th-status`/`.th-primary`/`.th-reset`, `.jc` (`.jc-head`, `.jc-unit`, `.jc-perf`, `.jc-part`, `.jc-line`, `.jc-code`, `.jc-dir`, `.jc-more`, `.jc-roast`). Sheet parts take their accent from `--part` (`#fork-result` / `#tyre-front-result` gold, `#shock-result` / `#tyre-rear-result` teal). The old `.result-card` / `.rc-*` CSS is no longer used by any screen (the garage Full specs sheet now uses `.jc-part`); safe to remove in a cleanup pass. The onboarding walkthrough (steps 1–3) uses the same job-card components as Setup, animated by `runOnbAnim1–3`; step 3 ("Save it to your bike") shows the save prompt with its Bike line, then the real Garage ticket (`suspTicketHTML`, inert, no stub) under a "My enduro" heading; step 1 and that ticket compute their numbers with `buildPartSheetHTML(…, { compact: true, rideStyle })` / `partPsi`, step 2's tyre pressures are illustrative. The toast sits at the top of the screen on a solid surface.

Never hardcode hex values in new CSS rules — always use a `var(--*)` token.

---

## Brands Covered

| Brand | Key | Forks | Shocks |
|-------|-----|-------|--------|
| RockShox | `rockshox` | SID, Judy, 30, 32, 35, Pike, Lyrik, Zeb, Boxxer | Deluxe, Super Deluxe, Vivid, Vivid Coil, Monarch |
| Fox | `fox` | 32, 34, 36, 38, 40 | Float DPS, Float X, Float X2, DHX, DHX Air |
| DVO | `dvo` | Diamond, Jade | Topaz, Jade (coil) |
| Öhlins | `ohlins` | RXF 34, RXF 36 | TTX Air, TTX Coil |
| Manitou | `manitou` | Mattoc, Mezzer | Mara, Mara Pro |

---

## Conventions

- **Single file** — all changes go in `index.html`. No new files for app logic.
- **No external dependencies** — no npm, no build step, no CDN additions without discussion.
- **CSS variables** — never hardcode hex or rgb in new rules; always use `var(--)` tokens.
- **New tabs** — add `#tab-{name}` panel before `</div><!-- end .container -->`, add `#nav-{name}` button inside `<nav class="bottom-nav">`.
- **New modals** — follow the static shell + `data-*` pattern from `#sag-modal-backdrop` (Phase 5 modal pattern). `#bike-modal-backdrop` is the reference for an accessible one (inert background, focus trap, Escape, focus return).
- **Icons** — inline SVG sprite, no icon font or icon CDN. The `<svg style="display:none">` sprite sits right after `<body>`: Lucide UI icons (ISC, credited in a comment) plus custom MTB hardware `i-fork`, `i-shock`, `i-tyre`, `i-wheel-size`. The trail grade markers `g-green`, `g-blue`, `g-black`, `g-dblack` are filled shapes (not icons) in the same sprite; black uses `currentColor` so it reads on dark and light plates. Every `<symbol id="i-{name}">` is 24×24 with `fill="none" stroke="currentColor" stroke-width="1.75"`, round caps/joins.
  - In JS template strings use the helper: `icon(name, size = 4, extraClass = '')` → `<svg class="ic ic-{size}" aria-hidden="true"><use href="#i-{name}"/></svg>`. In static HTML write that markup directly.
  - Sizes: `.ic-5` 20px (cards, nav, titles), `.ic-4` 16px (buttons, badges, inline text), `.ic-3` 12px (chip labels, mod pills, tiny badges). Bigger one-offs size `.ic` from the parent (e.g. `.rc-icon .ic` 22px).
  - Colour comes from `currentColor`, so set `color:` (a `var(--*)` token) on the icon or its parent. Never recolour with `filter`. `.ic-faint` / `.ic-danger` are colour helpers; `.ic-fill` (or `--ic-fill: currentColor`) fills the symbols that support a solid state (`bookmark`, `pin`, `circle`).
  - To change an icon at runtime, swap the `<use href>` (see `applyTheme()` and `showToast()`) or toggle a class on the `<svg>`. Icon-only buttons need an `aria-label`.
  - Adding an icon: copy the path data of a real Lucide icon into a new `<symbol>` with the same attributes. Never invent paths for a Lucide name.
- **PSI/clicks are numbers** — never store or compare as strings.
- **Tyre saves** — Supabase `tyre_saves` table, cached in `cachedTyreSaves`. The old localStorage `tyre_saves` key is only read once, by `importLocalTyreSaves()`.
- **Model references** — store brand key + display name (`{brand, model}`), never the model object. Resolve with `findModel` / `findTyreModel`; when a model is renamed, add the old name to `MODEL_ALIASES`.
- **Weights** — kg only, rounded to 2 dp when stored. No unit toggle.
- **`formula_psi` takes precedence** — always check before reading `pressure_chart`.

---

## Common Gotchas

1. **`formula_psi` silently overrides `pressure_chart`** — some RockShox models use `weight_lbs` formula. `computePSI()` handles this but if you're reading the chart directly you'll get wrong numbers.

2. **Sag mm only available for forks** — shocks don't have `travel_mm` or `stroke_mm` in the data (would need per-bike leverage ratio). `sagMmStr` is null for shocks; the PSI corrector uses `%` input for shocks, `mm` for forks.

3. **Single file means grep is essential** — with ~4700 lines, always use grep to find a function or element before editing. Line numbers shift with every change.

4. **`fixitRendered` guard prevents stale data after calc** — if contextual numbers are added to the Fix It tab in future (Phase 6-02), this guard will need to be reset when `pendingCalc` changes, or the render logic restructured.

5. **Caps are enforced in the DB and pre-checked in JS** — 5 bikes, 5 saves and 5 tyre saves per user. The client check (`MAX_*`) opens the replace sheet; the `before insert` triggers raise `garage_full` / `saves_full` / `tyre_saves_full`, which `friendlyDbError()` turns into toasts. Change both together. Until the migration has run, signed-in saving of tyres and anything garage-related fails (guests and the calculators are unaffected).

6. **`damping_snapshot` is stored as JSONB** — when reading saves back, `damping_snapshot` is already parsed as an object by Supabase client; no JSON.parse needed.

7. **vercel.json rewrites all routes to index.html** — any new URL paths (e.g. for SEO pages in Phase 11) must either be added as explicit Vercel routes or handled differently to avoid the catch-all rewrite.

9. **Every setup is saved onto a bike.** The save prompt's Bike picker defaults to the calc's bike (the active bike: set by Setup's "Riding" picker, a bike page's NEW SETUP or "Load in Setup" on a linked setup), and the first save with no bike creates one. Old setups with no bike stay on the Garage's "Without a bike" card.

8. **"Delete account" doesn't delete the auth user** — the browser client can't remove the `auth.users` row (needs the service role), so `handleDeleteAccount()` deletes the user's `saves`, `tyre_saves` and `bikes` rows explicitly and signs out. The `auth.users` cascade never fires from the app. A real account deletion needs an Edge Function or a `security definer` RPC.
