import { readFile } from "node:fs/promises"
import { join } from "node:path"

import { ImageResponse } from "next/og"

import { hex, site } from "@/lib/design"

export const alt =
  "Kairo's board dropped from a Mac notch at 4:51pm in deep focus: holding the users-table migration for 16 minutes and a dinner booking for 5, with an auth question already answered. Beside it: Stay in flow. Kairo has the rest."
export const size = { width: 1200, height: 630 }
export const contentType = "image/png"

const font = (weight: number) =>
  readFile(
    join(
      process.cwd(),
      `node_modules/@fontsource/barlow-condensed/files/barlow-condensed-latin-${weight}-normal.woff`
    )
  )

const rows = [
  {
    flap: "Held",
    tone: hex.amber400,
    title: "Apply the users-table migration?",
    line: "Session A · Blocked on you",
    time: "16m",
  },
  {
    flap: "Held",
    tone: hex.amber400,
    title: "Book the 7:30pm table at Nopa for four?",
    line: "Instinct · Blocked on you",
    time: "5m",
  },
  {
    flap: "Answered",
    tone: hex.green400,
    title: "Should /invoices use the v2 auth middleware?",
    line: "Kairo answered “Yes, use v2”",
    time: "9m",
  },
]

function Flare({ side }: { side: "left" | "right" }) {
  // The concave fillet where the notch meets the top edge, as in the app icon.
  const d = side === "left" ? "M0 0H16V16Q16 0 0 0Z" : "M16 0H0V16Q0 0 16 0Z"
  return (
    <svg
      width="16"
      height="16"
      viewBox="0 0 16 16"
      style={{ position: "absolute", top: 0, [side]: -16 }}
    >
      <path d={d} fill={hex.steel950} />
    </svg>
  )
}

export default async function OpenGraphImage() {
  const [medium, semibold] = await Promise.all([font(500), font(600)])

  return new ImageResponse(
    <div
      style={{
        width: "100%",
        height: "100%",
        display: "flex",
        position: "relative",
        background: hex.steel50,
        fontFamily: "Barlow Condensed",
        color: hex.steel950,
      }}
    >
      <div
        style={{
          position: "absolute",
          top: 0,
          left: 0,
          right: 0,
          height: 56,
          display: "flex",
          alignItems: "center",
          paddingLeft: 64,
          background: hex.steel100,
          borderBottom: `1px solid ${hex.steel200}`,
          fontSize: 30,
          fontWeight: 600,
        }}
      >
        {site.name}
      </div>

      <div
        style={{
          position: "absolute",
          left: 64,
          top: 56,
          bottom: 0,
          width: 560,
          display: "flex",
          flexDirection: "column",
          justifyContent: "center",
        }}
      >
        <div
          style={{
            display: "flex",
            flexDirection: "column",
            fontSize: 84,
            fontWeight: 600,
            lineHeight: 0.94,
          }}
        >
          <span>Stay in flow.</span>
          <span>Kairo has the rest.</span>
        </div>
        <div
          style={{
            marginTop: 28,
            fontSize: 32,
            fontWeight: 500,
            lineHeight: 1.2,
            color: hex.steel600,
          }}
        >
          The chief of staff for every agent you run, in your Mac&apos;s notch.
        </div>
      </div>

      <div
        style={{
          position: "absolute",
          top: 0,
          left: 676,
          width: 460,
          display: "flex",
          flexDirection: "column",
          background: hex.steel950,
          borderBottomLeftRadius: 32,
          borderBottomRightRadius: 32,
          padding: "0 14px 14px 14px",
        }}
      >
        <Flare side="left" />
        <Flare side="right" />
        <div
          style={{
            height: 56,
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            padding: "0 10px",
            fontSize: 22,
            fontWeight: 500,
            color: hex.steel300,
          }}
        >
          <span>4:51pm</span>
          <span>Deep focus</span>
        </div>
        <div
          style={{
            display: "flex",
            flexDirection: "column",
            padding: "6px 10px 14px 10px",
          }}
        >
          <span style={{ fontSize: 34, fontWeight: 600, color: hex.steel100 }}>
            Holding 2 for your next break
          </span>
          <span
            style={{
              marginTop: 4,
              fontSize: 22,
              fontWeight: 500,
              color: hex.steel300,
            }}
          >
            The longest has waited 16 min.
          </span>
        </div>
        {rows.map((r, n) => (
          <div
            key={r.title}
            style={{
              display: "flex",
              alignItems: "flex-start",
              padding: "16px 10px",
              borderTop: n === 0 ? "none" : `1px solid ${hex.steel850}`,
            }}
          >
            <div
              style={{
                width: 104,
                height: 30,
                flexShrink: 0,
                display: "flex",
                alignItems: "center",
                justifyContent: "center",
                borderRadius: 5,
                background: hex.steel900,
                color: r.tone,
                fontSize: 18,
                fontWeight: 600,
                letterSpacing: "0.04em",
                textTransform: "uppercase",
              }}
            >
              {r.flap}
            </div>
            <div
              style={{
                display: "flex",
                flexDirection: "column",
                flex: 1,
                minWidth: 0,
                marginLeft: 16,
                marginRight: 12,
              }}
            >
              <span
                style={{
                  fontSize: 24,
                  fontWeight: 600,
                  lineHeight: 1.15,
                  color: hex.steel100,
                }}
              >
                {r.title}
              </span>
              <span
                style={{
                  marginTop: 4,
                  fontSize: 20,
                  fontWeight: 500,
                  color: hex.steel300,
                }}
              >
                {r.line}
              </span>
            </div>
            <span
              style={{
                flexShrink: 0,
                fontSize: 22,
                fontWeight: 500,
                color: hex.steel300,
              }}
            >
              {r.time}
            </span>
          </div>
        ))}
        <div
          style={{
            display: "flex",
            justifyContent: "flex-end",
            padding: "6px 10px 0 10px",
          }}
        >
          <div
            style={{
              height: 44,
              display: "flex",
              alignItems: "center",
              padding: "0 18px",
              borderRadius: 8,
              background: hex.steel800,
              color: hex.steel100,
              fontSize: 22,
              fontWeight: 600,
            }}
          >
            Brief me now
          </div>
        </div>
      </div>
    </div>,
    {
      ...size,
      fonts: [
        {
          name: "Barlow Condensed",
          data: medium,
          weight: 500,
          style: "normal",
        },
        {
          name: "Barlow Condensed",
          data: semibold,
          weight: 600,
          style: "normal",
        },
      ],
    }
  )
}
