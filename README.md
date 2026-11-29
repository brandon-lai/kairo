# Kairo

**The chief of staff for every agent you run, in your Mac's notch.** Every agent reports to Kairo,
Kairo holds what can wait, and at your next natural break it gives you one short list ordered by
how long each agent has been blocked. It answers the routine questions for you once it has earned
the right to.

Site and docs: **https://kairo-puce-tau.vercel.app**

- `mac/`: the product. A native Swift 6 / SwiftUI app for macOS 14+, the `kairo` CLI and MCP
  server, and `KairoCore`, the attention engine they share.
- `web/`: the landing page and docs (Next.js, shadcn/ui on Base UI), with a working replica of the
  notch driven by a TypeScript port of the triage rules.
- [`DESIGN.md`](DESIGN.md): the design direction, tokens and the reasons behind them.

## What works, and what doesn't yet

Working, and tested (`cd mac && swift test`, 32 tests on the core):

- **Agents in.** Claude Code through hooks (session start and end, permission requests held for
  up to 30 minutes, notifications, stop). Codex through `hooks.json` and an MCP entry. Any other
  agent or script through `kairo report`, `kairo ask` or the MCP server (`report_status`, `ask`).
- **Attention.** Deep focus, light work, between tasks, in a meeting or away, from app switches,
  typing rhythm, idle time, the calendar, camera and microphone use, and an opt-in screen read
  (once a minute at most, OCR on the Mac, reduced to one line, capture discarded).
- **Triage.** Cost to wait against your state, routed six ways (tracked, hold, ask now, briefing,
  glow, breakthrough), with a reason on every delivery. Deadlines within 10 minutes and blocked
  agents past a 25 minute max hold break through. Meetings are silent and the notch is left out
  of screen shares.
- **Breakpoints and briefings.** Commits and test runs (from `kairo shell-init`), app switches
  after a stretch, a 90 s pause, a meeting ending, coming back, or Brief me now. One board,
  longest blocked first. Answer permission prompts in place; the agent continues.
- **The ask protocol.** Answer now, `proceed_on_guess`, or wait. Guesses are confirmed or corrected
  at the next break.
- **Rules, drafts and the autonomy ladder.** Pre-answer by agent, repo, tool, command category or
  glob. Drafts from Apple's on-device model, or Claude with your Anthropic key. Kairo offers to
  answer a question type on its own after 10 unchanged accepts, reports every answer with undo,
  and never goes past drafts on deleting data, spending money or messaging people.
- **Shadow mode** by default, with a log of what it would have done, and the PRD's eight success
  metrics computed from that log (`kairo metrics`).
- **Circle-back cards** ("Where you left off") and an **open loops** view for the end of the day.
- **Notch or corner.** The notch on a notched display, a corner pill everywhere else.

Not built, or stubbed:

- **No signed download.** You build it (below). Developer ID signing and notarization need your
  certificate.
- **Instinct and iMessage** connect only through the CLI or MCP. There's no iMessage integration.
- **No phone notifications and no voice.**
- **Other apps' notifications** can't be filtered: macOS has no public API for them. Focus modes
  have no public API either, so Kairo infers your state from its own signals.
- The web replica is a scripted afternoon, not your data.

## Install

```sh
git clone https://github.com/brandon-lai/kairo && cd kairo
scripts/bundle.sh
cp -R build/Kairo.app /Applications/ && open /Applications/Kairo.app
```

`bundle.sh` builds release binaries, draws the icon and signs with a Developer ID or Apple
Development certificate if it finds one (ad hoc otherwise). For a build you can notarize:

```sh
SIGN_IDENTITY="Developer ID Application: …" scripts/bundle.sh
xcrun notarytool submit build/Kairo.zip --keychain-profile <profile> --wait
xcrun stapler staple build/Kairo.app
```

Put the CLI on your path and mark commits and test runs as breaks:

```sh
sudo mkdir -p /usr/local/bin && sudo ln -sf /Applications/Kairo.app/Contents/Resources/bin/kairo /usr/local/bin/kairo
echo 'eval "$(kairo shell-init zsh)"' >> ~/.zshrc
```

