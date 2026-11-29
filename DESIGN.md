---
version: alpha
name: Kairo
description: >
  A departures board that hangs from your Mac's notch. Steel neutrals, one amber
  accent that only ever means "something is waiting on you", condensed flaps for
  status and tabular times on the right of every row.
colors:
  primary: "#ffb42c"
  primary-strong: "#d27908"
  primary-text: "#a3590c"
  primary-tint: "#fff1cf"
  ink: "#0b0f13"
  ink-hover: "#292e34"
  steel-50: "#f7f9fc"
  steel-100: "#eff3f6"
  steel-150: "#e6eaef"
  steel-200: "#d9dfe5"
  steel-300: "#bec5cc"
  steel-400: "#989fa7"
  steel-500: "#737b84"
  steel-600: "#575e67"
  steel-700: "#3f464d"
  steel-800: "#292e34"
  steel-850: "#1f2329"
  steel-900: "#161a1e"
  steel-950: "#0b0f13"
  amber-100: "#fff1cf"
  amber-200: "#ffe1a0"
  amber-300: "#ffcc68"
  amber-400: "#ffb42c"
  amber-500: "#f29b00"
  amber-600: "#d27908"
  amber-700: "#a3590c"
  amber-800: "#783f09"
  red-400: "#f17264"
  red-600: "#c83b32"
  red-700: "#a52a24"
  green-400: "#68ca80"
  green-600: "#2d8949"
  background: "#f7f9fc"
  surface: "#eff3f6"
  surface-raised: "#e6eaef"
  on-surface: "#0b0f13"
  on-surface-muted: "#575e67"
  rule: "#d9dfe5"
  link: "#0b0f13"
  focus-ring: "#a3590c"
  notch: "#0b0f13"
  on-notch: "#eff3f6"
  on-notch-dim: "#989fa7"
  on-notch-faint: "#737b84"
  on-notch-dim-web: "#bec5cc"
  on-notch-faint-web: "#989fa7"
  notch-well: "#161a1e"
  notch-control: "#292e34"
  notch-rule: "#1f2329"
  error: "#c83b32"
  success: "#2d8949"
typography:
  display:
    fontFamily: Barlow Condensed
    fontSize: 88px
    fontWeight: 600
    lineHeight: 0.94
    letterSpacing: -0.01em
  headline-lg:
    fontFamily: Barlow Condensed
    fontSize: 52px
    fontWeight: 600
    lineHeight: 1
    letterSpacing: -0.005em
  headline-md:
    fontFamily: Barlow
    fontSize: 22px
    fontWeight: 600
    lineHeight: 1.25
  body-lg:
    fontFamily: Barlow
    fontSize: 20px
    fontWeight: 400
    lineHeight: 1.5
  body-md:
    fontFamily: Barlow
    fontSize: 17px
    fontWeight: 400
    lineHeight: 1.55
  body-sm:
    fontFamily: Barlow
    fontSize: 15px
    fontWeight: 400
    lineHeight: 1.45
  flap:
    fontFamily: Barlow Condensed
    fontSize: 15px
    fontWeight: 600
    lineHeight: 1
    fontFeature: "'tnum' 1"
  time:
    fontFamily: Barlow Condensed
    fontSize: 15px
    fontWeight: 500
    lineHeight: 1
    fontFeature: "'tnum' 1"
  mono:
    fontFamily: ui-monospace
    fontSize: 14px
    fontWeight: 400
    lineHeight: 1.5
  app-title:
    fontFamily: SF Pro
    fontSize: 15px
    fontWeight: 600
    lineHeight: 1.25
  app-body:
    fontFamily: SF Pro
    fontSize: 13px
    fontWeight: 400
    lineHeight: 1.35
  app-flap:
    fontFamily: SF Pro
    fontSize: 11px
    fontWeight: 700
    lineHeight: 1
    fontVariation: "'wdth' 75"
rounded:
  flap: 4px
  control: 8px
  panel: 14px
  notch: 20px
  full: 9999px
spacing:
  unit: 4px
  xs: 4px
  sm: 8px
  md: 16px
  lg: 24px
  xl: 40px
  section: 128px
  measure: 68ch
  page: 1180px
  target-web: 44px
  target-mac: 28px
