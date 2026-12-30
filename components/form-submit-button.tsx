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
  name,
  value,
  ...props
}: FormSubmitButtonProps) {
  const { pending, data } = useFormStatus();
  // With several submit buttons, only the one that was clicked is loading.
  const loading =
    pending && (name === undefined || value === undefined || data.get(name) === String(value));
  return (
    <Button
      {...props}
      type="submit"
      name={name}
      value={value}
      disabled={disabled || pending}
      loading={loading}
      className={cn("h-12 w-full", className)}
    >
      {loading ? pendingLabel : children}
    </Button>
  );
}
