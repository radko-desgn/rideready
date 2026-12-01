# RideReady — Codebase Guide

> For Claude Code sessions. Everything needed to work on RideReady without re-deriving context.

## What This Is

RideReady is a mobile-first MTB suspension calculator — riders enter their weight, fork/shock model, and riding style to get recommended PSI and damping settings. All app logic lives in a single `index.html` file: CSS in `<style>`, HTML in `<body>`, JavaScript in `<script>`. No build tools, no npm, no modules.

---

## File Structure

```
index.html              — entire app (CSS + HTML + JS, ~8500 lines)
CLAUDE.md               — this file
FEATURES.md             — human-readable feature summary (regenerate with /features)
vercel.json             — Vercel SPA rewrite (all routes → index.html)
mtb_suspension_data.json — reference copy of suspensionData (not used by app)
bike-parts.png          — old Figma sprite for bike part icons (no longer used; icons are an inline SVG sprite)
bike-parts-transparent.png — alternate sprite (no longer used)
logo.png                — app logo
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
  component: 'Fork & Shock',     // 'Fork' | 'Rear Shock' | 'Fork & Shock'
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
| `calculate()` | ~3082 | Main entry point — reads form, calls `buildResultHTML()`, sets `pendingCalc` |
| `buildResultHTML(brand, model, weightKg, type)` | ~2841 | Builds full result card HTML including sag chip + ? button |
| `computePSI(model, weightKg)` | ~3133 | Returns PSI number — uses `formula_psi` if present, else `interpolatePSI()` |
| `interpolatePSI(chart, weightKg)` | ~2826 | Linear interpolation within matching pressure_chart weight range |
| `buildDampingHTML(model, weightKg, type)` | ~3203 | Builds damping section HTML with all click adjusters |
| `getClicksForWeight(startingClicks, weightKg)` | ~3189 | Finds base clicks for a given weight from ClickAdjuster |
| `applyStyleDelta(clicks, total, delta)` | ~3198 | Applies ride style delta to base clicks, clamped to 0–total |
| `computeDampingSnapshot(model, weightKg, { rideStyle, isEBike })` | ~3140 | Returns compact `{ damper, rebound, lsc, hsc, rideStyle, ... }` for saving. Defaults to `currentRideStyle`; `isEBike` adds the same +1 rebound the result card shows (before this, e-bike saves stored one click less than the card displayed) |
| `sagMmText(model)` | | Fork sag in mm at max travel (`"38–51mm"`) or null; shared by `buildResultHTML` and the garage specs sheet |

### Tab System

| Function | Line | Description |
|----------|------|-------------|
| `switchTab(tab)` | ~4025 | Activates `#tab-{tab}` + `#nav-{tab}` (sets `aria-current`); calls `renderSaves()`, `renderFixitTab()` or `renderGarage()` as needed; cancels a pending "Ride this bike" hop |
| `renderFixitTab()` | ~4036 | Lazy render — populates `#fixit-inner` from `SYMPTOM_FIXES`; runs once (`fixitRendered` guard) |
| `toggleSymptom(id)` | ~4073 | One-open accordion for Fix It cards; closes previous via `openSymptomId` |

**Tabs:** `setup` | `garage` | `saved` | `fixit` | `settings` (nav order; 5 items, labels 0.62rem so "Settings" fits down to 320px). Nav icons: Setup `gauge`, Garage `bike`, Saved `bookmark`, Feel `lightbulb`, Settings `settings`
Each tab: `#tab-{name}` panel + `#nav-{name}` button. `.tab-panel.active` and `.nav-btn.active` toggled by `switchTab()`.

**Setup sub-tabs:** `switchSetupSubTab('suspension' | 'tyres')`
**Saved sub-tabs:** `switchSavedSubTab('suspension' | 'tyres')`

### Sag Modal

| Function | Line | Description |
|----------|------|-------------|
| `openSagVerify(btn)` | ~2967 | Reads `data-sag-*` attrs from trigger button, populates modal, opens it |
| `closeSagVerify()` | ~2988 | Removes `.open`, resets corrector input/result |
| `calcSagCorrection()` | ~2996 | Live PSI correction: `deviation = measuredPct - targetMid`; `correction = round(deviation)` |

