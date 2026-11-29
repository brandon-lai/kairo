import { ImageResponse } from "next/og"

import { hex } from "@/lib/design"

export const size = { width: 180, height: 180 }
export const contentType = "image/png"

// Full bleed: iOS rounds the corners itself. Same motif as the app icon and favicon.
export default function AppleIcon() {
  return new ImageResponse(
    <div
      style={{
        width: "100%",
        height: "100%",
        display: "flex",
        justifyContent: "center",
        background: `linear-gradient(${hex.steel700}, ${hex.steel850})`,
      }}
    >
      <div
        style={{
          width: 124,
          height: 62,
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          padding: "0 22px 0 22px",
          background: hex.steel950,
          borderBottomLeftRadius: 26,
          borderBottomRightRadius: 26,
        }}
      >
        <div
          style={{
            width: 30,
            height: 10,
            borderRadius: 5,
            background: hex.steel600,
          }}
        />
        <div
          style={{
            width: 22,
            height: 22,
            borderRadius: 11,
            background: hex.amber400,
          }}
        />
      </div>
    </div>,
    size
  )
}
