# Kairo web

The landing page and docs for [Kairo](../README.md): Next.js 16, shadcn/ui on Base UI, Tailwind 4.
The notch in the header is a working replica, driven by `lib/triage.ts`, a TypeScript port of the
app's triage rules, and the scripted afternoon in `lib/desk.ts`.

```sh
npm ci
npm run dev        # http://localhost:3000
npm run build && npm run typecheck && npm run lint
```

Tokens live in `app/globals.css` and mirror [`DESIGN.md`](../DESIGN.md). The image routes
(`opengraph-image`, `apple-icon`) can't read CSS variables, so `lib/design.ts` repeats the palette
as hex.
