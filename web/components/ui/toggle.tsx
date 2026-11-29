"use client"

import { Toggle as TogglePrimitive } from "@base-ui/react/toggle"
import { cva, type VariantProps } from "class-variance-authority"
import { cn } from "cn"

const toggleVariants = cva(
  "group/toggle inline-flex items-center justify-center gap-1.5 rounded-control border border-transparent font-medium whitespace-nowrap transition-[background-color,color,border-color,scale] duration-150 ease-out outline-none select-none disabled:pointer-events-none disabled:opacity-50 motion-safe:not-disabled:not-data-disabled:active:scale-[0.96] [&_svg]:pointer-events-none [&_svg]:shrink-0 [&_svg:not([class*='size-'])]:size-4",
  {
    variants: {
      variant: {
        default:
          "text-muted-foreground hover:text-foreground data-pressed:border-steel-950 data-pressed:bg-steel-50 data-pressed:text-foreground",
      },
      size: {
        default: "h-11 min-w-11 px-3.5 text-[16px]",
      },
    },
    defaultVariants: {
      variant: "default",
      size: "default",
    },
  }
)

function Toggle({
  className,
  variant = "default",
  size = "default",
  ...props
}: TogglePrimitive.Props & VariantProps<typeof toggleVariants>) {
  return (
    <TogglePrimitive
      data-slot="toggle"
      className={cn(toggleVariants({ variant, size, className }))}
      {...props}
    />
  )
}

export { Toggle, toggleVariants }
