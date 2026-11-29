import type { CSSProperties, ReactNode } from "react"

import { CodeBlock } from "@/components/code-block"
import { Demo } from "@/components/demo"
import { HeroStatus, OpenNotch } from "@/components/hero-live"
import { SiteFooter } from "@/components/site-footer"
import { buttonVariants } from "@/components/ui/button"
import { site } from "@/lib/design"

const i = (n: number) => ({ "--i": n }) as CSSProperties

const breaks: [string, ReactNode][] = [
  ["You commit", "A shell hook tells Kairo when a commit finishes."],
  ["Your tests pass", "The same hook, after a test run."],
  [
    "You switch apps",
    "After at least three minutes of steady work in one place.",
  ],
  ["You pause", "Ninety seconds without typing."],
  [
    "A call ends",
    "Kairo goes quiet for meetings and briefs you when they're over.",
  ],
  ["You come back", "After five minutes away from the Mac."],
  [
    "You ask",
    <>
      Brief me now, from the notch or with{" "}
      <code className="font-mono text-[0.88em]">kairo brief</code>.
    </>,
  ],
]

const rungs = [
  ["Timing", "Kairo decides when you hear about things. Nothing else changes."],
  [
    "Your rules",
    "It applies rules you wrote before going deep, like “approve test runs in ~/code/web”.",
  ],
  [
    "Drafts",
    "It drafts an answer to each question, and you approve it with one tap.",
  ],
  [
    "Answers",
    "Once you've accepted its drafts for one kind of question unchanged ten times in a row, it offers to answer those itself. Each answer shows up in the briefing, with undo.",
  ],
]

const privacy = [
  [
    "Derived state only",
    "Kairo reduces what it sees to one line, like “deep focus, editor, api”. Reading the screen is off until you turn it on. When it's on, Kairo reads the front window at most once a minute, on the Mac, and throws the capture away.",
  ],
  [
    "Only where you work",
    "Window titles are read in editors, terminals and design tools, never in a browser. Messages, Mail, Health, WhatsApp, Slack, Telegram and 1Password are excluded from the start, and you can add any app.",
  ],
  [
    "Meetings stay private",
    "During a call or a screen share Kairo is silent and hides what every card says.",
  ],
  [
    "Drafts on the Mac",
    "Apple's on-device model writes drafts. Add an Anthropic key and Claude writes them instead, from the question and your rules, never the screen.",
  ],
  [
    "Always visible",
    "The menu bar icon turns into an eye while Kairo reads the screen. Pausing for an hour is one click.",
  ],
  [
    "No account, no server",
    "Kairo's history stays in Application Support on your Mac.",
  ],
]

