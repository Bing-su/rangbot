<script lang="ts">
  import {
    buttonVariants,
    type ButtonVariant,
    type ButtonSize,
  } from "$lib/shadcn/components/ui/button/index.js";
  import { cn } from "$lib/shadcn/utils.js";
  import { AlertDialog as AlertDialogPrimitive } from "bits-ui";

  let {
    ref = $bindable(null),
    class: className,
    variant = "outline",
    size = "default",
    ...restProps
  }: AlertDialogPrimitive.CancelProps & {
    variant?: ButtonVariant;
    size?: ButtonSize;
  } = $props();
</script>

<AlertDialogPrimitive.Cancel
  bind:ref
  data-slot="alert-dialog-cancel"
  class={cn(buttonVariants({ variant, size }), "", className)}
  {...restProps}
/>