Trigger button `data-*` attrs: `sag-min`, `sag-max`, `sag-mm` (forks only), `sag-travel-max` (forks only).
Modal backdrop ID: `#sag-modal-backdrop`. Content target: `#sag-modal-body`.

### Bike editor and specs modals (My Garage)

Static shell `#bike-modal-backdrop` > `#bike-sheet` (bottom sheet, `role="dialog"`), same pattern as the sag modal: `openBikeEditor(btn)` reads `btn.dataset.bikeId` (none = new bike), fills the form and stores the id on `backdrop.dataset.bikeId`; `closeBikeEditor()` removes `.open` and resets errors. While open: `#app-content` is `inert`, Tab is trapped, Escape closes an open picker first and then the sheet, and focus returns to the trigger (looked up by its `data-focus-key`, since cards re-render). Pickers reuse the Setup dropdown component (`.selector-box` / `.cs-wrap` / `.cs-panel` / `.cs-option`) and data, with `<button>` options for keyboard use. Category and wheel size are real radio groups (`.be-seg`). `visualViewport` pins the sheet above the iOS soft keyboard.

`#specs-modal-backdrop` (View specs) uses the same sheet classes and the same Escape / focus-trap handler, which acts on whichever `.bike-modal-backdrop.open` is showing.

### Saves

| Function | Line | Description |
|----------|------|-------------|
| `renderSaves({ refresh = true })` | ~5850 | Async — fetches `saves` from Supabase into `cachedSaves` (skip with `refresh: false`, e.g. to redraw bike labels), renders suspension save cards. Localhost + signed out: `devSuspensionSaves()` in-memory fakes, no Supabase call |
| `renderTyreSaves({ refresh = true })` | ~8278 | Async — fetches `tyre_saves` into `cachedTyreSaves` (skip with `refresh: false`), renders tyre save cards. Localhost + signed out: `devTyreSaves()` fakes, no Supabase call |
| `importLocalTyreSaves()` | ~8054 | One-time move of old localStorage `tyre_saves` into the account (up to the cap); then removes the key and sets `rr_tyre_saves_imported_v1` |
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

Concept: the workshop wall. Bikes you're not riding hang on wall hooks; the active bike is down on the floor, sagged into its travel. Names sit on hang tags; specs are a shop build sheet with dotted leaders. Signature motion: "Ride this bike" lifts the bike off its hooks, drops it to the floor and lets the frame sag (compress, rebound, settle) via `gbDrop` / `gbSag`; the previous bike swings back up (`gbLift`). Cards arrive from the wall (`gbEnter`) and leave back up to it (`gbLeave`). Transform/opacity only; `prefers-reduced-motion` shows end states and switches tabs at once.

