import {
  type Attention,
  type Decision,
  type Outcome,
  type Thread,
  clock,
  decide,
  defaultSettings,
  minutes,
} from "@/lib/triage"

// The PRD's 90-second demo, plus the held migration from its walkthrough of a day, on a
// demo clock that starts at 4:40pm. Minute 0 is when you went deep on the v2 auth middleware.
export const context = { repo: "~/code/api", file: "auth_v2.ts" }

export const threads: Thread[] = [
  {
    id: "migrate",
    agent: "Session A",
    kind: "coding",
    title: "Apply the users-table migration?",
    state: "needs_you",
    cwd: "~/code/billing",
    ask: { question: "npx prisma migrate deploy", blocked: true },
    arrivedAt: -5,
  },
  {
    id: "auth",
    agent: "Session B",
    kind: "coding",
    title: "Should /invoices use the v2 auth middleware?",
    state: "needs_you",
    cwd: "~/code/api",
    ask: {
      question: "Should the new /invoices endpoint use the v2 auth middleware?",
      blocked: true,
      autonomous: {
        answer: "Yes, use v2",
        rationale:
          "You have auth_v2.ts open, and you let Kairo answer B's design questions",
      },
    },
    arrivedAt: 2,
  },
  {
    id: "scope",
    agent: "Cowork",
    kind: "cowork",
    title: "Which competitors should the pricing research cover?",
    state: "needs_you",
    ask: {
      question: "Which competitors should the pricing research cover?",
      blocked: false,
      bestGuess: "Linear, Height and Asana",
    },
    arrivedAt: 4,
  },
  {
    id: "dinner",
    agent: "Instinct",
    kind: "messaging",
    title: "Book the 7:30pm table at Nopa for four?",
    state: "needs_you",
    ask: {
      question: "Book the 7:30pm table at Nopa for four?",
      blocked: true,
      destructive: true,
    },
    arrivedAt: 6,
    deadlineAt: 24,
  },
  {
    id: "draft",
    agent: "Cowork",
    kind: "cowork",
    title: "Competitor pricing draft is ready",
    state: "done",
    arrivedAt: 9,
  },
  {
    id: "tests",
    agent: "Session C",
    kind: "coding",
    title: "Checkout tests failed three runs in a row",
    state: "failed",
    cwd: "~/code/web",
    arrivedAt: 12,
  },
]

export interface Resolution {
  label: string
  at: number
}

export interface Row {
  thread: Thread
  decision: Decision
  waited: number
  resolution?: Resolution
}

export const actions: Record<
  string,
  { label: string; done: string; primary?: boolean }[]
> = {
  migrate: [
    { label: "Allow", done: "Allowed", primary: true },
    { label: "Deny", done: "Denied" },
  ],
  dinner: [
    { label: "Book it", done: "Booked", primary: true },
    { label: "Not tonight", done: "Declined" },
  ],
  scope: [{ label: "Confirm", done: "Confirmed", primary: true }],
  tests: [{ label: "Dismiss", done: "Dismissed" }],
  draft: [{ label: "Dismiss", done: "Dismissed" }],
}

/** `stretch` is your state while the items arrived; `now` is your state at this minute
 *  (between tasks while a briefing is open). */
export function rows(
  stretch: Attention,
  now: Attention,
  minute: number,
  resolved: Record<string, Resolution>,
  undone: Set<string>
): Row[] {
  return threads
    .filter((t) => t.arrivedAt <= minute)
    .map((t) => {
      const thread =
        undone.has(t.id) && t.ask
          ? { ...t, ask: { ...t.ask, autonomous: undefined } }
          : t
      // Kairo answers or lets an agent go ahead once, when the ask arrives. Everything still
      // waiting is re-triaged as the clock runs, which is how max hold and deadlines break through.
      const atArrival = decide(
        thread,
        stretch,
        context,
        defaultSettings,
        t.arrivedAt
      )
      const sticky =
        atArrival.outcome === "answered" || atArrival.outcome === "on_a_guess"
      return {
        thread,
        decision: sticky
          ? atArrival
          : decide(thread, now, context, defaultSettings, minute),
        waited: minute - t.arrivedAt,
        resolution: resolved[t.id],
      }
    })
}

const order: Record<Outcome, number> = {
  breakthrough: 0,
  ask_now: 1,
  hold: 1,
  glow: 2,
  briefing: 2,
  on_a_guess: 3,
  answered: 4,
  tracked: 5,
}

