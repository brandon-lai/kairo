"use client"

import * as React from "react"

import {
  type Resolution,
  type Row,
  briefing,
  rows,
  startMinute,
  summary,
} from "@/lib/desk"
import type { Attention } from "@/lib/triage"

interface Desk {
  stretch: Attention
  minute: number
  /** When the open briefing was taken, and why. */
  brief?: { at: number; reason: string }
  notchOpen: boolean
  /** A breakthrough opens the notch without taking focus; you opening it does. */
  openedBy: "you" | "kairo"
  /** Where focus goes back to when the notch closes, if it wasn't opened from the notch. */
  opener: React.RefObject<HTMLElement | null>
  all: Row[]
  board: Row[]
  summary: ReturnType<typeof summary>
  setStretch: (a: Attention) => void
  setMinute: (m: number) => void
  takeBreak: (reason: string) => void
  closeBriefing: () => void
  setNotchOpen: (open: boolean) => void
  resolve: (id: string, label: string) => void
  undo: (id: string) => void
  reset: () => void
}

const DeskContext = React.createContext<Desk | null>(null)

export function useDesk() {
  const d = React.useContext(DeskContext)
  if (!d) throw new Error("useDesk outside DeskProvider")
  return d
}

export function DeskProvider({ children }: { children: React.ReactNode }) {
  const [stretch, setStretchState] = React.useState<Attention>("deep_focus")
  const [minute, setMinute] = React.useState(startMinute)
  const [brief, setBrief] = React.useState<{ at: number; reason: string }>()
  const [notchOpen, setNotchOpen] = React.useState(false)
  const [openedBy, setOpenedBy] = React.useState<"you" | "kairo">("you")
  const opener = React.useRef<HTMLElement | null>(null)
  const [resolved, setResolved] = React.useState<Record<string, Resolution>>({})
  const [undone, setUndone] = React.useState<Set<string>>(() => new Set())

  const now: Attention = brief ? "between_tasks" : stretch
  const all = React.useMemo(
    () => rows(stretch, now, minute, resolved, undone),
    [stretch, now, minute, resolved, undone]
  )
  const board = React.useMemo(() => briefing(all), [all])
  const sum = React.useMemo(() => summary(all), [all])

  // A breakthrough is the one thing that opens the notch on its own, the way the app does.
  // It opens without taking focus, so whatever you were dragging keeps working.
  const seen = React.useRef<Set<string>>(new Set())
  React.useEffect(() => {
    const ids = all
      .filter((r) => r.decision.outcome === "breakthrough" && !r.resolution)
      .map((r) => r.thread.id)
    const fresh = ids.filter((id) => !seen.current.has(id))
    seen.current = new Set(ids)
    // In a meeting the notch stays silent, even for a breakthrough.
    if (fresh.length && stretch !== "in_meeting") {
      opener.current = null
      setOpenedBy("kairo")
      setNotchOpen(true)
    }
  }, [all, stretch])

  const openFrom = (by: "you" | "kairo") => {
    const active = document.activeElement
    opener.current =
      active instanceof HTMLElement && active !== document.body ? active : null
    setOpenedBy(by)
    setNotchOpen(true)
  }

  const value: Desk = {
    stretch,
    minute,
    brief,
    notchOpen,
    openedBy,
    opener,
    all,
    board,
    summary: sum,
    setStretch: (a) => {
      setBrief(undefined)
      setStretchState(a)
    },
    setMinute: (m) => {
      setBrief(undefined)
      setMinute(m)
    },
    takeBreak: (reason) => {
      setBrief({ at: minute, reason })
      openFrom("you")
    },
    closeBriefing: () => {
      setBrief(undefined)
      setNotchOpen(false)
    },
    setNotchOpen: (open) => {
      if (open) openFrom("you")
      else {
        setNotchOpen(false)
        setBrief(undefined)
      }
    },
    resolve: (id, label) =>
      setResolved((r) => ({ ...r, [id]: { label, at: minute } })),
    undo: (id) => {
      setUndone((u) => new Set(u).add(id))
      setResolved((r) => {
        const next = { ...r }
        delete next[id]
        return next
      })
    },
    reset: () => {
      setStretchState("deep_focus")
      setMinute(startMinute)
      setBrief(undefined)
      setNotchOpen(false)
      setResolved({})
      setUndone(new Set())
      seen.current = new Set()
    },
  }

  return <DeskContext.Provider value={value}>{children}</DeskContext.Provider>
}
