import { cn } from "cn"

export type FlapTone = "dim" | "held" | "now" | "done" | "failed" | "faint"

const tones: Record<FlapTone, string> = {
  dim: "text-steel-300",
  faint: "text-steel-400",
  held: "text-amber-400",
  now: "bg-amber-400 text-steel-950",
  done: "text-green-400",
  failed: "text-red-400",
}

/** A split-flap tile: the board's one dark atom, the same on the page and in the notch. */
export function Flap({
  tone = "dim",
  className,
  children,
}: {
  tone?: FlapTone
  className?: string
  children: React.ReactNode
}) {
  return (
    <span
      className={cn(
        "flap inline-flex h-6 w-[5.75rem] shrink-0 items-center justify-center rounded-flap bg-flap-well px-1.5",
        tones[tone],
        className
      )}
    >
      {children}
    </span>
  )
}
