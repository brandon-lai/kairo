import Link from "next/link"

import { Notch } from "@/components/notch"
import { site } from "@/lib/design"

/** The page is the screen: a 44px menu bar with the notch hanging from its centre. */
export function SiteHeader() {
  return (
    <header className="fixed inset-x-0 top-0 z-40 grid h-11 grid-cols-[1fr_auto_1fr] items-stretch border-b border-steel-200 bg-steel-100 px-2 sm:px-4">
      <Link
        href="/"
        className="flex items-center justify-self-start rounded-control px-2 font-display text-[21px] leading-none font-semibold"
      >
        Kairo
      </Link>
      <Notch />
      <nav aria-label="Site" className="flex items-stretch justify-self-end">
        <Link href="/docs" className="nav-link">
          Docs
        </Link>
        <a href={site.repo} className="nav-link max-sm:hidden">
          GitHub
        </a>
      </nav>
    </header>
  )
}
