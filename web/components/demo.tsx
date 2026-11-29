"use client"

import { useDesk } from "@/components/desk"
import { Flap } from "@/components/flap"
import { Button } from "@/components/ui/button"
import { Slider, SliderLabel, SliderValue } from "@/components/ui/slider"
import { ToggleGroup, ToggleGroupItem } from "@/components/ui/toggle-group"
import { routeFlap, stateLabels, threads, timeLabel, why } from "@/lib/desk"
import { type Attention, clock } from "@/lib/triage"

const states = Object.keys(stateLabels) as Attention[]

// On a phone the title takes the full width under its flap and wait; from sm the
// three sit in one departures-board line.
const rowClass =
  "grid grid-cols-[auto_minmax(0,1fr)] items-start gap-x-4 gap-y-1.5 border-b border-steel-200 px-4 py-3.5 last:border-b-0 sm:grid-cols-[auto_minmax(0,1fr)_auto] sm:gap-y-0"
const rowText = "col-span-2 sm:col-span-1 sm:col-start-2 sm:row-start-1"
const rowTime =
  "time col-start-2 row-start-1 justify-self-end pt-0.5 text-muted-foreground sm:col-start-3"

/** One sentence for what the notch is doing right now. Shared by the hero and the demo. */
export function useHeadline() {
  const d = useDesk()
  const top = d.all.find(
    (r) => r.decision.outcome === "breakthrough" && !r.resolution
  )
  if (d.brief)
    return "Kairo is briefing you: everything it held, longest-blocked first."
  if (top)
    return `${top.thread.agent} can't wait, so Kairo breaks through. ${top.decision.why}.`
  if (d.summary.held === 1)
    return `Kairo is holding 1 item for your next break.`
  if (d.summary.held > 1)
    return `Kairo is holding ${d.summary.held} for your next break. The longest has waited ${d.summary.longest} min.`
  if (d.summary.asking > 0)
    return `${d.summary.asking} waiting on you now, asked quietly in the notch. The longest has waited ${d.summary.longest} min.`
  return "Nothing is waiting on you."
}

export function Demo() {
  const d = useDesk()
  const headline = useHeadline()
  const due = threads.filter((t) => t.arrivedAt > d.minute)

  return (
    <div className="grid gap-x-16 gap-y-10 lg:grid-cols-[minmax(0,5fr)_minmax(0,7fr)]">
      <div className="flex flex-col gap-8">
        <div>
          <h2 id="demo-title" className="text-headline">
            Your focus decides when you hear.
          </h2>
          <p className="mt-4 max-w-[46ch] text-[19px] text-muted-foreground">
            Six agents, one afternoon. Pick your state and drag the clock. Every
            route recomputes, and the notch at the top of this page shows what
            Kairo would show you.
          </p>
        </div>

        <div className="flex flex-col gap-2">
          <span id="state-label" className="text-[15px] font-medium">
            You are
          </span>
          <ToggleGroup
            aria-labelledby="state-label"
            value={[d.stretch]}
            onValueChange={(v) => v[0] && d.setStretch(v[0] as Attention)}
          >
            {states.map((s) => (
              <ToggleGroupItem key={s} value={s}>
                {stateLabels[s]}
              </ToggleGroupItem>
            ))}
          </ToggleGroup>
        </div>

        <Slider
          value={d.minute}
          min={0}
          max={30}
          step={1}
          onValueChange={(v) => d.setMinute(v as number)}
          getAriaValueText={(_, v) => clock(v)}
        >
          <div className="flex items-baseline justify-between">
            <SliderLabel className="text-[15px] font-medium">Clock</SliderLabel>
            <SliderValue className="time text-[17px]">
              {(_, values) => clock(values[0] ?? 0)}
            </SliderValue>
          </div>
        </Slider>

        <div className="flex flex-wrap items-center gap-3">
          <Button onClick={() => d.takeBreak("You just committed")}>
            Commit your work
          </Button>
          <Button variant="ghost" onClick={d.reset}>
            Start over
          </Button>
        </div>

        <p aria-live="polite" className="min-h-[3lh] text-[17px] text-pretty">
          {headline}
        </p>
      </div>

      <div>
        <div className="flex items-baseline justify-between gap-4 pb-3">
          <h3 className="font-display text-[22px] leading-tight font-semibold">
            Every agent at {clock(d.minute)}
          </h3>
          <span className="text-[15px] text-muted-foreground">Wait</span>
        </div>
        <ol
          aria-label={`Every agent at ${clock(d.minute)}`}
          className="rounded-panel bg-steel-50 shadow-border"
        >
          {d.all.map((r) => {
            const flap = routeFlap(r)
            return (
              <li key={r.thread.id} className={rowClass}>
                <Flap tone={flap.tone}>{flap.label}</Flap>
                <div className={rowText}>
                  <p className="leading-snug font-medium">{r.thread.title}</p>
                  <p className="mt-0.5 text-[15px] leading-snug text-muted-foreground">
                    {r.thread.agent} · {why(r, d.stretch, !!d.brief)}
                  </p>
                </div>
                <span className={rowTime}>{timeLabel(r)}</span>
              </li>
            )
          })}
          {due.map((t) => (
            <li key={t.id} className={rowClass}>
              <Flap tone="faint">Due</Flap>
              <div className={rowText}>
                <p className="leading-snug text-muted-foreground">{t.title}</p>
                <p className="mt-0.5 text-[15px] leading-snug text-muted-foreground">
                  {t.agent} · Not yet
                </p>
              </div>
              <span className={rowTime}>{clock(t.arrivedAt)}</span>
            </li>
          ))}
        </ol>
        <dl className="mt-5 grid gap-x-6 gap-y-2.5 text-[15px] text-muted-foreground sm:grid-cols-2">
          {legend.map(([flap, tone, text]) => (
            <div key={flap} className="flex items-center gap-3">
              <dt>
                <Flap tone={tone}>{flap}</Flap>
              </dt>
              <dd>{text}</dd>
            </div>
          ))}
        </dl>
      </div>
    </div>
  )
}

const legend: [string, "held" | "dim" | "now" | "done" | "failed", string][] = [
  ["Held", "held", "Waits for your next break"],
  ["Asking", "held", "Shown now, quietly in the notch"],
  ["Now", "now", "Breaks through: a deadline or max hold"],
  ["Briefing", "dim", "Low stakes; in the next briefing"],
  ["Answered", "done", "Kairo answered, with undo"],
  ["On a guess", "dim", "The agent went ahead; confirm later"],
  ["Glow", "dim", "Cheap and relevant; a soft light"],
  ["Failed", "failed", "A test or build run broke"],
]
