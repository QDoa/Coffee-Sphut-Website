"use client";

import {
  createContext,
  startTransition,
  useActionState,
  useContext,
  useEffect,
  useId,
  useRef,
  useTransition,
  type FormEvent,
  type ReactNode,
} from "react";
import { unstable_rethrow, useRouter } from "next/navigation";
import { toast } from "sonner";
import type { AdminSaveAction } from "@/lib/admin/save-result";
import { cn } from "@/lib/utils";

interface AdminFormProps {
  action: AdminSaveAction;
  /** The record being edited, or null when creating one. */
  recordId: string | null;
  /** List route; a new record moves to `${basePath}/${id}` once saved. */
  basePath: string;
  /** Used in the confirmation, e.g. "Café" gives "Café saved". */
  recordLabel: string;
  children: ReactNode;
  className?: string;
}

interface SaveState {
  /** Set once the record exists, including after a partly failed create. */
  id: string | null;
  error: string | null;
  /** Number of successful saves while this form has been open. */
  saves: number;
}

const SaveCountContext = createContext(0);

/** Lets stateful fields drop their pre-save bookkeeping after a save. */
export function useAdminFormSaveCount(): number {
  return useContext(SaveCountContext);
}

export function AdminForm({
  action,
  recordId,
  basePath,
  recordLabel,
  children,
  className,
}: AdminFormProps): React.JSX.Element {
  const router = useRouter();
  const errorId = useId();
  const errorRef = useRef<HTMLParagraphElement>(null);
  const submitterRef = useRef<HTMLElement | null>(null);
  const [opening, startOpening] = useTransition();

  const [state, formAction, saving] = useActionState(
    async (previous: SaveState, formData: FormData): Promise<SaveState> => {
      try {
        const result = await action(previous.id, formData);
        const id = result.id ?? previous.id;
        return result.error !== undefined
          ? { ...previous, id, error: result.error }
          : { id, error: null, saves: previous.saves + 1 };
      } catch (error) {
        // Redirects (e.g. an expired session) must still reach the router.
        unstable_rethrow(error);
        return {
          ...previous,
          error: "Could not save. Check your connection and try again. Your changes are still here.",
        };
      }
    },
    { id: recordId, error: null, saves: 0 },
  );
  const pending = saving || opening;

  useEffect(() => {
    if (state.error) errorRef.current?.focus();
  }, [state]);

  useEffect(() => {
    if (state.saves === 0) return;
    toast.success(`${recordLabel} saved`);
    if (recordId === null && state.id) {
      // Replace, so Back does not return to an empty "new" form.
      const href = `${basePath}/${state.id}`;
      startOpening(() => router.replace(href));
    } else {
      // Disabling the fieldset while saving drops focus from the save button.
      submitterRef.current?.focus({ preventScroll: true });
    }
    // Only a completed save should confirm or navigate.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [state.saves]);

  function handleSubmit(event: FormEvent<HTMLFormElement>): void {
    // React resets uncontrolled fields after a form action resolves. Dispatch
    // manually so the edits stay in place, whether or not the save succeeds.
    event.preventDefault();
    if (pending) return;
    const { submitter } = event.nativeEvent as SubmitEvent;
    submitterRef.current = submitter;
    const formData = new FormData(event.currentTarget, submitter);
    startTransition(() => formAction(formData));
  }

  return (
    <form
      action={formAction}
      onSubmit={handleSubmit}
      aria-busy={pending}
      aria-describedby={state.error ? errorId : undefined}
    >
      {state.error && (
        <p
          ref={errorRef}
          tabIndex={-1}
          id={errorId}
          role="alert"
          className="mb-6 rounded-xl border border-destructive/20 bg-destructive/10 p-4 text-sm text-destructive outline-none"
        >
          {state.error}
        </p>
      )}
      <SaveCountContext.Provider value={state.saves}>
        <fieldset disabled={pending} className={cn("min-w-0 space-y-6", className)}>
          {children}
        </fieldset>
      </SaveCountContext.Provider>
    </form>
  );
}
