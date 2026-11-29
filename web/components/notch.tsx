"use client"

import * as React from "react"
import { Popover } from "@base-ui/react/popover"
import { cn } from "cn"

import { useDesk } from "@/components/desk"
import { Flap } from "@/components/flap"
import { Button } from "@/components/ui/button"
import {
  type Row,
  actions,
  notchFlap,
  stateLabels,
  timeLabel,
  why,
} from "@/lib/desk"
import { clock, defaultSettings } from "@/lib/triage"

/** The notch hangs from the top edge of the page, the way it hangs from the top of a MacBook.
 *  Collapsed, its wings carry the longest wait and the held count; open, it drops the board. */
export function Notch() {
  const d = useDesk()
  const board = React.useRef<HTMLDivElement>(null)
  const { held, asking, longest } = d.summary
  const breakthrough = d.summary.breakthrough > 0
  // In a meeting the notch is silent, the way the app's is: no wings, no glow.
  const silent = d.stretch === "in_meeting"
  const glow =
    !silent && d.all.some((r) => r.decision.outcome === "glow" && !r.resolution)
  const wings = !silent && (held > 0 || asking > 0 || breakthrough)
  // The held dot warms from amber-600 to amber-400 as the longest wait nears max hold.
  const warmth = breakthrough
    ? 100
    : Math.round(Math.min(1, longest / defaultSettings.maxHoldMinutes) * 100)

  const label = silent
    ? "Kairo: silent while you're in a meeting. Open the board"
    : breakthrough
      ? "Kairo: one item can't wait. Open the board"
      : held > 0
        ? `Kairo: holding ${held} for your next break, longest ${longest} min. Open the board`
        : asking > 0
          ? `Kairo: ${asking} waiting on you now, longest ${longest} min. Open the board`
          : "Kairo: nothing is waiting on you. Open the board"

  return (
    <Popover.Root
      open={d.notchOpen}
      onOpenChange={(open) => d.setNotchOpen(open)}
    >
      <Popover.Trigger
        aria-label={label}
        className="group flex h-11 cursor-pointer items-stretch outline-none"
      >
        <span
          className={cn(
            "notch-fill flex items-center rounded-b-[12px] group-focus-visible:outline-2 group-focus-visible:outline-offset-2 group-focus-visible:outline-ring"
          )}
        >
          <span
            className={cn(
              "time w-11 text-center text-on-notch-dim",
              !wings && "hidden"
            )}
          >
            {longest > 0 ? `${longest}m` : ""}
          </span>
          <span className="relative h-full w-30 sm:w-42">
            {glow && !wings && (
              <span className="absolute inset-x-[29%] bottom-1.5 h-0.5 rounded-full bg-amber-600" />
            )}
          </span>
          <span
            className={cn(
              "flex w-11 items-center justify-center gap-1.5",
              !wings && "hidden"
            )}
          >
            <span
              className="size-2 rounded-full"
              style={{
                background: `color-mix(in oklch, var(--amber-400) ${warmth}%, var(--amber-600))`,
              }}
            />
            <span className="time text-on-notch">
              {held + asking + d.summary.breakthrough}
            </span>
          </span>
        </span>
      </Popover.Trigger>
      <Popover.Portal>
        <Popover.Positioner
          side="bottom"
          align="center"
          sideOffset={-44}
          collisionPadding={8}
          positionMethod="fixed"
          className="z-50"
        >
          <Popover.Popup
            // Focus the board itself, not its first button: one stray Enter shouldn't approve a migration.
            initialFocus={() => (d.openedBy === "you" ? board.current : false)}
            finalFocus={() =>
              d.openedBy === "kairo" ? false : (d.opener.current ?? true)
            }
            className="notch-scope notch-fill notch-drop w-[min(27.5rem,calc(100vw-1rem))] rounded-b-notch text-on-notch shadow-drop outline-none"
          >
            <Board ref={board} />
          </Popover.Popup>
        </Popover.Positioner>
      </Popover.Portal>
    </Popover.Root>
  )
}

