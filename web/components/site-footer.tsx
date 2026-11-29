import Link from "next/link"

import { site } from "@/lib/design"

export function SiteFooter() {
  return (
    <footer className="border-t border-steel-200">
      <div className="mx-auto flex max-w-[1180px] flex-col gap-4 px-5 py-10 text-[15px] text-muted-foreground sm:flex-row sm:items-center sm:justify-between sm:px-8">
        <p>
          Kairo is open source under the MIT licence. It runs on your Mac and
          has no server.
        </p>
        <ul className="flex flex-wrap gap-x-5 gap-y-1">
          <li>
            <Link
              href="/docs"
              className="prose-link inline-flex min-h-11 items-center"
            >
              Docs
            </Link>
          </li>
          <li>
            <a
              href={site.repo}
              className="prose-link inline-flex min-h-11 items-center"
            >
              Source on GitHub
            </a>
          </li>
          <li>
            <a
              href={`${site.repo}/blob/main/DESIGN.md`}
              className="prose-link inline-flex min-h-11 items-center"
            >
              Design notes
            </a>
          </li>
        </ul>
      </div>
    </footer>
  )
}