| Function | Description |
|----------|-------------|
| `renderGarage()` | Rebuilds `#garage-inner`: guest pitch (signed out / guest), placeholder while `garageLoading`, first-bike empty state, or bike cards + "Hang another bike" slot. `n/5` count; at 5 the Add button is `aria-disabled` with a visible reason. Re-runs on every change (no run-once guard); cards only animate in the first time they're shown (`garageSeenIds`) |
| `garageCardHTML(bike, i, enter)` | One card: stage art with wall hooks, hang tag, brand/model/year, category / e-bike / "n setups" chips, build sheet (weights, fork, shock, wheels, tyres), unresolved-part warning, Ride / Edit / Delete, then the setups drawer |
| `garageSetupsHTML(bike)` / `toggleBikeSetups(id)` | "Setups on this bike" accordion at the foot of each card (`aria-expanded` / `aria-controls`; open state kept in `garageOpenSetups` across re-renders). Lists every save with that `bikeId` from `cachedSaves` / `cachedTyreSaves` as a job ticket (`suspTicketHTML` / `tyreTicketHTML`): fork / shock PSI + `dampSummary()` (`LSR 9 · HSR 4 · LSC 8 · HSC 3`), or front / rear PSI + TL / Insert marks. Empty state when none. Tickets slide in / out (transform + opacity); instant with reduced motion |
| `loadGarageSave(btn)` / `loadGarageSaveById(kind, saveId, bikeId)` | "Load into calculator": `setActiveBike(bikeId)` first (bike weight, e-bike, parts), then the existing `loadSaveNoEdit` / `loadTyreSaveById` (switch to Setup › Suspension / Tyres and calculate), toast |
| `openSaveSpecs(btn)` / `closeSaveSpecs()` / `loadSaveFromSpecs()` | "View specs" sheet, static shell `#specs-modal-backdrop` (`data-save-id`, `data-save-kind`, `data-bike-id`). Suspension: `suspensionSpecsHTML` = saved PSI, sag target (`sagMmText`), PSI range, max PSI per part, then the Saved tab's own `buildSavedPreviewHTML` damping blocks (clicks, `n / total`, direction wording). Tyres: `tyreSpecsHTML` = wheels, terrain, riding style, rider weight, and per wheel PSI, tyre, width, tubeless, insert |
| `bikeArtSVG({ category, isEbike, shock, hooks, crop, cls })` / `bikeArtFor(bike, opts)` | Inline-SVG line drawing built from per-category geometry (`BIKE_GEO`, mm at 1:10). `shock`: `null` (hardtail) \| `'air'` \| `'coil'` (coil = model without `pressure_chart`). E-bikes get a battery and motor. `stroke="currentColor"`, non-scaling strokes; fork lowers / shock use the fork / shock accent tokens. `.on-floor` / `.is-active` = sagged on the floor; default = hanging |
| `rideBike(id)` | `setActiveBike` (fills both calculators) → drop animation → `switchTab('setup')` after 820 ms (immediately with reduced motion; any tab tap cancels it) |
| `deleteGarageBike(id)` | `garageStore.remove` (confirm with linked-save count, cascade) → leave animation → re-render |
| `renderRidingBar({ settle })` / `toggleRidingMenu()` / `chooseRidingBike(id \| '')` | "Riding: …" control at the top of `#tab-setup` (both sub-tabs), only for signed-in riders with bikes. Menu lists bikes plus "No bike", which clears the active bike and restores pinned weights (`restorePinnedWeights()`) |
| `openBikeEditor(btn)` / `closeBikeEditor()` / `submitBikeEditor()` | See "Bike editor modal". Submit runs `validateBike` (inline errors, focus first invalid, live re-validation afterwards), then `garageStore.create/update`; DB errors are toasted by the store and the sheet stays open. Editing the active bike re-applies it to the calculators |
| `fillBikeFromCalculator()` | Copies rider/bike weight, e-bike, fork, shock, tyres (+ width, tubeless, insert, wheel size) and a category derived from the two ride styles from Setup into the editor |
| `bikeLabelHTML(bikeId)` | Mini hang tag with the bike's name on Saved suspension and tyre cards (nothing when unlinked) |
| `escHtml(v)` / `prefersReducedMotion()` | Helpers used by the garage UI |

### Searchable dropdowns

`makeSearchablePanel(panel, label)` turns any `.cs-panel` into a type-to-filter list: options move into a `role="listbox"` under a sticky `.cs-search` combobox. Matching is case- and accent-insensitive (`foldText`, so "ohlins" finds Öhlins); every typed word must appear in "brand group + model + series", across all brand groups ("fox 38", "coil", "zeb"). Groups with no hits hide; zero hits shows `.cs-empty` ("No matches…"). Keys: ↑/↓ move `.cs-active` (`aria-activedescendant`), Enter picks (and never reaches the global Enter-to-calculate listener), Esc clears the query and then closes the panel with focus back on the trigger. Call `csPanelOpened(wrap)` right after adding `.open` (`toggleDropdown`, `toggleTyreDropdown`, `toggleBikePicker` do). Used on Setup's fork, shock and tyre-model panels and the bike editor's fork / shock / tyre pickers; width lists stay plain. `selectOption` now shows names through `suspensionName()` (no more "Fox Fox 38")

