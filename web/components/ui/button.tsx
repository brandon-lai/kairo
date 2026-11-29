import { Button as ButtonPrimitive } from "@base-ui/react/button"
import { cva, type VariantProps } from "class-variance-authority"
import { cn } from "cn"

const buttonVariants = cva(
  "group/button relative inline-flex shrink-0 items-center justify-center gap-2 rounded-control border border-transparent bg-clip-padding font-medium whitespace-nowrap transition-[background-color,color,box-shadow,scale] duration-150 ease-out outline-none select-none disabled:pointer-events-none disabled:opacity-50 motion-safe:not-disabled:not-data-disabled:not-aria-[haspopup]:active:scale-[0.96] data-disabled:pointer-events-none data-disabled:opacity-50 [&_svg]:pointer-events-none [&_svg]:shrink-0 [&_svg:not([class*='size-'])]:size-4.5",
  {
    variants: {
      variant: {
        default: "bg-primary text-primary-foreground hover:bg-primary-hover",
        secondary:
          "bg-secondary text-secondary-foreground hover:bg-secondary-hover",
        ghost: "text-foreground hover:bg-secondary aria-expanded:bg-secondary",
        link: "text-link underline decoration-steel-400 underline-offset-4 hover:decoration-steel-950",
        notch: "bg-notch-control text-on-notch hover:bg-notch-control-hover",
        "notch-primary": "bg-amber-400 text-steel-950 hover:bg-amber-300",
      },
      size: {
        default: "h-11 px-4.5 text-[17px]",
        // 36px to the eye, 44px to the pointer: the hit area extends past the fill.
        notch:
          "h-9 px-3 text-[15px] after:absolute after:inset-x-0 after:-inset-y-1",
        icon: "size-11",
      },
    },
    defaultVariants: {
      variant: "default",
      size: "default",
    },
  }
)

function Button({
  className,
  variant = "default",
  size = "default",
  ...props
}: ButtonPrimitive.Props & VariantProps<typeof buttonVariants>) {
  return (
    <ButtonPrimitive
      data-slot="button"
      className={cn(buttonVariants({ variant, size, className }))}
      {...props}
    />
  )
}

export { Button, buttonVariants }
