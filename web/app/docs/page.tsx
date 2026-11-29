import type { Metadata } from "next"
import Link from "next/link"

import { CodeBlock } from "@/components/code-block"
import { Flap, type FlapTone } from "@/components/flap"
import { SiteFooter } from "@/components/site-footer"
import { site } from "@/lib/design"

export const metadata: Metadata = {
  title: "Docs",
  description:
    "Install Kairo, connect your agents, and see exactly how it decides when you hear from them: routes, breakpoints, rules, autonomy and privacy.",
}

const contents = [
  ["install", "Install"],
  ["permissions", "Permissions"],
  ["connect", "Connect your agents"],
  ["decide", "How Kairo decides"],
  ["breakpoints", "Breakpoints"],
  ["rules", "Rules"],
  ["autonomy", "Autonomy"],
  ["shadow", "Shadow mode"],
  ["privacy", "Privacy"],
  ["cli", "Command line"],
  ["limits", "Limits"],
]

const routes: [string, FlapTone, string][] = [
  [
    "Working",
    "faint",
    "Tracked. The agent is busy and nothing needs you, so the notch stays dark.",
  ],
  [
    "Held",
    "held",
    "Waits for your next break. The notch's wings show the longest wait and how many are held.",
  ],
  [
    "Asking",
    "held",
    "Shown now, as a quiet card in the notch. Kairo does this when you're between tasks, or when the question is about the repo you're in.",
  ],
  [
    "Briefing",
    "dim",
    "Low stakes, and you're busy. It goes in the next briefing.",
  ],
  [
    "Glow",
    "dim",
    "Low stakes and you're free. A soft amber line under the notch, there when you glance up.",
  ],
  [
    "Now",
    "now",
    "Breaks through, even in deep focus: a deadline within 10 minutes, or a blocked agent past your 25 minute max hold.",
  ],
]

const cli: [string, string][] = [
  ["kairo status", "What every agent is doing and what waits on you."],
  [
    "kairo install [claude-code|codex|all] [--dry-run]",
    "Connect agents. --dry-run prints what would change.",
  ],
  [
    "kairo uninstall [claude-code|codex|all]",
    "Disconnect, restoring each file from its backup.",
  ],
  [
    "kairo shell-init [zsh|bash]",
    "Print the shell hook that marks commits and test runs as breaks.",
  ],
  [
    "kairo demo [--day] [--fast]",
    "Play the 90-second demo, or a whole day, on a throwaway desk.",
  ],
  [
    "kairo brief · kairo close",
    "Take your break now and open the briefing, or close it.",
  ],
  ["kairo approve|deny <id> [reason]", "Answer a permission request."],
  [
    "kairo answer <id> TEXT",
    "Answer a question. Also confirm, correct, later, terminal, dismiss and undo.",
  ],
  [
    "kairo feedback good_timing|too_early|should_have_told_me",
    "Tell Kairo how a delivery's timing felt.",
  ],
  [
    "kairo report --agent NAME --status S --title TEXT",
    "Report status from any agent or script.",
  ],
  [
    'kairo ask "QUESTION" [--guess G] [--blocked] [--deadline 5pm]',
    "Ask through Kairo. Prints the answer, proceed_on_guess, or wait.",
  ],
  ["kairo mcp", "The MCP server, with report_status and ask."],
  [
    "kairo mode shadow|live",
    "Switch between watching only and holding for real.",
  ],
  [
    "kairo pause [MINUTES] · kairo resume",
    "Stop holding for a while, then start again.",
  ],
  [
    "kairo attention <state>|auto",
    "Override your detected state, or go back to the signals.",
  ],
  ["kairo breakpoint [NAME]", "Mark a break by hand."],
  ["kairo rules [list] | add ACTION … | remove ID", "Manage rules."],
  [
    "kairo promote --agent NAME --question_type TYPE",
    "Move one kind of question up the autonomy ladder.",
  ],
  [
    "kairo log · kairo metrics",
    "What Kairo did and why, and the success metrics from your log.",
  ],
  [
    'kairo draft "QUESTION" [--on-device]',
    "Try the drafter without a running Kairo.",
  ],
]

