# FitTrack360 Design System

## Scope

Document for product and engineering (including Flutter). It describes the FitTrack360 survey visual language so the same look can be rebuilt on another platform without depending on CSS or a web UI framework.

**Includes:** tokens, components, states, survey-style screen layout, motion, and Flutter construction recipes (no CSS APIs).

**Excludes:** survey logic, spreadsheet submission, question copy, full app code, and coupling to Bootstrap.

**Expected outcome:** a Flutter (or other) implementer can match geometry and states without inventing missing metrics or calling CSS-only features such as `box-shadow: inset` or `saturate()` on blur.

Look name: **Liquid Glass dark (white/silver)**.

## Principles

1. **Dark only.** Near-black background; this system has no light theme.
2. **Monochrome accent.** Interaction uses white and silver (`#ffffff` → `#d4d4d8`), not brand green, blue, or purple.
3. **Glass surfaces.** Cards use a semi-transparent fill, thin light border, outer drop shadow, and two separate top-edge light effects (rim + specular streak). Content sits over a fixed, softly vignetted backdrop while the column scrolls.
4. **Readable type.** Primary text is near-white; secondary and muted use mid grays. Never dark text on a light glass wash.
5. **Solid CTA.** The primary button and question-number badge carry the strong contrast (white/silver fill, text `#090a0f`).
6. **One job per block.** Header, notice, question, or options: each surface has one purpose; do not mix stats or promos into the same card.
7. **Touch-first states.** On mobile there is no hover. Use **Pressed** (finger down) and **Selected** (committed choice) as separate states. Do not implement desktop hover unless you also ship a pointer platform.

## Flutter constraints (read before tokens)

Flutter’s `BoxShadow` has **no inset flag**. Never specify “inset shadow” as an implementation step. Translate every web inset into one of:

| Visual intent | Flutter construction |
| --- | --- |
| 1 dp light line on top edge | `Stack` + `Positioned(top: 0, left: 0, right: 0, height: 1)` with a solid or horizontal gradient |
| Soft top rim on a card | Same, or a nested top border strip; optional second 1 dp line with `Colors.white.withValues(alpha: 0.03)` as a full-bleed overlay |
| Selected radio “hole” | Three stacked circles (outer stroke, dark ring, bright core). See OptionTile |
| Soft highlight under selected tile | Outer `BoxShadow` only (blur + spread), not inset |

Backdrop blur: use `ClipRRect` + `BackdropFilter(filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16))`. Do **not** add a saturation `ColorFilter` to mimic CSS `saturate(180%)`. Optional stronger glass: sigma 24. CSS blur radius 28 px is not the same number as Flutter sigma; **16** is the default target, **24** if you want more diffusion.

## Tokens

Units in **dp** (base 16: 1 rem in the web reference ≈ 16 dp). Colors in hex.

### Color

