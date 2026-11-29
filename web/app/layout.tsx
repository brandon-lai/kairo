import type { Metadata, Viewport } from "next"
import { Barlow, Barlow_Condensed } from "next/font/google"

import "./globals.css"
import { DeskProvider } from "@/components/desk"
import { SiteHeader } from "@/components/site-header"
import { site } from "@/lib/design"

const barlow = Barlow({
  subsets: ["latin"],
  weight: ["400", "500", "600"],
  variable: "--font-barlow",
})

const barlowCondensed = Barlow_Condensed({
  subsets: ["latin"],
  weight: ["500", "600"],
  variable: "--font-barlow-condensed",
})

export const metadata: Metadata = {
  metadataBase: new URL(
    process.env.VERCEL_PROJECT_PRODUCTION_URL
      ? `https://${process.env.VERCEL_PROJECT_PRODUCTION_URL}`
      : "http://localhost:3000"
  ),
  title: { default: site.title, template: "%s | Kairo" },
  description: site.description,
  applicationName: site.name,
  openGraph: {
    type: "website",
    siteName: site.name,
    title: site.title,
    description: site.description,
  },
  twitter: {
    card: "summary_large_image",
    title: site.title,
    description: site.description,
  },
}

export const viewport: Viewport = {
  themeColor: "#f7f9fc",
  colorScheme: "light",
}

export default function RootLayout({
  children,
}: Readonly<{ children: React.ReactNode }>) {
  return (
    <html
      lang="en"
      className={`${barlow.variable} ${barlowCondensed.variable}`}
    >
      <body>
        <a
          href="#main"
          className="fixed top-1 left-1 z-50 -translate-y-16 rounded-control bg-primary px-4 py-2.5 text-primary-foreground focus-visible:translate-y-0"
        >
          Skip to content
        </a>
        <DeskProvider>
          <SiteHeader />
          {children}
        </DeskProvider>
      </body>
    </html>
  )
}