export default function Home() {
  return (
    <>
      <main id="main">
        <section className="mx-auto flex max-w-[1180px] flex-col items-center px-5 pt-11 pb-20 text-center sm:px-8 lg:pb-32">
          <div aria-hidden className="h-14 w-px bg-steel-300" />
          <div className="settle mt-3" style={i(0)}>
            <HeroStatus />
          </div>
          <h1 className="settle text-display mt-10" style={i(1)}>
            Stay in flow.
            <br />
            Kairo has the rest.
          </h1>
          <p
            className="settle mt-6 max-w-[44ch] text-[20px] leading-normal text-muted-foreground"
            style={i(2)}
          >
            The chief of staff for every agent you run, in your Mac&apos;s
            notch. It holds their questions until your next break and answers
            the routine ones.
          </p>
          <div
            className="settle mt-9 flex flex-wrap justify-center gap-3"
            style={i(3)}
          >
            <a href="#install" className={buttonVariants()}>
              Build it on your Mac
            </a>
            <OpenNotch />
          </div>
        </section>

        <section
          aria-labelledby="demo-title"
          className="border-y border-steel-200 bg-steel-100"
        >
          <div className="mx-auto max-w-[1180px] px-5 py-20 sm:px-8 lg:py-32">
            <Demo />
          </div>
        </section>

        <section
          aria-labelledby="breaks-title"
          className="mx-auto max-w-[1180px] px-5 py-20 sm:px-8 lg:py-32"
        >
          <div className="grid gap-x-16 gap-y-10 lg:grid-cols-[minmax(0,5fr)_minmax(0,7fr)]">
            <div>
              <h2 id="breaks-title" className="text-headline">
                Then it waits for a break.
              </h2>
              <p className="mt-4 max-w-[46ch] text-[19px] text-muted-foreground">
                Interruptions at the end of a subtask cost far less than ones in
                the middle of it (Iqbal and Bailey, CHI 2006). So Kairo opens at
                the next natural break with one list, longest-blocked first, and
                a reason on every row.
              </p>
              <p className="mt-4 max-w-[46ch] text-[19px] text-muted-foreground">
                Two things still break through deep focus: a deadline ten
                minutes out, and an agent blocked past your 25 minute max hold.
                Both are settings, and you choose which agents may never
                interrupt.
              </p>
            </div>
            <dl className="border-t border-steel-200">
              {breaks.map(([term, text]) => (
                <div
                  key={term}
                  className="grid gap-x-6 gap-y-1 border-b border-steel-200 py-4 sm:grid-cols-[12rem_minmax(0,1fr)]"
                >
                  <dt className="font-display text-[22px] leading-tight font-semibold">
                    {term}
                  </dt>
                  <dd className="text-muted-foreground">{text}</dd>
                </div>
              ))}
            </dl>
          </div>
        </section>

        <section
          aria-labelledby="ladder-title"
          className="border-t border-steel-200"
        >
          <div className="mx-auto max-w-[1180px] px-5 py-20 sm:px-8 lg:py-32">
            <h2 id="ladder-title" className="text-headline max-w-[18ch]">
              It earns the right to answer for you.
            </h2>
            <p className="mt-4 max-w-[56ch] text-[19px] text-muted-foreground">
              One rung at a time, per agent and per kind of question. Answering
              on its own stays off until you turn it on, and Kairo starts in
              shadow mode, where it only watches and logs what it would have
              done.
            </p>
            <ol className="mt-12 grid gap-x-8 gap-y-8 sm:grid-cols-2 lg:mt-16 lg:grid-cols-4 lg:items-end lg:[--rise:28px]">
              {rungs.map(([title, text], n) => (
                <li
                  key={title}
                  className="border-t-2 border-steel-950 pt-4"
                  style={{ marginBottom: `calc(var(--rise, 0px) * ${n})` }}
                >
                  <span
                    aria-hidden
                    className="font-display text-[56px] leading-none font-semibold text-steel-500"
                  >
                    {n + 1}
                  </span>
                  <h3 className="mt-3 font-display text-[24px] leading-tight font-semibold">
                    {title}
                  </h3>
                  <p className="mt-2 text-muted-foreground">{text}</p>
                </li>
              ))}
            </ol>
            <p className="mt-12 max-w-[56ch] border-l-2 border-steel-400 pl-4 text-[17px]">
              Deleting data, spending money and messaging real people never go
              past rung 3. Kairo drafts them; you decide.
            </p>
          </div>
        </section>

        <section
          aria-labelledby="privacy-title"
          className="border-t border-steel-200"
        >
          <div className="mx-auto grid max-w-[1180px] grid-cols-[minmax(0,1fr)] gap-x-16 gap-y-10 px-5 py-20 sm:px-8 lg:grid-cols-[minmax(0,5fr)_minmax(0,7fr)] lg:py-32">
            <div>
              <h2 id="privacy-title" className="text-headline">
                It keeps little and shows its work.
              </h2>
              <p className="mt-4 max-w-[46ch] text-[19px] text-muted-foreground">
                Kairo sees a lot, so it keeps what it works out, not what it
                saw. Every answer it gives and every rule it applies is in the
                briefing, with the reason.
              </p>
            </div>
            <dl className="border-t border-steel-200">
              {privacy.map(([term, text]) => (
                <div key={term} className="border-b border-steel-200 py-4">
                  <dt className="font-medium">{term}</dt>
                  <dd className="mt-1 max-w-[60ch] text-muted-foreground">
                    {text}
                  </dd>
                </div>
              ))}
            </dl>
          </div>
        </section>

        <section
          id="install"
          aria-labelledby="install-title"
          className="border-t border-steel-200 bg-steel-100"
        >
          <div className="mx-auto grid max-w-[1180px] grid-cols-[minmax(0,1fr)] gap-x-16 gap-y-10 px-5 py-20 sm:px-8 lg:grid-cols-[minmax(0,5fr)_minmax(0,7fr)] lg:py-32">
            <div>
              <h2 id="install-title" className="text-headline">
                Build it on your Mac.
              </h2>
              <p className="mt-4 max-w-[46ch] text-[19px] text-muted-foreground">
                There&apos;s no signed download yet, so Kairo builds from
                source. You need macOS 14 or later and the Swift 6 toolchain
                that comes with Xcode 16.
              </p>
              <p className="mt-4 max-w-[46ch] text-[19px] text-muted-foreground">
                On first launch Kairo connects Claude Code and Codex for you,
                and backs up each settings file first.{" "}
                <a href="/docs#connect" className="prose-link text-foreground">
                  Connecting other agents
                </a>{" "}
                takes one command.
              </p>
            </div>
            <div className="flex flex-col gap-4">
              <CodeBlock
                title="Build and open"
                label="the build commands"
                lines={[
                  `git clone ${site.repo}`,
                  "cd kairo",
                  "scripts/bundle.sh",
                  "cp -R build/Kairo.app /Applications/",
                  "open /Applications/Kairo.app",
                ]}
              />
              <CodeBlock
                title="Brief me after commits and test runs"
                label="the shell hook commands"
                lines={[
                  "sudo mkdir -p /usr/local/bin",
                  "sudo ln -sf /Applications/Kairo.app/Contents/Resources/bin/kairo /usr/local/bin/kairo",
                  `echo 'eval "$(kairo shell-init zsh)"' >> ~/.zshrc`,
                ]}
              />
            </div>
          </div>
        </section>
      </main>
      <SiteFooter />
    </>
  )
}
