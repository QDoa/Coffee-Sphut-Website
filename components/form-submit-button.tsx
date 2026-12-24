"use client";

import type { ComponentProps } from "react";
import { useFormStatus } from "react-dom";
import { Button } from "@/components/ui/button";
import { cn } from "@/lib/utils";

interface FormSubmitButtonProps extends ComponentProps<typeof Button> {
  pendingLabel: string;
}

export function FormSubmitButton({
  children,
  pendingLabel,
  disabled,
  className,
  ...props
}: FormSubmitButtonProps) {
  const { pending } = useFormStatus();
  return (
    <Button
      {...props}
      type="submit"
      disabled={disabled}
      loading={pending}
      className={cn("h-12 w-full", className)}
    >
      {pending ? pendingLabel : children}
    </Button>
  );
}
