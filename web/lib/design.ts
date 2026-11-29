// Hex mirror of DESIGN.md for the image routes: Satori (next/og) can't read CSS variables.
// Keep in step with the front matter of DESIGN.md and the primitives in app/globals.css.
export const hex = {
  steel50: "#f7f9fc",
  steel100: "#eff3f6",
  steel150: "#e6eaef",
  steel200: "#d9dfe5",
  steel300: "#bec5cc",
  steel400: "#989fa7",
  steel500: "#737b84",
  steel600: "#575e67",
  steel700: "#3f464d",
  steel800: "#292e34",
  steel850: "#1f2329",
  steel900: "#161a1e",
  steel950: "#0b0f13",
  amber400: "#ffb42c",
  amber600: "#d27908",
  amber700: "#a3590c",
  green400: "#68ca80",
  red400: "#f17264",
} as const

export const site = {
  name: "Kairo",
  title: "Kairo: the chief of staff for your agents",
  description:
    "A Mac app in the notch that holds what your agents need until your next natural break, and answers the routine questions for you.",
  tagline: "Stay in flow. Kairo has the rest.",
  repo: "https://github.com/brandon-lai/kairo",
} as const