components:
  button-primary:
    backgroundColor: "{colors.ink}"
    textColor: "{colors.steel-50}"
    rounded: "{rounded.control}"
    height: 44px
    padding: 18px
  button-primary-hover:
    backgroundColor: "{colors.ink-hover}"
  button-secondary:
    backgroundColor: "{colors.surface-raised}"
    textColor: "{colors.on-surface}"
    rounded: "{rounded.control}"
    height: 44px
  button-secondary-hover:
    backgroundColor: "{colors.steel-200}"
  notch:
    backgroundColor: "{colors.notch}"
    textColor: "{colors.on-notch}"
    rounded: "{rounded.notch}"
  notch-button:
    backgroundColor: "{colors.notch-control}"
    textColor: "{colors.on-notch}"
    rounded: "{rounded.control}"
    height: 28px
  notch-button-primary:
    backgroundColor: "{colors.primary}"
    textColor: "{colors.ink}"
    rounded: "{rounded.control}"
    height: 28px
  flap:
    backgroundColor: "{colors.notch-well}"
    textColor: "{colors.on-notch-dim}"
    typography: "{typography.flap}"
    rounded: "{rounded.flap}"
  flap-held:
    backgroundColor: "{colors.notch-well}"
    textColor: "{colors.primary}"
  board-row:
    textColor: "{colors.on-notch}"
    padding: 12px
  input:
    backgroundColor: "{colors.steel-50}"
    textColor: "{colors.on-surface}"
    rounded: "{rounded.control}"
    height: 44px
---

# Kairo design

## Overview

**Scene.** An engineer at a desk in daylight, three agent sessions open in other
windows, writing code in the one in front of them. They glance at the top of the
screen maybe twice an hour. Everything Kairo shows has to be readable in that
glance and invisible the rest of the time.

**Mechanism in one sentence.** Every agent reports to Kairo, Kairo holds what can
wait, and at your next natural break it gives you one short list ordered by how
long each agent has been blocked.

**The rut.** Notch monitors (AgentPeek, Chimlo, Glint) ship a black page with a
neon gradient, a floating MacBook render and a grid of six icon cards. Kairo
refuses all of it.

**The world: an airport departures board.** The audience's world is full of
schedules that tell you when to look up: the departures board, the platform clock,
the kitchen ticket rail, the air traffic strip bay, the theatre call board, the
hotel key rack. The departures board carries the mechanism best. You don't watch
it; you look up at a break and it tells you, row by row, what is boarding, what
is delayed and what needs you now. Every row has a time on the right. That is
exactly the briefing.

What the world gives each atom:

- **Type.** A condensed semibold face on the status flaps (Boarding becomes Held,
  Asking, Done, Failed, Answered), tabular figures in the time column, and plain
  body type for everything a person reads. The flaps stay in sentence case: the
  board's rhythm comes from the dark tile and the fixed column, not from capitals.
- **Colour.** The board is near-black with pale steel text. The one warm light is
  amber, the colour a board uses for "go to gate". Amber means "something is
  waiting on you" and nothing else, so it is never a button fill on the web
  (except inside the notch replica, where the one primary answer is amber, as in
  the app) and never decoration.
- **Rhythm.** Rows, not cards. A rule between rows, time on the right, the reason
  in a dimmer line under the title.

**Signature.** The briefing as a departures board: when you come up for air the
notch drops a board where every row carries a status flap, a reason ("why now")
and a time on the right. Its partner is the amber held dot in the right wing of
the collapsed notch, which warms from amber-600 to amber-400 as the wait grows.
The left wing carries the longest wait in the short form, "17m", as the app's
does: it has 44px. Everywhere else a wait is written "17 min".

On the web, the signature is that **the page is the screen**. A notch hangs from
the top edge of the browser, centred in a menu-bar nav, and reacts to the demo
below it. Click it and it drops the same board the app drops.

**Mirror test.** A neighbouring notch-monitor PRD would land on black, neon and a
MacBook mockup. We changed the major decision on purpose: the page is daylight
steel, the only near-black is the notch itself and the flap tiles, and the display face is a condensed
board face rather than a geometric sans.

### Modes per surface

| Surface | Mode | What that means here |
| --- | --- | --- |
| Notch panel (Mac) | Operate | Glanceable, quiet, native. No motion that ticks. |
| Settings and onboarding (Mac) | Operate | Stock macOS forms with the system accent. |
| `/` landing | Persuade | One idea per screen; the install action on the first screen. |
| `/docs` | Read | 68ch measure, a sticky contents list, code you can copy. |
| 404 | Persuade | A board row for a flight that doesn't exist. |

## Colors

Posture: **restrained**. One tinted neutral ramp (steel, hue 250 in OKLCH), one
accent ramp (amber), and red and green only where a failed or done state renders
them. Ramps were built in OKLCH and converted to hex for tooling.

