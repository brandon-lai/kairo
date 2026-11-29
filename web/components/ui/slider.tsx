import { Slider as SliderPrimitive } from "@base-ui/react/slider"
import { cn } from "cn"

function Slider({
  className,
  children,
  getAriaValueText,
  ...props
}: SliderPrimitive.Root.Props<number> &
  Pick<SliderPrimitive.Thumb.Props, "getAriaValueText">) {
  return (
    <SliderPrimitive.Root
      className={cn("w-full", className)}
      data-slot="slider"
      thumbAlignment="edge"
      {...props}
    >
      {children}
      <SliderPrimitive.Control className="relative flex h-11 w-full touch-none items-center select-none data-disabled:opacity-50">
        <SliderPrimitive.Track
          data-slot="slider-track"
          className="relative h-1.5 w-full grow overflow-hidden rounded-full bg-steel-200 select-none"
        >
          <SliderPrimitive.Indicator
            data-slot="slider-range"
            className="h-full bg-steel-950 select-none"
          />
        </SliderPrimitive.Track>
        <SliderPrimitive.Thumb
          data-slot="slider-thumb"
          getAriaValueText={getAriaValueText}
          className="relative block size-6 shrink-0 rounded-full border-2 border-steel-950 bg-steel-50 transition-[scale] duration-150 ease-out select-none after:absolute after:-inset-2.5 has-focus-visible:outline-2 has-focus-visible:outline-offset-2 has-focus-visible:outline-ring has-focus-visible:outline-solid motion-safe:data-dragging:scale-110"
        />
      </SliderPrimitive.Control>
    </SliderPrimitive.Root>
  )
}

const SliderLabel = SliderPrimitive.Label
const SliderValue = SliderPrimitive.Value

export { Slider, SliderLabel, SliderValue }