**`BikeProfile`** (JSDoc typedef in the Garage section):
```js
{
  id, name /* 1–60 */, brand, model /* ≤60 or null */, year /* 1990–2100 or null */,
  category: 'xc'|'trail'|'all_mountain'|'enduro'|'dh', isEbike,
  bikeWeightKg /* 5–60, 2 dp */, riderWeightKg /* 20–200, 2 dp */,   // kg only
  suspension: { fork: {brand, model}|null, shock: {brand, model}|null }, // brand key + display name
  tyres: { wheelConfig: '26'|'27.5'|'29'|'mullet',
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
| `pendingCalc` | ~5303 | object \| null | Set after `calculate()` — `{ weightKg, bikeWeightKg, isEBike, bikeId, rideStyle, fork?: {brand, model, psi, damping}, shock?: {...} }` |
| `pendingTyreCalc` | | object \| null | Set after `calculateTyres()` — a `TyreSave` minus id/name/timestamps, with `bikeId` |
| `currentUser` | ~5304 | object \| null | Supabase user object; set in `onAuthStateChange` |
| `cachedSaves` | ~5518 | array | `SuspensionSave[]` fetched from DB (each has `bikeId`) |
| `cachedTyreSaves` | ~6238 | array | `TyreSave[]` fetched from DB |
| `cachedBikes` / `activeBikeId` | ~6236 | array / string \| null | Garage bikes; active bike id (persisted in `rr_active_bike`, cleared on sign-out or when that bike is deleted) |
| `garageLoading` / `garageSeenIds` / `garageAnim` / `rideSwitchTimer` | Garage UI | bool / Set / object / timer | Garage UI state: loading placeholder, cards already animated in, one-shot `{ drop, lift }` ids for the signature animation, pending hop to Setup |
| `beDraft` | Garage UI | object \| null | Bike editor picker state while the sheet is open |
| `currentRideStyle` | ~3179 | string | `'xc_trail'` \| `'all_mountain'` \| `'enduro_dh'` |
| `fixitRendered` | ~4035 | boolean | Guard — `renderFixitTab()` runs only once (the Garage tab deliberately has no such guard) |
| `openSymptomId` | ~4072 | string \| null | Currently expanded Fix It accordion card ID |
| `loadedSaveId` | ~3371 | string \| null | Suspension save ID currently loaded into the calculator |
| `editingId` | ~3781 | string \| null | Save ID currently being edited |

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

## Theming

CSS custom properties (defined in `:root` and overridden in `body.light-theme`):

| Variable | Purpose |
|----------|---------|
| `--text` | Primary text |
| `--text-secondary` | Secondary text |
| `--text-muted` | Muted/label text |
| `--surface` | Card/panel background |
| `--surface2` | Inset surface (inputs, sub-cards) |
| `--border` | Border color |
| `--orange` | Brand accent (active states, highlights) |
| `--accent` | Teal — used for shock-specific UI elements |
| `--shock-accent` | Alias for teal accent on shock cards |
| `--scrim` | Modal backdrop tint (bike editor) |
| `--shadow-pop` | Raised sheet shadow |
| `--danger` | Error red (light theme overrides it to `#c0302a` for 4.5:1 on white) |

Dark mode is the default. The `light-theme` class on `<body>` switches to light mode: `applyTheme(light)` toggles it and `toggleTheme()` (~line 4896) flips it; the choice is stored in localStorage `suspension_theme`.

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
- **Icons** — inline SVG sprite, no icon font or icon CDN. The `<svg style="display:none">` sprite sits right after `<body>`: Lucide UI icons (ISC, credited in a comment) plus custom MTB hardware `i-fork`, `i-shock`, `i-tyre`, `i-wheel-size`. Every `<symbol id="i-{name}">` is 24×24 with `fill="none" stroke="currentColor" stroke-width="1.75"`, round caps/joins.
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

8. **"Delete account" doesn't delete the auth user** — the browser client can't remove the `auth.users` row (needs the service role), so `handleDeleteAccount()` deletes the user's `saves`, `tyre_saves` and `bikes` rows explicitly and signs out. The `auth.users` cascade never fires from the app. A real account deletion needs an Edge Function or a `security definer` RPC.
