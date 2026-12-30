"use client";

import { useState, type FocusEvent } from "react";
import { useAdminFormSaveCount } from "@/components/admin/admin-form";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import {
  normalizeSocialLink,
  SOCIAL_PLATFORMS,
  type SocialPlatform,
  type SocialPlatformKey,
} from "@/lib/admin/social-links";

interface SocialLinksFieldsProps {
  links: Partial<Record<SocialPlatformKey, string>>;
}

export function SocialLinksFields({ links }: SocialLinksFieldsProps): React.JSX.Element {
  const saveCount = useAdminFormSaveCount();
  return (
    <fieldset className="space-y-4 border-t pt-4">
      <legend className="sr-only">Social media links</legend>
      <div>
        <p aria-hidden="true" className="text-sm font-medium">Social media links</p>
        <p className="text-xs text-muted-foreground">
          Shown on the café in the mobile app. Leave a field blank to hide that link.
        </p>
      </div>
      <div className="grid gap-4 sm:grid-cols-2">
        {SOCIAL_PLATFORMS.map((platform) => {
          const savedUrl = links[platform.key] ?? "";
          // Reset after every save to show the stored URL, even when the typed
          // text normalizes to the link that was already saved.
          return (
            <SocialLinkField
              key={`${platform.key}:${saveCount}:${savedUrl}`}
              platform={platform}
              savedUrl={savedUrl}
            />
          );
        })}
      </div>
    </fieldset>
  );
}

interface SocialLinkFieldProps {
  platform: SocialPlatform;
  savedUrl: string;
}

function SocialLinkField({ platform, savedUrl }: SocialLinkFieldProps): React.JSX.Element {
  const [error, setError] = useState<string | null>(null);
  const errorId = `${platform.field}-error`;

  function handleBlur(event: FocusEvent<HTMLInputElement>): void {
    const input = event.currentTarget;
    const value = input.value.trim();
    if (!value || value === savedUrl) {
      setError(null);
      return;
    }
    const result = normalizeSocialLink(platform, value);
    if (result.error !== undefined) {
      setError(result.error);
    } else {
      // Show the exact link that will be saved, e.g. for an @handle.
      input.value = result.url;
      setError(null);
    }
  }

  return (
    <div className="min-w-0 space-y-2">
      <Label htmlFor={platform.field}>{platform.key}</Label>
      <Input
        id={platform.field}
        name={platform.field}
        inputMode="url"
        autoCapitalize="none"
        autoComplete="off"
        spellCheck={false}
        defaultValue={savedUrl}
        placeholder={platform.placeholder}
        onChange={() => setError(null)}
        onBlur={handleBlur}
        aria-invalid={error ? true : undefined}
        aria-describedby={error ? errorId : undefined}
      />
      {error && (
        <p id={errorId} role="alert" className="text-xs text-destructive">
          {error}
        </p>
      )}
    </div>
  );
}