- **Primary, amber-400 (#ffb42c).** Attention. The held dot, the HELD and ASKING
  flaps, the "why now" mark, the focus ring on the notch. steel-950 on amber-400
  measures 10.82:1, so the one amber control in the notch (the main answer
  button) uses ink text.
- **Primary text, amber-700 (#a3590c).** Amber that has to be read on the light
  page: the inline held mark, and the focus ring on light surfaces. 4.99:1 on
  steel-50 (amber-600 is about 2.9:1 and fails as a ring). Links are ink with a
  steel-400 underline that darkens to ink on hover.
- **Ink, steel-950 (#0b0f13).** Text on the page, and the primary button fill on
  the web. 18.23:1 on steel-50.
- **Muted, steel-600 (#575e67).** Secondary text on the page. 6.22:1 on
  steel-50. steel-500 is 4.07:1 there, so it never carries text on light
  surfaces.
- **Notch.** On the Mac the notch surface is pure `#000000`. This is the one
  deliberate exception to "no pure black". The panel has to continue the
  hardware notch seamlessly, and any tint shows as a visible seam against the
  cut-out. On the web there is no hardware to match, so the notch is steel-950.
- **On notch.** steel-100 for text (18.82:1 on black), steel-400 for dim lines
  (7.85:1 on black, 5.4:1 on the steel-800 control fill), steel-500 for faint
  times (4.90:1 on black, never on a fill). The web notch is steel-950, where
  steel-500 measures 4.4:1, so on the web each line steps up one: dim is
  steel-300 and faint is steel-400.
- **Flap tiles** are the one other dark surface: steel-950 tiles on the page,
  steel-900 inside the notch, so the board reads the same in both places.

Shadcn mapping on the web: `--background` steel-50, `--foreground` ink,
`--muted-foreground` steel-600, `--primary` ink (the button), `--accent`
steel-150, `--ring` amber-700 (amber-400 inside the notch), `--destructive` red-600, `--border` steel-200.
The DESIGN.md token named `primary` is the brand accent (amber). Shadcn's
`--primary` is the button fill, which is ink. The two names do not line up, and
that is intentional.

The **Settings window uses the native system accent**, not amber. It is a
stock macOS window, and a branded accent there would make amber mean "this is
Kairo" instead of "this is waiting on you".

## Typography

- **Barlow Condensed** (web display, flaps and times). It is the closest freely
  licensed relative of the condensed grotesques on real departures boards.
  Headlines are sentence case at weight 600. The display size is fluid: 88px at
  1440 and above, 52px at 390. The token records the maximum because the linter
  refuses `clamp()`.
- **Barlow** (web body). The same skeleton at normal width, so headline and body
  read as one voice. Body is 17px at a 1.55 line height, with a 68ch measure on
  `/docs`.
- **ui-monospace** for commands and code. It isn't a loaded face, so it costs
  nothing.
- **SF Pro** in the app, with `.width(.condensed)` for the flaps and
  `.monospacedDigit()` for every time. SF can't ship on the web, which is why
  the web uses Barlow.
- Nothing is set in capitals or letter-spaced, flaps included. Flaps label a
  row's state inside a board and never sit above a heading as an eyebrow.

## Layout

- A 4px unit. Sections are 128px apart on desktop and 80px at 390.
- The web page is the screen. The nav is a 44px menu bar with the wordmark at
  the left, the notch at the centre and links at the right. Content below has a
  1180px max width.
- The board is a single column of rows: flap, then title and reason, then time.
  At 390 the time stays on the right and the reason wraps under the title. The
  board never turns into cards.
- **Pointer targets.** The web uses 44px targets. The notch uses 28pt, the
  macOS HIG size for a regular control, because the panel is pointer-only and a
  44pt button would not fit three across in the notch.

## Elevation & Depth

- The page is flat. Depth comes from tone, as in a steel-100 band under the demo,
  and from one ring shadow: `0 0 0 1px` ink at 8% plus `0 1px 2px` ink at 6%,
  over a `1px solid transparent` border. Visible borders appear only on
  dividers, inputs and selected states.
- The dropped notch board uses `--shadow-drop`: a `0 12px 32px -8px` shadow of
  ink at 28% and no ring, because a ring draws a grey seam where the board meets
  the menu bar. Other popovers use `--shadow-float`, the same shadow plus the
  ring.
- The notch has no shadow on the Mac. It is part of the bezel.

## Shapes

Radii are concentric. The notch's bottom corners are 20px. The board inside it
sits 6px in, at 14px. Rows are square inside the board. Buttons and inputs are
8px, flaps 4px. The notch flares into the menu bar with two 8px concave
corners, drawn the same way in Swift and in SVG.

## Components

- **Buttons (web).** Primary is ink with steel-50 text and goes to steel-800 on
  hover. Secondary is steel-150 and goes to steel-200 on hover. Ghost is for the
  nav. All three are 44px tall. The focus ring is a 2px outline at a 2px offset,
  amber-700 on light surfaces and amber-400 inside the notch, shown instantly. The press scales to 0.96 over 150ms on the
  ease-out curve, only under `motion-safe`, and never when disabled.
- **Notch buttons (Mac).** 28pt tall. steel-800 goes to steel-700 on hover. The
  one primary answer per card is amber-400 with ink text.
- **Flap.** Condensed semibold 15px (12pt in the app), sentence case and
  untracked, on a dark tile: steel-950 on the page and steel-900 in the notch.
  Held and Asking are amber, Done green-400, Failed red-400, the rest steel-400.
- **Board row.** Flap, title (steel-100), reason (steel-400 in the app,
  steel-300 on the web), time (tabular, right). A 1px steel-850 rule between
  rows. On the page the same row sits on steel-50 with ink and steel-600 text and
  a steel-200 rule.
- **State picker (web demo).** shadcn ToggleGroup. Arrow keys move between
  states, and the selected state gets a real border.
- **Code block.** A header row (what the commands do, on the left; a ghost Copy
  button on the right that says "Copied" for 1.5s and announces it), above a
  steel-50 panel with the ring shadow, mono 14px. One command per line; a long
  line wraps with a hanging indent under the command text, so nothing hides off
  the edge and nothing runs under the button.

## Motion

- Curve `--ease-out: cubic-bezier(0.23, 1, 0.32, 1)`. Durations: `--dur-fast`
  150ms for presses and hovers, `--dur-base` 220ms for the notch drop,
  `--dur-slow` 300ms for the one hero entrance. Exits run at 150ms.
- The authored moment on the landing page: the notch board drops (scale from the
  top edge, opacity, 4px blur). Under reduced motion it is an opacity fade only.
- **Waits never tick in seconds beside the notch.** A counter that changes every
  second at the edge of vision is exactly the interruption Kairo exists to
  prevent. Waits read in whole minutes, show nothing under a minute ("now" on
  the board), and the held dot warms slowly instead of pulsing.
- Nothing animates on keyboard-driven or hundred-a-day actions: answering a card,
  toggling a setting, moving through the state picker.

## Do's and Don'ts

- Do put a time on the right of every board row.
- Do say why now on every delivery, in the dim line under the title.
- Do keep amber for "waiting on you". Don't use it as a button fill, a heading
  colour or a decoration on the web. The one exception is the notch replica,
  which shows the app's amber primary answer as the app draws it.
- Don't use cards as layout. The board is rows, and the page is bands.
- Don't use eyebrows above headings, or tracked capitals on any label.
- Don't show a seconds counter anywhere near the notch.
- Don't invent numbers. The PRD sets no targets yet, so the page shows none.

## Verification notes

- Lowest measured pairs on the web (`contrast.mjs` at 1440 and 390, on `/`,
  `/docs` and `/nope`, and with the notch board open in the held, brief and
  meeting states): body text 5.42:1, steel-600 on the steel-150 segmented-control
  well; large text 4.06:1, the 56px steel-500 rung numerals on steel-50 (they
  were steel-300 at 1.65:1 until this check). Inside the notch the lowest is
  7.19:1, a steel-400 flap on steel-950. The open board scrolls, so its scan runs
  with the height cap lifted; otherwise rows below the fold are measured against
  the page behind the clip.
- sloplint gate 20 ("no Hallmark stamp") is hallmark's own bookkeeping, and gate
  62 on `[data-starting-style]` and `[data-ending-style]` is a false positive.
  Base UI only adds those attributes while animating, so with scripts off the
  popover content is simply not mounted rather than hidden. Both are known false
  positives outside hallmark's flow.
- sloplint waives 47b for the notch (one frame, the product's own surface,
  holding the live demo desk) and dismisses 58 on the hero paragraph (a new
  category, so it says where Kairo lives and what it holds). Gate 67 caught the
  original uppercase flaps; they're now sentence case on the web, in the OG
  image and in the app.
- transitions-agent (92/100) reports the notch popover as untransitioned. It
  isn't: `.notch-drop` in `globals.css` fades, scales from the top and unblurs
  over 220ms on enter and 150ms on exit, on Base UI's starting and ending style
  attributes, with only the fade under reduced motion. The scanner only reads
  utility classes on the component.
- The Tab probe reports `ring:false` on the notch trigger because the ring is
  drawn on its inner fill (`group-focus-visible`), and an empty name on the
  clock slider because the name comes from `aria-labelledby` ("Clock"). Both
  were confirmed in a capture.