/** The briefing: what needs you first, longest-blocked at the top, then guesses to confirm,
 *  then what Kairo answered, then what finished or failed. */
export function briefing(all: Row[]): Row[] {
  const rank = (r: Row) => {
    if (r.resolution) return 6
    if (r.thread.state === "done") return 5
    return order[r.decision.outcome]
  }
  return [...all]
    .filter((r) => r.decision.outcome !== "tracked")
    .sort((a, b) => rank(a) - rank(b) || b.waited - a.waited)
}

export const startMinute = 12

const stretchWords: Record<Attention, string> = {
  deep_focus: "you were in deep focus",
  light_work: "you were working",
  between_tasks: "you were between tasks",
  in_meeting: "you were in a meeting",
  away: "you were away",
}

/** The reason line under a row. In a briefing, released items say why they were held. */
export function why(r: Row, stretch: Attention, briefingOpen: boolean) {
  const released =
    r.decision.outcome === "ask_now" || r.decision.outcome === "glow"
  if (briefingOpen && stretch !== "between_tasks") {
    if (released) return `Held because ${stretchWords[stretch]}`
    if (r.decision.outcome === "on_a_guess")
      return `Went ahead on its guess because ${stretchWords[stretch]}`
  }
  return r.decision.why
}

export function summary(all: Row[]) {
  const open = all.filter((r) => !r.resolution)
  const count = (o: Outcome) =>
    open.filter((r) => r.decision.outcome === o).length
  // Held means route hold, as in Desk.presentation; ask-now items are shown now, not held.
  const held = count("hold")
  const asking = count("ask_now")
  const longest = Math.max(
    0,
    ...open
      .filter(
        (r) => r.decision.outcome === "hold" || r.decision.outcome === "ask_now"
      )
      .map((r) => r.waited)
  )
  return {
    held,
    asking,
    breakthrough: count("breakthrough"),
    glow: count("glow") + count("briefing"),
    longest,
    waiting: open.filter(
      (r) => r.thread.state === "needs_you" && r.decision.outcome !== "answered"
    ).length,
  }
}

export const stateLabels: Record<Attention, string> = {
  deep_focus: "Deep focus",
  light_work: "Light work",
  between_tasks: "Between tasks",
  in_meeting: "In a meeting",
  away: "Away",
}

export type Tone = "dim" | "faint" | "held" | "now" | "done" | "failed"

/** What a row is to you: the notch's flap. Amber only when it's blocking on you. */
export function notchFlap(r: Row): { label: string; tone: Tone } {
  if (r.resolution) return { label: r.resolution.label, tone: "faint" }
  const o = r.decision.outcome
  if (o === "breakthrough") return { label: "Now", tone: "now" }
  if (o === "answered") return { label: "Answered", tone: "done" }
  if (o === "on_a_guess") return { label: "On a guess", tone: "dim" }
  if (r.thread.state === "done") return { label: "Done", tone: "done" }
  if (r.thread.state === "failed") return { label: "Failed", tone: "failed" }
  // Low stakes keep their route's name, as in the legend, so "Asking" always means amber.
  if (o === "glow") return { label: "Glow", tone: "dim" }
  if (o === "briefing") return { label: "Briefing", tone: "dim" }
  return {
    label: o === "hold" ? "Held" : "Asking",
    tone: r.decision.cost === "high" ? "held" : "dim",
  }
}

/** Where Kairo routed it: the page board's flap, named after the six routes. A failed run says
 *  so instead, as it does in the notch, unless it is breaking through. */
export function routeFlap(r: Row): { label: string; tone: Tone } {
  if (r.resolution) return { label: r.resolution.label, tone: "faint" }
  if (r.thread.state === "failed" && r.decision.outcome !== "breakthrough")
    return { label: "Failed", tone: "failed" }
  const flaps: Record<Outcome, { label: string; tone: Tone }> = {
    tracked: { label: "Working", tone: "faint" },
    hold: { label: "Held", tone: "held" },
    ask_now: { label: "Asking", tone: "held" },
    briefing: { label: "Briefing", tone: "dim" },
    glow: { label: "Glow", tone: "dim" },
    breakthrough: { label: "Now", tone: "now" },
    answered: { label: "Answered", tone: "done" },
    on_a_guess: { label: "On a guess", tone: "dim" },
  }
  return flaps[r.decision.outcome]
}

/** The right-hand column: how long it has waited, or when you settled it. */
export function timeLabel(r: Row) {
  if (r.resolution) return clock(r.resolution.at)
  return minutes(r.waited) || "now"
}
