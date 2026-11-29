"use client"

import { useDesk } from "@/components/desk"
import { Button } from "@/components/ui/button"

/** The line under the hairline that drops from the notch: what Kairo is doing up there. */
export function HeroStatus() {
  const d = useDesk()
  const top = d.all.find(
    (r) => r.decision.outcome === "breakthrough" && !r.resolution
  )
  let text = "Up there: nothing is waiting on you."
  if (d.brief) text = "Up there: your briefing is open."
  else if (top) text = `Up there: ${top.thread.agent} is breaking through.`
  else if (d.summary.held > 0)
    text = `Up there: Kairo is holding ${d.summary.held} for your next break.`
  else if (d.summary.asking > 0)
    text = `Up there: ${d.summary.asking} waiting on you now.`
  return <p className="text-[16px] text-muted-foreground">{text}</p>
}

export function OpenNotch() {
  const d = useDesk()
  return (
    <Button variant="secondary" onClick={() => d.setNotchOpen(true)}>
      Open the notch
    </Button>
  )
}
