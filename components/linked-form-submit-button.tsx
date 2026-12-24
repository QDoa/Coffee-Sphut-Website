"use client";

import { useEffect, useState } from "react";
import type { ComponentProps } from "react";
import { Button } from "@/components/ui/button";

/**
 * Clears the pending state if the action never resets the form. A throwing
 * action normally hands off to the route error boundary, but if it doesn't,
 * the button stays locked for up to this long.
 */
const PENDING_TIMEOUT_MS = 30_000;

interface LinkedFormSubmitButtonProps
  extends Omit<ComponentProps<typeof Button>, "form" | "type" | "loading"> {
  /** The `id` of the form this button submits via the `form` attribute. */
  formId: string;
  pendingLabel?: string;
}

/**
 * Submit button for a form it is not nested inside (linked with the `form`
 * attribute). `useFormStatus` only reads a parent form, so this tracks the
 * linked form's native events: pending starts on `submit` and ends on the
 * `reset` React dispatches once the form action completes.
 */
export function LinkedFormSubmitButton({
  formId,
  pendingLabel,
  children,
  ...props
}: LinkedFormSubmitButtonProps): React.JSX.Element {
  const [pending, setPending] = useState(false);

  useEffect(() => {
    const form = document.getElementById(formId);
    if (!(form instanceof HTMLFormElement)) return;

    let timeout: ReturnType<typeof setTimeout> | undefined;
    const handleSubmit = (): void => {
      setPending(true);
      clearTimeout(timeout);
      timeout = setTimeout(() => setPending(false), PENDING_TIMEOUT_MS);
    };
    const handleReset = (): void => {
      clearTimeout(timeout);
      setPending(false);
    };

    form.addEventListener("submit", handleSubmit);
    form.addEventListener("reset", handleReset);
    return () => {
      clearTimeout(timeout);
      setPending(false);
      form.removeEventListener("submit", handleSubmit);
      form.removeEventListener("reset", handleReset);
    };
  }, [formId]);

  return (
    <Button {...props} form={formId} type="submit" loading={pending}>
      {pending && pendingLabel ? pendingLabel : children}
    </Button>
  );
}