function H2({ id, children }: { id: string; children: React.ReactNode }) {
  return (
    <h2
      id={id}
      className="mt-20 scroll-mt-20 font-display text-[34px] leading-tight font-semibold first:mt-0"
    >
      {children}
    </h2>
  )
}

function P({ children }: { children: React.ReactNode }) {
  return <p className="mt-4">{children}</p>
}

function C({ children }: { children: React.ReactNode }) {
  return (
    <code className="rounded-flap bg-steel-150 px-1 py-0.5 font-mono text-[0.88em] whitespace-nowrap">
      {children}
    </code>
  )
}

export default function Docs() {
  return (
    <>
      <main
        id="main"
        className="mx-auto max-w-[1180px] px-5 pt-24 pb-20 sm:px-8 lg:pt-32 lg:pb-32"
      >
        <div className="lg:grid lg:grid-cols-[13rem_minmax(0,1fr)] lg:gap-16">
          <nav aria-label="On this page" className="mb-12 lg:mb-0">
            <div className="lg:sticky lg:top-20">
              <p className="font-display text-[20px] font-semibold">
                On this page
              </p>
              <ol className="mt-2 grid grid-cols-2 gap-x-4 sm:grid-cols-3 lg:grid-cols-1">
                {contents.map(([id, label]) => (
                  <li key={id}>
                    <a
                      href={`#${id}`}
                      className="flex min-h-11 items-center text-muted-foreground transition-colors duration-150 ease-out hover:text-foreground"
                    >
                      {label}
                    </a>
                  </li>
                ))}
              </ol>
            </div>
          </nav>

          <article className="max-w-[68ch]">
            <h1 className="text-headline">How Kairo works</h1>
            <p className="mt-4 text-[19px] text-muted-foreground">
              Install it, connect your agents, and see exactly how it decides
              when you hear from them.
            </p>

            <div className="mt-16">
              <H2 id="install">Install</H2>
              <P>
                There&apos;s no signed download yet, so Kairo builds from
                source. You need macOS 14 or later and the Swift 6 toolchain
                that comes with Xcode 16 or later.
              </P>
              <div className="mt-5">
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
              </div>
              <P>
                <C>bundle.sh</C> signs with your Developer ID or Apple
                Development certificate if you have one, and ad hoc if you
                don&apos;t. To use the <C>kairo</C> command in your shell, link
                it onto your path:
              </P>
              <div className="mt-5">
                <CodeBlock
                  title="Put kairo on your path"
                  label="the link command"
                  lines={[
                    "sudo mkdir -p /usr/local/bin",
                    "sudo ln -sf /Applications/Kairo.app/Contents/Resources/bin/kairo /usr/local/bin/kairo",
                  ]}
                />
              </div>
              <P>
                Kairo lives in the notch and the menu bar. On a display without
                a notch it sits as a small pill in the top-right corner instead.
                To see it work before connecting anything, run <C>kairo demo</C>
                .
              </P>

              <H2 id="permissions">Permissions</H2>
              <P>
                Kairo asks for two permissions on first launch, and works
                without either.
              </P>
              <ul className="mt-4 list-disc space-y-2 pl-5">
                <li>
                  <strong className="font-medium">Accessibility</strong>, to
                  read window titles, so it knows which repo you&apos;re in.
                  Only in editors, terminals and design tools.
                </li>
                <li>
                  <strong className="font-medium">Calendar</strong>, so a
                  meeting counts as a meeting before the call starts. Event
                  details stay on your Mac.
                </li>
              </ul>
              <P>
                Screen Recording is only needed if you turn on the screen read
                in Settings, which is off by default. Kairo checks whether
                another app is using the camera or microphone, to tell when
                you&apos;re on a call. It never turns either on.
              </P>

              <H2 id="connect">Connect your agents</H2>
              <P>
                Onboarding connects Claude Code and Codex for you, and keeps a
                backup of every file it changes. You can do the same from a
                terminal:
              </P>
              <div className="mt-5">
                <CodeBlock
                  title="Connect"
                  label="the install command"
                  lines={["kairo install all"]}
                />
              </div>
              <P>
                For Claude Code, that adds hooks to{" "}
                <C>~/.claude/settings.json</C>: session start and end,
                permission requests, notifications and stop. A permission
                request waits on Kairo for up to 30 minutes, so the agent stays
                paused instead of failing. For Codex it writes <C>hooks.json</C>{" "}
                and an MCP entry in <C>config.toml</C>. Codex asks you to trust
                new hooks once, with <C>/hooks</C>.
              </P>
              <P>
                Any other agent can talk to Kairo through its MCP server (
                <C>kairo mcp</C>, with the tools <C>report_status</C> and{" "}
                <C>ask</C>) or from a script. That&apos;s how a cowork agent or
                a messaging assistant like Instinct reports in:
              </P>
              <div className="mt-5">
                <CodeBlock
                  title="Any agent, any script"
                  label="the report and ask commands"
                  lines={[
                    "claude mcp add --scope user kairo -- kairo mcp",
                    'kairo report --agent Cowork --status done --title "Pricing draft is ready"',
                    'kairo ask "Book the 7:30pm table?" --agent Instinct --blocked --deadline 5pm',
                  ]}
                />
              </div>
              <P>
                An ask carries the question, the agent&apos;s best guess, and
                whether it&apos;s blocked. Kairo replies in one of three ways:
                an answer now, from a rule or your context;{" "}
                <C>proceed_on_guess</C>, so the agent keeps working and you
                confirm at the next break; or <C>wait</C>, and the question
                joins the queue.
              </P>

              <H2 id="decide">How Kairo decides</H2>
              <P>
                Every agent event becomes an item with a state: working, needs
                you, done or failed. Kairo weighs what it costs to wait (a
                blocked agent costs more than a finished report) against your
                state right now, and routes each item one of six ways. Every
                delivery says why.
              </P>
              <dl className="mt-6 border-t border-steel-200">
                {routes.map(([label, tone, text]) => (
                  <div
                    key={label}
                    className="grid grid-cols-[auto_minmax(0,1fr)] gap-x-4 border-b border-steel-200 py-3.5"
                  >
                    <dt className="pt-0.5">
                      <Flap tone={tone}>{label}</Flap>
                    </dt>
                    <dd>{text}</dd>
                  </div>
                ))}
              </dl>
              <P>
                Your state is one of deep focus, light work, between tasks, in a
                meeting or away. Deep focus starts after eight minutes of steady
                work without switching apps. In a meeting the notch goes silent,
                even for the one thing that breaks through, and stays out of
                screen shares. The 25 minute max hold and the 10 minute deadline
                lead are both in Settings, and so is the list of agents that may
                never interrupt you.
              </P>

              <H2 id="breakpoints">Breakpoints</H2>
              <P>
                Kairo releases what it held at the next natural break, as one
                briefing ordered by how long each agent has been blocked. A
                single held item comes as one card instead. These count as
                breaks:
              </P>
              <ul className="mt-4 list-disc space-y-2 pl-5">
                <li>A commit or a test run finishing, from the shell hook.</li>
                <li>
                  Switching apps after at least three minutes of steady work.
                </li>
                <li>Ninety seconds without typing.</li>
                <li>A meeting ending.</li>
                <li>Coming back after five minutes away.</li>
                <li>
                  Asking for it: Brief me now in the notch or the menu bar, or{" "}
                  <C>kairo brief</C>.
                </li>
              </ul>
              <P>
                After a break you count as between tasks for two minutes, so
                whatever arrives then reaches you right away. Tell Kairo when a
                delivery&apos;s timing was off, too early or too late, and it
                adjusts.
              </P>
              <div className="mt-5">
                <CodeBlock
                  title="Add the shell hook"
                  label="the shell hook command"
                  lines={[`echo 'eval "$(kairo shell-init zsh)"' >> ~/.zshrc`]}
                />
              </div>

              <H2 id="rules">Rules</H2>
              <P>
                Before going deep you can pre-answer routine questions. Matching
                items resolve without reaching you and show up in the briefing
                as handled. A rule matches on any mix of agent, repo, tool, a
                command category (tests, build, lint or read only) and a glob
                pattern.
              </P>
              <div className="mt-5">
                <CodeBlock
                  title="Approve test runs in one repo"
                  label="the rule command"
                  lines={[
                    "kairo rules add approve --category tests --repo web",
                  ]}
                />
              </div>
              <P>
                Actions are approve, deny, answer (with <C>--answer TEXT</C>),
                proceed on its guess, always hold, and save for the briefing. No
                rule approves a destructive action.
              </P>

              <H2 id="autonomy">Autonomy</H2>
              <P>
                Kairo earns the right to answer for you in steps, per agent and
                per kind of question:
              </P>
              <ol className="mt-4 list-decimal space-y-2 pl-5">
                <li>It times when you hear about things.</li>
                <li>It applies rules you wrote before going deep.</li>
                <li>It drafts answers you approve with one tap.</li>
                <li>
                  It answers on its own for kinds of question where you&apos;ve
                  accepted its drafts unchanged ten times in a row, and reports
                  each answer in the briefing, with undo.
                </li>
              </ol>
              <P>
                Answering on its own is off until you turn it on in Settings,
                and even then Kairo offers each step up in a briefing before
                taking it. Deleting data, spending money and messaging real
                people never go past drafts.
              </P>
              <P>
                Drafts come from Apple&apos;s on-device model, so nothing leaves
                your Mac. Add an Anthropic key in Settings and Claude writes
                them instead, from derived context only.
              </P>

              <H2 id="shadow">Shadow mode</H2>
              <P>
                Kairo starts in shadow mode. It changes nothing: your agents ask
                you the way they always have, and Kairo logs what it would have
                held, released and broken through. Settings shows that log, and{" "}
                <C>kairo metrics</C> sets your baselines from it. Switch to live
                with <C>kairo mode live</C> when the log looks right.
              </P>

              <H2 id="privacy">Privacy</H2>
              <ul className="mt-4 list-disc space-y-2 pl-5">
                <li>
                  Kairo keeps derived state, a line like “deep focus, editor,
                  api”, and never a screenshot history.
                </li>
                <li>
                  The screen read is off by default. When it&apos;s on, Kairo
                  reads the front window at most once a minute, recognises the
                  text on your Mac, reduces it to one line and discards the
                  capture. The menu bar icon becomes an eye while it reads.
                </li>
                <li>
                  Window titles are read only in editors, terminals and design
                  tools. Messages, Mail, Health, WhatsApp, Slack, Telegram and
                  1Password are excluded from the start.
                </li>
                <li>
                  If you add a key, Claude sees the question, the agent&apos;s
                  guess, your rules, your past answers to similar questions, the
                  repo name and the one-line state. Never the screen.
                </li>
                <li>
                  History lives in Application Support on your Mac. There&apos;s
                  no account and no server.
                </li>
              </ul>

              <H2 id="cli">Command line</H2>
              <P>
                Everything in the notch is also a command. <C>kairo help</C>{" "}
                prints the full list.
              </P>
              <dl className="mt-6 border-t border-steel-200">
                {cli.map(([cmd, text]) => (
                  <div key={cmd} className="border-b border-steel-200 py-3">
                    <dt className="font-mono text-[14px] break-words">{cmd}</dt>
                    <dd className="mt-1 text-muted-foreground">{text}</dd>
                  </div>
                ))}
              </dl>

              <H2 id="limits">Limits</H2>
              <ul className="mt-4 list-disc space-y-2 pl-5">
                <li>
                  macOS has no public API for other apps&apos; notifications, so
                  Kairo can&apos;t filter them. Agents report to Kairo instead.
                </li>
                <li>
                  macOS has no public API for Focus modes either, so Kairo works
                  out your state from its own signals.
                </li>
                <li>
                  Instinct and other messaging assistants connect through the
                  CLI or MCP; there&apos;s no direct iMessage integration. There
                  are no phone notifications yet.
                </li>
                <li>
                  Kairo doesn&apos;t start agents, record your screen, or run on
                  iOS.
                </li>
              </ul>
              <P>
                Something missing?{" "}
                <a href={`${site.repo}/issues`} className="prose-link">
                  Open an issue
                </a>{" "}
                or go back to the{" "}
                <Link href="/" className="prose-link">
                  overview
                </Link>
                .
              </P>
            </div>
          </article>
        </div>
      </main>
      <SiteFooter />
    </>
  )
}
