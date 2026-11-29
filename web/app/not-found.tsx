import type { Metadata } from "next"
import Link from "next/link"

import { Flap } from "@/components/flap"
import { SiteFooter } from "@/components/site-footer"
import { buttonVariants } from "@/components/ui/button"

export const metadata: Metadata = {
  title: "Not found",
}

export default function NotFound() {
  return (
    <>
      <main
        id="main"
        className="mx-auto max-w-[1180px] px-5 pt-32 pb-24 sm:px-8 lg:pt-44 lg:pb-40"
      >
        <div className="max-w-[38rem]">
          <h1 className="text-headline">This page isn&apos;t on the board.</h1>
          <p className="mt-4 max-w-[44ch] text-[19px] text-muted-foreground">
            The link may be old, or mistyped. Nothing is waiting on you here.
          </p>
          <ol
            aria-label="The board"
            className="mt-10 rounded-panel bg-steel-50 shadow-border"
          >
            <li className="grid grid-cols-[auto_minmax(0,1fr)] items-start gap-x-4 px-4 py-3.5">
              <Flap tone="faint">Not found</Flap>
              <div>
                <p className="leading-snug font-medium">
                  No agent has anything at this address
                </p>
                <p className="mt-0.5 text-[15px] leading-snug text-muted-foreground">
                  Kairo · Checked just now
                </p>
              </div>
            </li>
          </ol>
          <div className="mt-8 flex flex-wrap gap-3">
            <Link href="/" className={buttonVariants()}>
              Back to the overview
            </Link>
            <Link
              href="/docs"
              className={buttonVariants({ variant: "secondary" })}
            >
              Read the docs
            </Link>
          </div>
        </div>
      </main>
      <SiteFooter />
    </>
  )
}
