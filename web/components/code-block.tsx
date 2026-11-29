"use client"

import * as React from "react"
import { Check, Copy } from "lucide-react"

import { Button } from "@/components/ui/button"

/** A command you can copy. `lines` are shown with a prompt and copied without one. */
export function CodeBlock({
  lines,
  label,
  title = "Terminal",
}: {
  lines: string[]
  label: string
  title?: string
}) {
  const [copied, setCopied] = React.useState(false)
  const timer = React.useRef<ReturnType<typeof setTimeout>>(undefined)
  React.useEffect(() => () => clearTimeout(timer.current), [])

  const copy = async () => {
    try {
      await navigator.clipboard.writeText(lines.join("\n"))
      setCopied(true)
      clearTimeout(timer.current)
      timer.current = setTimeout(() => setCopied(false), 1500)
    } catch {
      setCopied(false)
    }
  }

  return (
    <div className="rounded-panel bg-steel-50 shadow-border">
      <div className="flex items-center justify-between border-b border-steel-200 pl-4">
        <span className="text-[15px] text-muted-foreground">{title}</span>
        <Button
          variant="ghost"
          onClick={copy}
          aria-label={copied ? undefined : `Copy ${label}`}
          className="min-w-26 rounded-none rounded-tr-panel px-3 text-[15px] text-muted-foreground hover:text-foreground"
        >
          {copied ? <Check strokeWidth={2} /> : <Copy strokeWidth={2} />}
          <span aria-live="polite">{copied ? "Copied" : "Copy"}</span>
        </Button>
      </div>
      <pre className="p-4 font-mono text-[14px] leading-relaxed">
        <code>
          {lines.map((l) => (
            // Long commands wrap with a hanging indent instead of hiding behind a sideways scroll.
            <span
              key={l}
              className="block pl-[2ch] -indent-[2ch] [overflow-wrap:anywhere] whitespace-pre-wrap"
            >
              <span aria-hidden className="text-muted-foreground select-none">
                ${" "}
              </span>
              {l}
            </span>
          ))}
        </code>
      </pre>
    </div>
  )
}