**Permissions.** Accessibility (window titles, only in editors, terminals and design tools) and
Calendar. Screen Recording only if you turn the screen read on. Kairo works without any of them.

**Agents.** Onboarding connects Claude Code and Codex and backs up every file it changes, or run
`kairo install all` (`--dry-run` to preview, `kairo uninstall` to restore). Codex asks you to
trust the new hooks once with `/hooks`.

Try it without any agents: `kairo demo` plays the PRD's 90-second demo on a throwaway desk.

The full guide is on the docs page (`web/app/docs/page.tsx`): routes, breakpoints, rules,
autonomy, shadow mode, privacy and every command.

## Privacy

Everything stays on the Mac, in Application Support (or `KAIRO_HOME`). Kairo keeps derived state,
a line like "deep focus, editor, api", never a screenshot history. Messages, Mail, Health,
WhatsApp, Slack, Telegram and 1Password are excluded from the start. The menu bar icon becomes an
eye while the screen read runs, and Pause for an hour is one click. If you add an Anthropic key,
Claude sees the question, the agent's guess, your rules, your past answers to similar questions,
the repo name and the one-line state. Never the screen.

## Open questions from the PRD, answered

- **How does Kairo learn to answer?** A draft is built from the question, the agent's guess, your
  rules, your past answers to similar questions, the repo and the one-line work state. A question
  type, per agent, becomes eligible to go autonomous after **10 drafts accepted unchanged in a
  row**; an edit resets the count. Kairo then *offers* the step in a briefing, and only if you've
  turned on answering by itself in Settings. Why: ten clean accepts is enough signal that the
  drafts match you, few enough to reach in a week of real use, and the offer keeps you the one who
  decides. The screen is never sent to a model.
- **What counts as a breakpoint?** A commit or test run finishing, an app switch after three
  minutes of steady work, a 90 s pause in typing, a meeting ending, coming back after five minutes
  away, and asking for it. It does differ per person, so the feedback buttons tune it: "too early"
  lengthens the pause Kairo needs and shortens the between-tasks window, and "should have told
  me" lowers the max hold. Why: these are the task boundaries Iqbal and Bailey found cheapest to
  interrupt at, and the ones Kairo can detect without reading content.
- **Notch, corner, or both?** Both, automatically: the notch on a notched display, a corner pill
  on displays without one, with an override in Settings. Why: the notch is the product's best
  form, but making external-monitor users choose a mode first would put setup before value.
- **Voice?** Not in this version. A spoken briefing is the opposite of a quiet notch when you're
  at a desk with other people, and the PRD's demo doesn't need it. It's the first thing to try
  for "you stood up and walked away".
- **Product or open source?** Open source, MIT, the whole app. Why: the PRD's biggest risk is
  that platforms build this layer themselves, and a neutral, inspectable protocol (`kairo ask`,
  the MCP server) is the strongest answer. It is also the only honest way to ask people to let an
  app read their window titles. Paid tuning of the attention engine can come later if shadow-mode
  data shows it's worth paying for.
- **Name.** Kairo, as the PRD chose. Trademark and App Store checks are still to do before launch.

From the PRD's ideas to explore, three shipped: the **notch colour as a signal** (the held dot
warms from amber-600 to amber-400 as the oldest wait nears the max hold), **circle back both ways**
(Kairo saves your place when you switch to handle an item), and the **stand-up** in the form of
the briefing. Pre-flight checks, scheduled unblock windows and agent-to-agent answers are not built.

## Design decisions

The world is an airport departures board: you don't watch it, you look up at a break and it tells
you, row by row, what needs you. Daylight steel on the web, the only near-black is the notch
itself, and amber means "waiting on you" and nothing else. Waits read in whole minutes, never
seconds, because a ticking counter at the edge of vision is exactly the interruption Kairo exists
to prevent. Details and contrast measurements are in [`DESIGN.md`](DESIGN.md).

## Develop

```sh
cd mac && swift build && swift test          # core, CLI and app
cd web && npm ci && npm run dev              # landing and docs at localhost:3000
```

## License

[MIT](LICENSE)