| Token | Hex / value | Use |
| --- | --- | --- |
| `bg.deep` | `#07080c` | Screen base |
| `bg.mid` | `#0d1017` | Mid stop of the vertical backdrop gradient (`#0e1017` acceptable as alias) |
| `text.primary` | `#f8fafc` | Titles and main body |
| `text.secondary` | `#a1a1aa` | Subtitles, hints, secondary labels |
| `text.muted` | `#8a8a93` | Placeholder, metadatos terciarios, micro etiquetas. Antes `#71717a` (~4.1:1 sobre `bg.deep`, no cumplía WCAG AA); `#8a8a93` da ~5.9:1 sobre `bg.deep`, ~5.6:1 sobre `bg.mid` y ≥4.5:1 sobre glass 8.5 % (#221/#226). |
| `text.onAccent` | `#090a0f` | Text on white/silver |
| `accent.white` | `#ffffff` | CTA, badge, strong selection |
| `accent.silver` | `#d4d4d8` | Far end of the accent gradient |
| `zinc.200` | `#e4e4e7` | Idle option label / intro badge |
| `zinc.100` | `#f4f4f5` | Page-title mid stop; neutral banner text |
| `gray.400` | `#9ca3af` | Page-title end stop |
| `control.track` | `#0b0d13` | Dark ring inside selected radio |
| `control.fillIdle` | `rgba(9,10,15,0.65)` | Idle radio/checkbox fill |
| `glass.border` | `rgba(255,255,255,0.12)` | GlassSurface border |
| `glass.borderStrong` | `rgba(255,255,255,0.28)` | Emphasized border |
| `glass.rim` | `rgba(255,255,255,0.24)` | Top-edge rim paint (not a BoxShadow inset) |
| `glass.rimFaint` | `rgba(255,255,255,0.03)` | Optional full-bleed 1 dp rim under specular |
| `warning.fill` | `#f59e0b` at 14% opacity | StatusBanner warning background |
| `warning.border` | `#fbbf24` at 40% opacity | StatusBanner warning border |
| `warning.text` | `#fde68a` | StatusBanner warning text |
| `danger.fill` | `#ef4444` at 16% opacity | StatusBanner danger background |
| `danger.border` | `#f87171` at 45% opacity | StatusBanner danger border |
| `danger.text` | `#fecaca` | StatusBanner danger text |
| `neutral.fill` | white 8 % (`0x14FFFFFF`) | StatusBanner neutral background |
| `neutral.border` | white 20 % (`0x33FFFFFF`) | StatusBanner neutral border |
| `neutral.text` | `zinc.100` (`#f4f4f5`) | StatusBanner neutral text |
| `glass.shadow` | `rgba(0,0,0,0.78)` | Outer drop shadow of GlassSurface and bottom nav bar |
| `scrim` | `bg.deep` at 80 % (`0xCC07080C`) | Barrier under modal sheets and dialogs (GlassDialog, GlassBottomSheet) |
| `glass.surfaceTop/Mid/Bottom` | white 8.6 % / 2.7 % / 5.1 % (`0x16` / `0x07` / `0x0D`) | Diagonal fill gradient of GlassSurface |
| `glass.tileFill` | white 3.5 % | Tile inside a card (OptionTile idle, dashboard tiles) |
| `skeleton.fill` | white 6 % | Loading skeleton blocks, circular icon wells |
| `glass.divider` | white 8 % | Soft tile borders and dividers inside glass |
| `glass.fillSelected` | white 16 % | Selected / pressed chip or tile fill |
| `glass.specular` | white 55 % | Center stop of the specular streak |
| `cta.border` | white 85 % | PrimaryButton border, active control border |
| `cta.shadow` | white 18 % (`0x2EFFFFFF`) | Outer glow of the idle PrimaryButton |
| `control.borderIdle` | white 32 % | Idle radio/checkbox border |
| `input.fill` | `rgba(7,8,12,0.72)` (`0xB807080C`) | TextField background |
| `input.border` / `focused` / `disabled` | white 18 % / 60 % / 10 % | TextField borders |
| `backdrop.glowStrong` / `glowSilver` / `glowSoft` | white 9 % / `#a1a1aa` 8 % / white 5 % (`0x17FFFFFF` / `0x14A1A1AA` / `0x0DFFFFFF`) | The three radial vignettes of `AppBackground` |
| `navBar.fill` | `0xAD0A0C12` | Base fill of the bottom nav bar; diagonal overlay `navBar.glassTop/Mid/Bottom` = white 9.4 % / 3.1 % / 5.5 % |
| `chart.line` | `accent.white` | Main series stroke |
| `chart.grid` | white 8 % | Horizontal guide lines |
| `chart.areaTop` → `chart.areaBottom` | white 20 % → 0 % | Area gradient under the line |

Flutter names: `AppColors.<camelCase>` (`AppColors.inputFill`, `AppColors.glassTileFill`, `AppColors.chartGrid`…).

**Translucent white mapping (fase B of #221).** Replace `Colors.white.withValues(alpha: x)` by the token below. When the alpha differs from the token by ≤ 0.01 the visual change is imperceptible and the token wins.

| Literal alpha | Token | Typical use found |
| --- | --- | --- |
| 0, 0.0 | `glassSpecularFade` (specular ends) / `chartAreaBottom` (charts) | Specular / chart gradient ends |
| 0.02–0.045 | `glassTileFill` | Tile and section fills (`dashboard_*`, `tracker_*`) |
| 0.05–0.06 | `skeletonFill` | Skeleton blocks, icon wells |
| 0.075–0.10 | `glassDivider` (borders) / `glassFillPressedSoft` (pressed fill) | Tile borders, dividers, chart grid |
| 0.10 (input) | `inputBorderDisabled` | TextField disabled border |
| 0.12 | `glassBorder` | Glass border |
| 0.12 (glow) | `navItemGlow` | Halo under the selected bottom-nav destination |
| silver 0.06 | `navItemSelectedBottom` | Lower stop of the selected bottom-nav destination (upper stop `glassFillSelected`) |
| 0.14–0.16 | `glassFillSelected` | Selected chip/tile |
| 0.18–0.20 | `inputBorder` (borders) / `ctaShadow` (PrimaryButton glow) | Input and chip borders, CTA glow |
| 0.24 | `glassRim` | Selected tile border |
| 0.32 | `controlBorderIdle` | Idle checkbox |
| 0.55 | `glassSpecular` | Specular streak |
| 0.6 | `inputBorderFocused` | Focused input border |
| 0.85 | `ctaBorder` | Button border, active control |

**Screen background (fixed to the viewport; content scrolls over it):**

1. Base fill `bg.deep`.
2. Vertical linear gradient: `bg.deep` (0%) → `bg.mid` (50%) → `bg.deep` (100%).
3. Three radial vignettes (approximate CSS positions):
   - Center `(12%, 8%)`, radius ~38% of the short side, white at 9% (`backdropGlowStrong`) → transparent.
   - Center `(88%, 22%)`, radius ~42%, `#a1a1aa` at 8% (`backdropGlowSilver`) → transparent.
   - Center `(50%, 85%)`, radius ~45%, white at 5% (`backdropGlowSoft`) → transparent.

**Glass fill (surface):** diagonal linear gradient, white opacity 8.5% → 2.5% → 5%.

**Glass fill (question):** softer diagonal, white opacity 5.5% → 1.5%.

**Page title glyph gradient:** `#ffffff` (0%) → `#f4f4f5` (45%) → `#9ca3af` (100%), angle ~135°.

### Typography

Family: system sans (SF Pro / Inter / Segoe / Roboto). Body line-height ≈ 1.55.

| Role | Weight | Size (dp) | Color | Notes |
| --- | --- | --- | --- | --- |
| Brand pill | 700 | 12 | `text.primary` | Uppercase, letter-spacing ~0.12 em |
| Page title | 800 | 28–38 | page-title gradient above | Slight negative tracking |
| Intro badge | 700 | 12.5 | `zinc.200` | Uppercase, letter-spacing ~0.04 em |
| Question title | 700 | 17 | `text.primary` | Line-height ~1.4 |
| Question hint | 400 | 14 | `text.secondary` | |
| Option label | 500 | 15.5 | `zinc.200` | Selected: 600, `accent.white` |
| NPS digit | 700–800 | 15 | `zinc.200` / `text.onAccent` when selected | |
| CTA | 800 | 16 | `text.onAccent` | |
| Banner / end title | 500–800 | 15–22 | by state | End title: white → `text.secondary` gradient |

**App roles (`AppTypography`).** Derived from the `fontSize` literals measured in `lib/` (12 ×23, 14 ×20, 13 ×18, 12.5 ×11, 15 ×10, 16 ×8, 11 ×8, 22 ×6, 13.5 ×6, 28 ×5). Use `copyWith` only for color or weight variants, never for size.

| Flutter role | Weight | Size | Color | Use | Absorbs literals |
| --- | --- | --- | --- | --- | --- |
| `pageTitle` | 800 | 32 | `text.primary` | Page title | 26–32 |
| `authTitle` | 800 | 28 | `text.primary` | Login / register / recover title | 28 (auth) |
| `metricValue` | 800 | 28 | `text.primary` | Hero number in a metric card | 28 (dashboard) |
| `headline` | 800 | 22 | `text.primary` | Greeting, profile name, exercise name, EndState | 22, 18 (profile/placeholder) |
| `dialogTitle` | 800 | 20 | `text.primary` | GlassDialog title | 20 (dialog) |
| `emptyStateTitle` | 700 | 17 | `text.primary` | Empty-state title (`RemoteEmptyView`) | 17 |
| `sectionTitle` | 700 | 16 | `text.primary` | Card / section header | 16, 18 (`_sectionTitle` in profile) |
| `cta` | 800 | 16 | `text.onAccent` | Primary button | — |
| `secondaryCta` | 700 | 15.5 | `text.primary` | Glass secondary button | 15.5 |
| `cardTitle` | 700 | 15 | `text.primary` | Item / row title inside a card | 15 |
| `bannerTitle` | 700 | 15 | `zinc.100` (variant overrides) | StatusBanner / OfflineBanner title | 15 (banner) |
| `body` | 400 | 14 | `text.primary` | Paragraphs | 14 (w400), 13.5 |
| `label` | 600 | 14 | `text.secondary` | Field labels, secondary data | 14 (w600) |
| `input` | 400 | 15.5 | `text.primary` | Text typed inside `DsTextField` | 15.5 (input) |
| `fieldError` | 400 | 12.5 | `danger.text` | Error message under a field (`DsTextField`) | 12.5 (field error) |
| `caption` | 500 | 13 | `text.secondary` | Helper notes, separators | 13, 12.5 |
| `bannerBody` | 400 | 13 | `zinc.100` (variant overrides) | Banner message | 13 (banner) |
| `badgeGlyph` | 800 | 13 | `accent.white` | Monograms | — |
| `badgeCount` | 800 | 10 | set by `Badge` (`text.onAccent`) | Unread count in the bell badge | 10 (app shell header) |
| `meta` | 600 | 12 | `text.secondary` | Dates, units, short subtitles | 12, 11.5 |
| `micro` | 600 | 11 | `text.secondary` (`text.muted` is below 4.5:1 at 11 dp on cards) | Overlines (uppercase), counters, chart legends | 11, 10.5 (non-nav) |
| `navLabel` / `navLabelSelected` | 500 / 700 | 11.5 (shrinks to 11 at most when it does not fit; measured with the effective theme style, so on iOS with SF Pro Text) | `text.secondary` / `accent.white` | Bottom nav destination (UX-06: 11–12 dp, respects `textScaler` up to 1.3) | 10.5, 11.5 (nav) |
| `timer` | 800 | 42 | `text.primary` | Session stopwatch, tabular figures | 42 |

### Space

| Token | dp | Use |
| --- | --- | --- |
| `space.hairline` | 2 | Title ↔ subtitle glued together |
| `space.xxs` | 4 | Label ↔ value, icon ↔ text |
| `space.xs` | 8 (web 6–8) | Small inner gaps |
| `space.sm` | 12 (web 9–14) | Badge–text gap, option padding |
| `space.base` | 16 | Gap between cards/sections, compact padding |
| `space.md` | 24 (web 18–24) | Card padding, space between questions |
| `space.lg` | 32 (web 28–40) | Screen vertical padding |
| `content.maxWidth` | 760 | Max column width (`AppSpacing.contentMaxWidth`; never `760` literal) |

Semantic aliases: `AppSpacing.cardPadding = 20` for content glass cards (Inicio, Progreso, Tracker, Comidas, Perfil); it is its own value, separate from `md` (24), so those screens keep their current padding, and `AppSpacing.sectionGap = base (16)` between cards.

**Literal → token (fase B).** Measured `SizedBox` literals: 16 ×35, 12 ×28, 6 ×25, 4 ×19, 8 ×18, 10 ×18, 2 ×8, 14 ×8, 24 ×6, 18 ×5.

| Literal | Token | Note |
| --- | --- | --- |
| 2, 3 | `hairline` | |
| 4, 5 | `xxs` | |
| 6, 7 | `xxs` for label↔value pairs, `xs` elsewhere | Choose by context; it is the only ambiguous step |
| 8 | `xs` | |
| 10, 12, 14 | `sm` | 14 inside OptionTile stays as the DS control–label gap |
| 16, 18 | `base` / `sectionGap` | |
| 20 | `cardPadding` | Content card padding (not part of the spacing scale) |
| 24 | `md` | |
| 32 | `lg` | |

GlassSurface padding: 24 dp (mobile) / 32–36 dp (width ≥ 768).  
QuestionBlock padding: 20 dp / 24–26 dp on desktop.  
Gap between OptionTiles: **9 dp**.  
Control-to-label gap inside OptionTile: **14 dp**.  
Bottom margin between QuestionBlocks: 20–24 dp.  
IntroCard bottom margin below the block: 24 dp.  
Primary paragraph under intro badge → secondary paragraph: **8 dp**.

### Radius

| Token | dp | Use |
| --- | --- | --- |
| `radius.card` | 24 | GlassSurface |
| `radius.inner` | 18 | QuestionBlock |
| `radius.option` | 14 | OptionTile |
| `radius.nps` | 12 | NpsCell |
| `radius.input` | 14 | TextField |
| `radius.badge` | 8 | Question number |
| `radius.checkbox` | 6.4 | Idle/selected checkbox corner |
| `radius.pill` | full (999) | BrandPill, PrimaryButton |
| `radius.banner` | 14 | StatusBanner |
| `radius.state` | 24 (= `radius.card`) | Remote states: loading, empty and error share it so the block does not change shape when the state changes |

Flutter: `AppRadii.<name>`. Literal mapping for fase B: `BorderRadius.circular(14)` → `AppRadii.input` (text fields) / `AppRadii.option` (tiles) / `AppRadii.banner` (banners); `circular(999)` → `AppRadii.pill`; `circular(6.4)` → `AppRadii.checkbox`.

### Hardcoded-style sensor (ratchet)

`test/design_system/hardcoded_style_guard_test.dart` scans `lib/` (except `lib/design_system/tokens/`) and counts `fontSize: <number>`, `Color(0x…)`, `Colors.white.withValues(` and `BorderRadius.circular(<number>)`. It **fails when any count goes above its baseline** and prints “Línea base desactualizada” when a count goes down.

To lower the baseline: migrate literals to tokens, run `flutter test test/design_system/hardcoded_style_guard_test.dart`, copy the new count printed in the output into `_baseline` in the same PR. Never raise it: create a token or add a justified file to `_allowedFiles` instead. When every count reaches 0 the sensor becomes a full ban.

### Elevation and blur

| Effect | Value | Flutter note |
| --- | --- | --- |
| Glass blur | sigma **16** (optional 24) | `ClipRRect` + `ImageFilter.blur`; no saturation filter |
| Pill / banner blur | sigma ~8–12 | Optional; keep cheap on Android |
| Card outer shadow | black ~78% opacity, blur ~54, Y ~24, spread negative ~−14 | Outer `BoxShadow` only |
| Specular streak | 1 dp tall, left/right inset **8%** (covers central **84%**), horizontal gradient transparent → white 55% → transparent | `Positioned` child; **not** the same as the rim |
| Top rim | 1 dp, full width, `glass.rim` (and optional faint `glass.rimFaint` underlay) | Second `Positioned` or border paint |
| Selection glow | soft white outer shadow under selected NpsCell / OptionTile | Outer shadow only |

## Components

### BrandPill

**Anatomy:** row: luminous dot (7×7 dp) + brand text in uppercase.

**Dot:** fill gradient `#ffffff` → `#a1a1aa`; soft glow (approximate with a white shadow blur **8 dp**, opacity ~0.8).

**Metrics:** vertical padding ~6 dp, horizontal ~14 dp; pill radius; border `rgba(255,255,255,0.18)`; background gradient white 14% → 4%.

**Top light (no inset shadow):** 1 dp `Positioned` line across the pill top at ~25% white, or a very light top-only gradient in the fill.

**States:** static.

### PageHeader

**Survey anatomy:** BrandPill → page title → metadata line in `text.secondary`.

**Metadata line:** plain text segments separated by `|`, plus an inline **16×16 dp** icon (e.g. stopwatch) baseline-aligned with the trailing duration text (e.g. `3 min`).

**Metrics:** block bottom margin ~28 dp; pill → title gap ~14 dp.

**App screens (`lib/design_system/components/page_header.dart`):** every secondary screen uses `PageHeader` in the `header` slot of `AppScaffoldTemplate` or `FormPageTemplate`.

| Part | Spec |
| --- | --- |
| Back (`GlassBackButton`) | 48×48 dp, `radius.option`, gradient `glassFillStrong` → `glassFillSoft`, border `glassBorderStrong`; Pressed: `glassFillPressed*` + `glassBorderPressed` + 1 dp lift. Icon `arrow_back_rounded` 22 dp. Tooltip and semantics label **«Volver»** |
| Title | `AppTypography.pageTitle`, max 2 lines, `Semantics(header: true)`. With `singleLineTitle: true`, one line that scales down (`FittedBox.scaleDown`) instead of wrapping: for long single words such as «Entrenamientos» or «Entrenamiento en curso» at 360 dp or with large text. With `wrapTitle: true`, as many lines as needed and no ellipsis: for user-written names that appear nowhere else on the screen, such as the routine name in its detail (up to 120 characters; QA-16, N-05) |
| Subtitle | optional, `AppTypography.body` in `text.secondary` |
| Trailing | optional widget (e.g. compact `SecondaryButton`) |
| Gaps | back → title `space.sm`; title → trailing `space.sm` |
| Alignment | back and trailing align to the **top** of the title block (QA-12, H-16), so a tall header (2-line title + long subtitle) does not leave «Volver» floating mid-height. The text block is at least 48 dp tall and centered in it, so 1-line headers look the same as before. Without back nor trailing (root tabs) the height is the text's |

**Back behavior:** `onBack` if given → otherwise `Navigator.maybePop` when the route can pop → otherwise `onBackFallback` (e.g. `context.go('/app')`), so the button is never inert after a deep link. `showBack: false` on root tabs.

**Template slot:** `AppScaffoldTemplate(header:)` pins the header under the top safe area, centered in `content.maxWidth`, padding `space.sm` top / `space.md` sides / `space.xs` bottom; the body scrolls underneath and receives the top inset already consumed. `FormPageTemplate(header:)` places it above the fields inside the scroll column.

### IntroCard

**Anatomy:** GlassSurface with:

1. Intro badge (uppercase label).
2. Primary paragraph (`text.primary`, bottom margin **8 dp**).
3. Secondary paragraph (`text.secondary`).

**Metrics:** bottom margin under the whole card **24 dp**.

### GlassSurface

**Anatomy (layer order, bottom → top):**

1. Clipped rounded rect (`radius.card`).
2. Optional `BackdropFilter` blur (sigma 16).
3. Glass fill gradient + 1 dp border `glass.border`.
4. Outer drop shadow (see tokens).
5. Full-width top rim paint (`glass.rim` / optional faint underlay).
6. Specular streak: 1 dp, **8% inset from left and right**, horizontal transparent → white 55% → transparent.

Do not merge rim and specular into one effect; the CSS reference keeps both.

**Use:** IntroCard, form shell, EndState.

**States:** static; nested content owns interaction.

### QuestionBlock

**Anatomy:**

1. Header: two columns (number badge | copy).
2. Option list and/or NPS grid.
3. Optional **OtherInputSlot** when a choice requires free text (see below).

- **Badge:** ~30×30 dp, radius 8, 2-digit text weight 800, color `text.onAccent`, fill white → silver gradient; soft white outer glow optional.
- **Copy:** title + optional hint aligned to the text column start (hint does **not** sit under the badge).

**Metrics:** question glass fill; border `rgba(255,255,255,0.08)`; optional 1 dp top rim via `Positioned` (white ~10% opacity), not inset shadow; title → options margin ~18 dp.

**States (touch):** default; optional **Pressed** border bump to ~15% white while the finger is down. No hover requirement on mobile. Does not replace option **Selected**.

### OptionTile

**Anatomy:** row: control (20×20 dp) + label. Full row is tappable. Control–label gap **14 dp**.

**Metrics:** padding ~14×18 dp; `radius.option`; background `rgba(255,255,255,0.035)`; border white at 8%. **No translate/lift** on this component (web reference has none).

#### Control (idle)

| Property | Radio | Checkbox |
| --- | --- | --- |
| Size | 20×20 dp | 20×20 dp |
| Fill | `control.fillIdle` | same |
| Border | 1.5 dp, `rgba(255,255,255,0.32)` | same |
| Corner | circle | `radius.checkbox` **6.4 dp** |

#### Control (selected)

**Radio (three layers, outside → inside):**

1. Circle 20 dp, border **1.5 dp** `accent.white`, fill white → silver gradient.
2. Dark ring: simulate the former CSS `inset 0 0 0 3.5px #0b0d13` with a concentric circle of fill `control.track` leaving a bright core, or a stroke/padding stack that yields a **~3.5 dp** dark band.
3. Bright core: white/silver disc ~**10 dp** diameter in the center.

Wrong reading to avoid: “dark core” (that looks like an unchecked radio). The **center is bright**; the **ring is dark**.

**Checkbox:** fill `accent.white`; check glyph `#090a0f`, icon box ~14.4×14.4 dp, stroke weight ~2.6; soft white outer glow optional.

#### Tile states

| State | Visual |
| --- | --- |
| Default | Idle fill/border; label `zinc.200` weight 500 |
| Pressed | Fill ~7.5% white; border ~20% (onTapDown); **no Y lift** |
| Selected | Gradient white 16% → silver 6%; border ~48%; label white weight 600; control as above; optional soft **outer** white shadow |
| Disabled | Opacity ~0.35; ignore presses |
| Focus (keyboard/a11y) | 2 dp outline white ~75%, offset 2 dp |

### OtherInputSlot

Shown inside a QuestionBlock when the selected option needs free text (e.g. “Other”).

**Metrics:** `margin-top` **14 dp**; `padding-top` **14 dp**; top divider 1 dp `rgba(255,255,255,0.08)`; then label + TextField.

Do not place this TextField as a floating orphan outside the question card.

### NpsCell

**Anatomy:** tappable cell with digit 0–10 centered.

**Grid:**

| Breakpoint | Columns | Gap | Cell min height |
| --- | --- | --- | --- |
| Width ≤ 576 dp | 6 | **7 dp** | **46 dp** |
| Wider | 11 | **7 dp** | **46 dp** |

Do **not** rely on `GridView` default `childAspectRatio: 1.0`. Prefer a fixed height (~46 dp) and let width come from the column count, or set aspect ratio from `(cellWidth / 46)`.

Scale labels under the grid (“not at all likely” / “very likely”) in `text.secondary` at 12.5 dp, space-between, top margin ~9 dp.

**States:**

| State | Visual |
| --- | --- |
| Default | Fill 4% white; border 10% |
| Pressed | Fill ~10%; border ~28%; **1 dp lift** (translate up) |
| Selected | White→silver fill; `text.onAccent`; soft outer glow; may keep 1 dp lift |
| Focus | White outline 2 dp |

### TextField

**Anatomy:** label (`text.secondary`, 14 dp, weight 600) + single-line field.

**Metrics:** padding ~12×16 dp; `radius.input`; background `rgba(7,8,12,0.72)`; border white at 18%.

**States:** focus → border ~60% white + 3 dp outer halo at 14% white. Placeholder: `text.muted`.

**Keyboard and autofill (`DsTextField`):** pass `textInputAction` (`next` between fields, `done`/`send` on the last one) with `onSubmitted`, and `autofillHints` inside an `AutofillGroup` for email/password/name. Also accepts `focusNode`, `textCapitalization`, `inputFormatters` and `maxLength`.

**Numeric fields:** use `DsTextField.integer` (digits only, `TextInputType.number`) or `DsTextField.decimal` (digits plus a single `,` or `.`, optional `maxDecimals`, decimal keyboard). Letters cannot be typed; parse with `DsTextField.parseDecimal` (accepts comma or point) and show validation per field through `errorText`, not only in a global banner. Error messages wrap (up to 4 lines) instead of being truncated, so keep them short but complete. Autocorrect, suggestions and auto-capitalization are off by default for passwords, `TextInputType.emailAddress`, URLs and fields whose `autofillHints` include username or email; for other identifier fields pass `autofillHints: [AutofillHints.username]` or `autocorrect: false` explicitly.

**Screen readers:** the visible label is excluded from semantics and exposed once as the field's label, so it is announced as "Correo, text field" without duplication.

### PrimaryButton

**Anatomy:** full-width pill, centered label.

**Metrics:** padding ~15×32 dp; border near-white (~85% opacity); fill gradient `#ffffff` → `#e4e4e7` → `#d4d4d8`; light outer shadow; text `text.onAccent` weight 800.

**Top light:** 1 dp highlight near the top edge (paint or nested gradient), not an inset `BoxShadow`.

**Variants:** `primary` (white/silver) and `destructive` (red gradient, white label).

**States:**

| State | Visual |
| --- | --- |
| Default | Metrics above |
| Pressed | **1 dp lift** while down; slightly lighter gradient; on release return to Y 0 |
| Disabled (`onPressed: null`) | Opacity 0.55 |
| Loading (`isLoading: true`) | 18 dp spinner (stroke 2) left of the label in the label color (`text.onAccent`; white on destructive); optional `loadingLabel` (e.g. «Creando cuenta…»); taps ignored (no double submit); **opacity stays 1**: the action is in progress, not forbidden |

**Accessibility:** `Semantics(container: true, button: true, enabled:, label:, excludeSemantics: true)`; while loading `enabled` is false and the label is the loading label.

No separate hover state required on touch devices.

### SecondaryButton

Glass pill for every non-primary action (`lib/design_system/components/secondary_button.dart`).

| Size | Visual height | Tap target | Padding | Label | Icon |
| --- | --- | --- | --- | --- | --- |
| `normal` | 48 dp | 48 dp | 12×24 dp | `secondaryCta` (15.5, w700) | 18 dp |
| `compact` | 40 dp | 48 dp (transparent band) | 8×14 dp | `label` (14) at w700 | 15 dp |

| Variant / state | Fill | Border | Label |
| --- | --- | --- | --- |
| Neutral | gradient `glassFillStrong` → `glassFillSoft` | `glassBorderStrong` | `text.primary` |
| Neutral pressed | gradient `glassFillPressedStrong` → `glassFillPressedSoft`, 1 dp lift | `glassBorderPressed` | `text.primary` |
| Selected (`selected: true`) | `accent.white` | `accent.silver` | `text.onAccent` |
| Destructive | `dangerFill` | `dangerBorder` (pressed `dangerSolidRim`) | `dangerText` |
| Disabled | opacity 0.55 | — | — |
| Loading | spinner replaces the icon; taps ignored | — | — |

`expand: true` stretches to the available width (stacked under a PrimaryButton or in dialogs). `semanticLabel` overrides the announced label (e.g. «Reintentar conexión»). Same semantics contract as PrimaryButton, plus `selected`.

### TextLink

Tertiary text action with a 48 dp tap target (`TextButton` underneath). Default: `text.primary`, weight 700, underline in `text.secondary`. `subtle: true`: `text.secondary`, weight 600, no underline. Disabled: `text.muted`.

### StatusBanner

**Anatomy:** icon (20 dp) → optional title (`bannerTitle`, 15 w700) → message (`bannerBody`, 13, line height 1.4) → optional `action` full width below the text, or optional compact `trailing` to the right (e.g. «Reintentar» in the offline banner). Placed under the CTA or beside submit feedback.

| Variant | Background | Border | Text | Default icon |
| --- | --- | --- | --- | --- |
| Warning | `#f59e0b` @ 14% (`warningFill`) | `#fbbf24` @ 40% (`warningBorder`) | `#fde68a` (`warningText`) | `info_outline_rounded` |
| Neutral | white @ 8% (`neutralFill`) | white @ 20% (`neutralBorder`) | `#f4f4f5` (`neutralText`) | `info_outline_rounded` |
| Success | same as Neutral | same as Neutral | same as Neutral | `check_circle_outline_rounded` |
| Danger | `#ef4444` @ 16% (`dangerFill`) | `#f87171` @ 45% (`dangerBorder`) | `#fecaca` (`dangerText`) | `error_outline_rounded` |

**Success is not green:** the accent is monochrome, so confirmations («Cambios guardados») use the Neutral palette with a check mark.

Radius 14 dp (`radius.banner`, overridable with `radius:`; remote error states pass `radius.state`); padding 15×18 dp; light blur sigma 10. `icon` overrides the default glyph (e.g. `wifi_off_rounded`, `location_off_rounded`).

**Accessibility:** `Semantics(container: true, liveRegion: true)` by default so screen readers announce it when it appears or changes; `liveRegion: false` for persistent notices. The icon is excluded from semantics.

### Remote states (`remote_state_views.dart`, UX-03)

Every screen or section that paints API data resolves its `AsyncState` with these views. No loose `CircularProgressIndicator` and no screen-specific `_EmptyState`/`_ErrorView`.

| State | Widget | Notes |
| --- | --- | --- |
| loading (nothing on screen yet) | `RemoteLoadingView(message:)` | GlassSurface `radius.state`, `RemoteLoadingIndicator` + skeleton lines. Inside a small element (photo thumbnail) use `RemoteLoadingIndicator` alone |
| empty | `RemoteEmptyView(title:, message:, icon:, actionLabel:, onAction:)` | CTA only when there is something useful to do (create, clear filters, go back). Never «Reintentar» on an empty state |
| error, no data | `RemoteErrorView(title:, message:, onRetry:)` | StatusBanner Danger with `radius.state`, full-width «Reintentar» |
| error while reloading with data on screen | `RemoteErrorView(compact: true, …)` above the data | Data stays visible; compact «Reintentar» on the right. The ViewModel keeps the last good state and exposes the reload error separately |
| data | the screen content | |

`compact: true` (also on `AsyncStateView`) is the section variant: padding `space.base` instead of `space.md`, 40 dp icon well.

**Offline:** `OfflineBanner` (Warning, «Sin conexión», compact «Reintentar») sits under the header of every screen that loads remote data, inside or outside the shell. Its «Reintentar» re-checks connectivity and calls the screen's reload. It is not a remote state: it coexists with the data or with the error view.

**Pull-to-refresh:** remote lists wrap their scrollable in `AppRefreshIndicator` (`RefreshIndicator` with `accent.white` stroke 2.2 on `bg.mid`, semantics «Actualizar») and use `AlwaysScrollableScrollPhysics`. Non-scrollable states (loading, empty, error) go inside `PullToRefreshFill` so the gesture also works there. `onRefresh` is the ViewModel reload that keeps the visible data.

### GlassDialog

`showGlassDialog(context:, builder:)` opens a `Dialog` whose content is a `GlassSurface` (max width 520 dp, inset `space.md`) over the DS scrim. `GlassDialog(title:, message:, content:, actions:)`: title `dialogTitle` (20 dp w800, `Semantics(header: true)`), message `body` in `text.secondary`, actions stacked full width with `space.xs` gaps, primary first.

`showGlassConfirmDialog(context:, title:, message:, confirmLabel:, cancelLabel: 'Cancelar', destructive:)` returns `Future<bool>`: `true` only on confirm; cancel, scrim tap or system back return `false`. With `destructive: true` the confirm button is `PrimaryButton` destructive (red).

**Scrim:** `AppColors.scrim` (`bgDeep` @ 80%), exposed as `glassBarrierColor`.

### GlassBottomSheet

`showGlassBottomSheet(context:, builder:, title:)`: modal sheet on `bgMid`, top radius `radius.card`, 1 dp `glassBorder` outline, drag handle in `glassBorderStrong`, DS scrim, bottom safe area. Options use `GlassSheetAction(icon:, label:, onTap:, destructive:)`: 56 dp rows, icon 22 dp, label `cardTitle` at w600 (`dangerText` when destructive). Example: the progress «Cámara / Galería» picker.

### AppSnackBar

`showAppSnackBar(context, message:, variant:, actionLabel:, onAction:)` hides the current snackbar and shows a floating one (no queue of stale messages). Surface from `snackBarTheme`: `bgMid`, radius 14 dp, `glassBorderStrong` outline, no elevation, action in `accent.white`. `variant` reuses the StatusBanner palette for the icon and text color (Danger → `dangerText`).

### Material theme (`fitTrackDarkTheme`)

Material widgets that still appear (pickers, raw dialogs, chips, switches) inherit the monochrome palette from `lib/app/app.dart`:

| Theme | Values |
| --- | --- |
| `colorScheme` | every role in white/silver/zinc (no Material teal) |
| `dialogTheme` | `bgMid`, no surface tint, card radius with `glassBorder`, `scrim`, title `dialogTitle`, content `text.secondary` |
| `snackBarTheme` | floating, `bgMid`, banner radius, `glassBorderStrong`, action `accent.white` |
| `chipTheme` | selected `accent.white` + `text.onAccent` label + check `text.onAccent`; idle `glassFillSoft` + `zinc200` label + `glassBorderStrong`; labels use `label` (14 w600); stadium shape. Fixes the teal selected meal-type chip («Desayuno») |
| `bottomSheetTheme` | `bgMid`, drag handle, top card radius, `scrim` |
| `progressIndicatorTheme` | `accent.white`, linear track `glassFillStrong` |
| `textButtonTheme` | `accent.white` (disabled `text.muted`), min 48×48 dp, w700 |
| `switchTheme` | on: track `accent.white`, thumb `text.onAccent`; off: track `controlFillIdle`, thumb `accent.silver`; outline `glassBorderStrong` |
| `datePickerTheme` / `timePickerTheme` | `bgMid`, selection `accent.white` with `text.onAccent` |

**Auth (#230):** in login, register and password recovery the banner sits **directly below the CTA** (above the Google section), is a `Semantics(liveRegion: true)` so screen readers announce it, and is brought into view with `Scrollable.ensureVisible` when it appears. Backend/Firebase errors are always mapped to Spanish copy (`AuthMessages`); raw `message` text is never shown. Implemented privately as `AuthStatusBanner` (migrate to the DS in #222).

### Auth screens (#230)

- All three auth screens use `FormPageTemplate` with a shared `AuthHeader` (logo mark, `pageTitle`, secondary subtitle, centered).
- The CTA shows a spinner and a loading label while submitting (`PrimaryButton(isLoading:, loadingLabel:)`; the private `AuthSubmitButton` wrapper was removed in #222).
- The CTA is never a dead button: it validates on tap and explains what is missing (required fields inline + banner, privacy consent).
- Consent checkbox: `Semantics(checked:)`, row height ≥ 48 dp, with a «Consultar aviso de privacidad» link to the public route `/aviso-privacidad`.
- Back-to-login links use `pop` when possible and `go('/login')` otherwise, so the auth stack never grows.
- Passwords are never trimmed (login and register behave the same).

### EndState

**Anatomy:** centered GlassSurface: title with white → `text.secondary` gradient + `text.secondary` paragraph.

**Metrics:** padding ~40×28 dp; title ~22 dp weight 800.

### Accessibility (UX-06)

- **Tap targets:** every interactive element has a hit area of at least 48×48 dp. When the visual must stay smaller (bell 42 dp, offline-banner **Reintentar** pill 40 dp), grow the hit area with transparent padding or `MaterialTapTargetSize.padded`, not the visual.
- **Semantics:** custom buttons use `Semantics(container: true, button: true, enabled:, label:, excludeSemantics: true)`; `container` keeps them from merging into a parent `liveRegion`/container (otherwise a whole banner is announced as a button).
- **Bottom navigation labels:** 11.5 dp base, follow the system `textScaler` up to 1.3×; when the width is short they may shrink down to 11 dp (never lower) and then ellipsize. No `FittedBox(scaleDown)`. Each destination is one semantic node (button + selected) and long-press shows the full name in a tooltip.
- **Tests:** widget tests for DS and shell widgets run `meetsGuideline` with `androidTapTargetGuideline`, `iOSTapTargetGuideline`, `labeledTapTargetGuideline` and `textContrastGuideline` on the dark background.

## Screen layout

Centered column, `content.maxWidth` 760 dp, system horizontal padding + vertical `space.lg`.

Backdrop stays fixed to the viewport; only the column scrolls.

Fixed order:

1. PageHeader  
2. IntroCard  
3. Form GlassSurface: stacked QuestionBlocks (with Optional OtherInputSlot inside a block)  
4. PrimaryButton (and StatusBanner when there is feedback)  
5. EndState replaces the form when the flow ends (success or early exit)

On narrow width: reduce screen padding; NPS uses 6 columns, min cell height 46 dp, gap 7 dp.

## Motion

- Typical duration: **150–180 ms**, soft ease-out.
- **OptionTile:** fill/border only; **no** Y lift.
- **NpsCell / PrimaryButton:** **1 dp** lift on **Pressed** (and NpsCell may keep lift when **Selected**); PrimaryButton returns to Y 0 on release.
- Do not continuously animate backdrop or blur.
- No long bounce or parallax.

## Flutter mapping

- Custom dark `ThemeData` / `ColorScheme`: surfaces `bg.deep`, accent white/silver. Do not use Material’s default green/blue primary as brand accent.
- GlassSurface: `ClipRRect` → `BackdropFilter` (sigma 16) → `DecoratedBox` (gradient, border, **outer** shadows only) → `Stack` for rim + specular `Positioned` lines (specular inset 8% left/right).
- BrandPill / PrimaryButton: `BorderRadius.circular(999)` or `StadiumBorder`.
- OptionTile: custom `InkWell` / `GestureDetector` row; build radio as three concentric circles as specified; checkbox with custom painter or icon at ~14.4 dp.
- OtherInputSlot: `Column` children after the option list, with top `Border` / `Divider` at 8% white.
- NPS: custom grid or `GridView` with **explicit** cross-axis count, **7 dp** spacing, and **~46 dp** extent (avoid default square aspect ratio).
- Glyph gradients: `ShaderMask` only on page title and end title.
- Prefer `onTapDown` / `onTapUp` / `onTapCancel` for Pressed; store selection in app state for Selected.

## Done criteria

The replica matches this system when:

1. The screen is dark (`bg.deep`) with the three vignettes and a **fixed** backdrop while content scrolls; no flat white background.
2. Glass cards show **both** a full top rim and a centered 84%-width specular streak, plus an **outer** drop shadow (no reliance on inset `BoxShadow`).
3. Interactive accent is white/silver only.
4. Each question shows a solid number badge + title; hints hang under the title, not under the badge.
5. Idle controls are filled (`control.fillIdle`) with a 1.5 dp light border; selected **radio** shows bright core + dark ring (not a dark core).
6. OptionTile has no Y lift; NpsCell/PrimaryButton lift 1 dp only on press (per Motion).
7. NPS cells are ~46 dp tall with 7 dp gaps (6 or 11 columns by width), not default 1:1 squares that break the layout.
8. Free-text “other” appears inside the question as OtherInputSlot with the top divider spacing above.
9. StatusBanner uses the exact warning/danger hex stops listed in Tokens.
10. Blur uses Flutter sigma (~16) inside `ClipRRect`, without a saturation color matrix.
