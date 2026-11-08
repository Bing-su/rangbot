<script lang="ts" module>
  // The final cn call merges conflicts, so variants do not need another Tailwind merger.
  import { tv, type VariantProps } from "tailwind-variants/lite";

  export const tabsListVariants = tv({
    base: "rounded-lg p-[3px] data-horizontal:h-9 data-[variant=line]:rounded-none group/tabs-list inline-flex w-fit items-center justify-center text-muted-foreground data-vertical:h-fit data-vertical:flex-col",
    variants: {
      variant: {
        default: "bg-muted",
        line: "gap-1 bg-transparent",
      },
    },
    defaultVariants: {
      variant: "default",
    },
  });

  export type TabsListVariant = VariantProps<typeof tabsListVariants>["variant"];
</script>

<script lang="ts">
  import { cn } from "$lib/shadcn/utils.js";
  import { Tabs as TabsPrimitive } from "bits-ui";

  let {
    ref = $bindable(null),
    variant = "default",
    class: className,
    ...restProps
  }: TabsPrimitive.ListProps & {
    variant?: TabsListVariant;
  } = $props();
</script>

<TabsPrimitive.List
  bind:ref
  data-slot="tabs-list"
  data-variant={variant}
  class={cn(tabsListVariants({ variant }), className)}
  {...restProps}
/>
