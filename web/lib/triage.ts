// A TypeScript port of KairoCore's Triage.decide and the arrival order in Desk.arrive
// (mac/Sources/KairoCore/Triage.swift, Desk.swift). Times are minutes on a demo clock.

export type Attention =
  "deep_focus" | "light_work" | "between_tasks" | "in_meeting" | "away"
export type ThreadState = "working" | "needs_you" | "done" | "failed"
export type Route =
  "tracked" | "hold" | "ask_now" | "briefing" | "glow" | "breakthrough"
export type Outcome = Route | "answered" | "on_a_guess"

export interface Settings {
  maxHoldMinutes: number
  breakthroughLeadMinutes: number
  quietAgents: string[]
}

export const defaultSettings: Settings = {
  maxHoldMinutes: 25,
  breakthroughLeadMinutes: 10,
  quietAgents: [],
}

export interface Ask {
  question: string
  blocked: boolean
  bestGuess?: string
  destructive?: boolean
  /** The agent and question type have climbed the autonomy ladder, and Kairo has a confident draft. */
  autonomous?: { answer: string; rationale: string }
}

export interface Thread {
  id: string
  agent: string
  kind: "coding" | "cowork" | "messaging"
  title: string
  state: ThreadState
  cwd?: string
  ask?: Ask
  arrivedAt: number
  deadlineAt?: number
}

export interface Context {
  repo?: string
}

export interface Decision {
  outcome: Outcome
  why: string
  cost: "low" | "high"
  relevant: boolean
}

export function clock(minute: number, start = 16 * 60 + 40): string {
  const t = Math.round(start + minute)
  const h24 = Math.floor(t / 60) % 24
  const m = ((t % 60) + 60) % 60
  const h = h24 % 12 === 0 ? 12 : h24 % 12
  const suffix = h24 < 12 ? "am" : "pm"
  return m === 0
    ? `${h}${suffix}`
    : `${h}:${String(m).padStart(2, "0")}${suffix}`
}

/** Waits read in whole minutes; under one minute they read as nothing (or "now"). */
export function minutes(m: number): string {
  const n = Math.floor(m)
  if (n < 1) return ""
  if (n < 60) return `${n} min`
  const h = Math.floor(n / 60)
  const r = n % 60
  return r === 0 ? `${h} h` : `${h} h ${r} min`
}

const repoName = (cwd?: string) => cwd?.split("/").filter(Boolean).pop()

export function awaitingYou(t: Thread) {
  return t.state === "needs_you"
}

export function cost(t: Thread, now: number): "low" | "high" {
  if (t.deadlineAt !== undefined && awaitingYou(t) && t.deadlineAt - now < 120)
    return "high"
  if (t.state === "failed") return "high"
  if (t.state === "needs_you") return (t.ask?.blocked ?? true) ? "high" : "low"
  return "low"
}

function isQuiet(t: Thread, s: Settings) {
  return s.quietAgents.some((q) => q === t.kind || q === t.agent)
}

export function triage(
  t: Thread,
  attention: Attention,
  ctx: Context,
  s: Settings,
  now: number
) {
  const c = cost(t, now)
  const relevant =
    !!t.cwd && !!ctx.repo && repoName(t.cwd) === repoName(ctx.repo)
  const d = (route: Route, why: string) => ({ route, why, cost: c, relevant })

  if (t.state === "working") return d("tracked", "Working")

  const deep = attention === "deep_focus" || attention === "in_meeting"
  const quiet = deep && isQuiet(t, s)
  const quietWhy = `${t.agent} can't interrupt ${attention === "in_meeting" ? "a meeting" : "deep focus"} (your setting)`

  // Deadlines always break through, even in a meeting (contents stay hidden there).
  if (t.deadlineAt !== undefined && awaitingYou(t)) {
    const left = t.deadlineAt - now
    if (left <= s.breakthroughLeadMinutes) {
      const when =
        left <= 0
          ? "Deadline passed"
          : `Deadline in ${minutes(left) || "under a minute"}`
      if (quiet) return d("hold", `${when}; ${quietWhy}`)
      return d("breakthrough", `${when}, at ${clock(t.deadlineAt)}`)
    }
  }
  const waited = now - t.arrivedAt
  if (c === "high" && awaitingYou(t) && waited >= s.maxHoldMinutes) {
    if (quiet) return d("hold", quietWhy)
    return d(
      "breakthrough",
      `Blocked ${minutes(waited)}, past your ${s.maxHoldMinutes} min max hold`
    )
  }

  if (attention === "in_meeting")
    return d(c === "high" ? "hold" : "briefing", "You're in a meeting")
  if (attention === "away")
    return d(c === "high" ? "hold" : "briefing", "You're away")

  // Relevance moves an item right: a question about the repo you're editing is cheap
  // to answer now, even in deep focus.
  const available = attention === "between_tasks" || relevant
  const busy =
    attention === "deep_focus" ? "You're in deep focus" : "You're working"
  const about = repoName(t.cwd)
    ? `It's about ${repoName(t.cwd)}, which you're in`
    : "It's about what you're doing"
  const reason =
    relevant && attention !== "between_tasks" ? about : "You're between tasks"
  if (c === "high" && !available) return d("hold", busy)
  if (c === "high" && quiet) return d("hold", quietWhy)
  if (c === "high") return d("ask_now", reason)
  if (!available) return d("briefing", busy)
  return d("glow", reason)
}

/** Desk.arrive: rules (none in this demo), then triage, then proceed-on-guess, then Kairo's own answer. */
export function decide(
  t: Thread,
  attention: Attention,
  ctx: Context,
  s: Settings,
  now: number
): Decision {
  const d = triage(t, attention, ctx, s, now)
  const a = t.ask
  if (
    a &&
    !a.blocked &&
    a.bestGuess &&
    !a.destructive &&
    (d.route === "hold" || d.route === "briefing")
  ) {
    return {
      outcome: "on_a_guess",
      why: `${d.why}; it went ahead on its guess`,
      cost: d.cost,
      relevant: d.relevant,
    }
  }
  if (a?.autonomous && !a.destructive && awaitingYou(t)) {
    return {
      outcome: "answered",
      why: a.autonomous.rationale,
      cost: d.cost,
      relevant: d.relevant,
    }
  }
  return { outcome: d.route, why: d.why, cost: d.cost, relevant: d.relevant }
}