function Board({ ref }: { ref: React.Ref<HTMLDivElement> }) {
  const d = useDesk()
  const briefing = !!d.brief
  const now = briefing ? "between_tasks" : d.stretch
  const top = d.board.find(
    (r) => r.decision.outcome === "breakthrough" && !r.resolution
  )

  let title: string
  let sub: string
  if (d.brief) {
    title = "While you were in flow"
    sub = `${d.brief.reason} · ${clock(d.brief.at)}`
  } else if (top) {
    title = `${top.thread.agent} can't wait`
    sub = top.decision.why
  } else if (d.summary.held > 0) {
    title = `Holding ${d.summary.held} for your next break`
    sub =
      d.stretch === "in_meeting"
        ? `Contents stay hidden until your meeting ends. The longest has waited ${d.summary.longest} min.`
        : `The longest has waited ${d.summary.longest} min. They open at your next break, longest first.`
  } else if (d.summary.asking > 0) {
    title = `${d.summary.asking} waiting on you`
    sub = `Asking now, quietly. The longest has waited ${d.summary.longest} min.`
  } else {
    title = "Nothing is waiting on you"
    sub = "Kairo will hold anything your agents need until your next break."
  }

  return (
    <div
      ref={ref}
      tabIndex={-1}
      className="max-h-[calc(100dvh-5rem)] overflow-y-auto overscroll-contain rounded-b-notch outline-none"
    >
      <div className="flex h-11 items-center justify-between px-4">
        <span className="time text-on-notch-faint">{clock(d.minute)}</span>
        <span className="time text-on-notch-faint">{stateLabels[now]}</span>
      </div>
      <div className="px-4 pt-1 pb-3">
        <Popover.Title className="font-display text-[24px] leading-tight font-semibold">
          {title}
        </Popover.Title>
        <Popover.Description className="mt-0.5 text-[15px] text-on-notch-dim">
          {sub}
        </Popover.Description>
      </div>
      {d.board.length > 0 ? (
        <ol className="mx-1.5 border-t border-notch-rule">
          {d.board.map((r) => (
            <NotchRow key={r.thread.id} row={r} briefing={briefing} />
          ))}
        </ol>
      ) : (
        <p className="mx-4 border-t border-notch-rule py-4 text-[15px] text-on-notch-dim">
          Your agents are working.
        </p>
      )}
      {/* Pinned and always there, so the way out never scrolls off. On a phone the board fills
          the screen, and it can open by itself on a breakthrough. */}
      <div className="sticky bottom-0 flex flex-wrap justify-end gap-2 border-t border-notch-rule bg-notch px-4 py-3">
        {briefing ? (
          <Button variant="notch" size="notch" onClick={d.closeBriefing}>
            Close briefing
          </Button>
        ) : (
          <>
            <Popover.Close render={<Button variant="notch" size="notch" />}>
              Close
            </Popover.Close>
            {d.stretch !== "between_tasks" && d.summary.waiting > 0 && (
              <Button
                variant="notch"
                size="notch"
                onClick={() => d.takeBreak("You asked for it")}
              >
                Brief me now
              </Button>
            )}
          </>
        )}
      </div>
    </div>
  )
}

function NotchRow({ row: r, briefing }: { row: Row; briefing: boolean }) {
  const d = useDesk()
  const flap = notchFlap(r)
  const hidden = !briefing && d.stretch === "in_meeting"
  const ask = r.thread.ask
  const open = !r.resolution
  const blocking = r.decision.cost === "high" && r.thread.state === "needs_you"

  return (
    <li className="grid grid-cols-[auto_minmax(0,1fr)_auto] items-start gap-x-3 border-b border-notch-rule px-2.5 py-3 last:border-b-0">
      <Flap tone={flap.tone}>{flap.label}</Flap>
      <div>
        <p className="text-[15px] leading-snug font-medium text-on-notch">
          {hidden ? r.thread.agent : r.thread.title}
        </p>
        {/* A reason can name a file or a guess, so in a meeting the row shows only who is waiting. */}
        {!hidden && (
          <p className="mt-0.5 text-[14px] leading-snug text-on-notch-dim">
            {r.thread.agent} · {why(r, d.stretch, briefing)}
          </p>
        )}
        {!hidden &&
          open &&
          r.decision.outcome === "answered" &&
          ask?.autonomous && (
            <p className="mt-1.5 text-[14px] leading-snug text-on-notch">
              Kairo answered “{ask.autonomous.answer}”
            </p>
          )}
        {!hidden &&
          open &&
          r.decision.outcome === "on_a_guess" &&
          ask?.bestGuess && (
            <p className="mt-1.5 text-[14px] leading-snug text-on-notch">
              Its guess: {ask.bestGuess}
            </p>
          )}
        {r.resolution && (
          <p className="mt-1.5 text-[14px] leading-snug text-on-notch-dim">
            {r.resolution.label} at {clock(r.resolution.at)}
          </p>
        )}
        {!hidden && open && (
          <div className="mt-2.5 flex flex-wrap gap-2">
            {r.decision.outcome === "answered" ? (
              <Button
                variant="notch"
                size="notch"
                onClick={() => d.undo(r.thread.id)}
              >
                Undo
              </Button>
            ) : (
              actions[r.thread.id]?.map((a) => (
                <Button
                  key={a.label}
                  variant={a.primary && blocking ? "notch-primary" : "notch"}
                  size="notch"
                  onClick={() => d.resolve(r.thread.id, a.done)}
                >
                  {a.label}
                </Button>
              ))
            )}
          </div>
        )}
      </div>
      <span className="time pt-0.5 text-on-notch-faint">{timeLabel(r)}</span>
    </li>
  )
}
