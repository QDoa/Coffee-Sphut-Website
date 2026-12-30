import type { Json } from "@/types/database";

export type SocialPlatformKey =
  | "Instagram"
  | "Facebook"
  | "TikTok"
  | "X"
  | "LinkedIn"
  | "YouTube"
  | "WhatsApp";

export interface SocialPlatform {
  /**
   * Key in `Cafe.social_media`. The mobile app lowercases it to choose an icon,
   * and the partner portal reads `Instagram`, so do not rename these.
   */
  key: SocialPlatformKey;
  field: string;
  placeholder: string;
  hosts: string[];
  /** Other spellings already stored, lowercased with punctuation removed. */
  aliases?: string[];
  /** Present when an @handle maps to exactly one profile URL. */
  handleUrl?: (handle: string) => string;
  /** Query strings on these links are only share tracking. */
  dropQuery?: boolean;
}

export const SOCIAL_PLATFORMS: SocialPlatform[] = [
  {
    key: "Instagram",
    field: "social_instagram",
    placeholder: "@cafe or https://www.instagram.com/cafe",
    hosts: ["instagram.com"],
    handleUrl: (handle) => `https://www.instagram.com/${handle}`,
    dropQuery: true,
  },
  {
    key: "Facebook",
    field: "social_facebook",
    placeholder: "https://www.facebook.com/cafe",
    hosts: ["facebook.com", "fb.com", "fb.me"],
  },
  {
    key: "TikTok",
    field: "social_tiktok",
    placeholder: "@cafe or https://www.tiktok.com/@cafe",
    hosts: ["tiktok.com"],
    handleUrl: (handle) => `https://www.tiktok.com/@${handle}`,
    dropQuery: true,
  },
  {
    key: "X",
    field: "social_x",
    placeholder: "@cafe or https://x.com/cafe",
    hosts: ["x.com", "twitter.com"],
    aliases: ["twitter"],
    handleUrl: (handle) => `https://x.com/${handle}`,
    dropQuery: true,
  },
  {
    key: "LinkedIn",
    field: "social_linkedin",
    placeholder: "https://www.linkedin.com/company/cafe",
    hosts: ["linkedin.com", "lnkd.in"],
  },
  {
    key: "YouTube",
    field: "social_youtube",
    placeholder: "https://www.youtube.com/@cafe",
    hosts: ["youtube.com", "youtu.be"],
  },
  {
    key: "WhatsApp",
    field: "social_whatsapp",
    placeholder: "https://wa.me/14035550123",
    hosts: ["wa.me", "whatsapp.com"],
  },
];

export type SocialLinkResult = { url: string; error?: undefined } | { error: string };

/** Turns a link or @handle into the full https URL the mobile app can open. */
export function normalizeSocialLink(platform: SocialPlatform, input: string): SocialLinkResult {
  const value = input.trim();
  const error = platform.handleUrl
    ? `${platform.key}: enter a full ${platform.key} link or an @handle.`
    : `${platform.key}: enter a full ${platform.key} link.`;

  if (value.startsWith("@")) {
    const handle = value.slice(1);
    return platform.handleUrl && /^(?=.*[A-Za-z0-9])[A-Za-z0-9._]+$/.test(handle)
      ? { url: platform.handleUrl(handle) }
      : { error };
  }

  let url: URL;
  try {
    url = new URL(/^[a-z][a-z\d+.-]*:/i.test(value) ? value : `https://${value}`);
  } catch {
    return { error };
  }

  const matchesHost = platform.hosts.some(
    (host) => url.hostname === host || url.hostname.endsWith(`.${host}`),
  );
  if (
    !["http:", "https:"].includes(url.protocol) ||
    !matchesHost ||
    url.username ||
    url.password ||
    url.port ||
    url.pathname === "/"
  ) {
    return { error };
  }

  url.protocol = "https:";
  if (platform.dropQuery) {
    url.search = "";
    url.hash = "";
  }
  return { url: url.toString() };
}

function findPlatform(key: string): SocialPlatform | undefined {
  const normalized = key.toLowerCase().replace(/[^a-z0-9]/g, "");
  return SOCIAL_PLATFORMS.find(
    (platform) =>
      platform.key.toLowerCase() === normalized || platform.aliases?.includes(normalized),
  );
}

interface StoredSocialLinks {
  links: Partial<Record<SocialPlatformKey, string>>;
  /** Entries for platforms this form does not offer. */
  other: Record<string, Json | undefined>;
}

/** Reads stored links, folding spellings such as "Tik tok" into one key. */
export function readSocialLinks(stored: Json | null | undefined): StoredSocialLinks {
  const result: StoredSocialLinks = { links: {}, other: {} };
  if (!stored || typeof stored !== "object" || Array.isArray(stored)) return result;

  for (const [key, value] of Object.entries(stored)) {
    const platform = findPlatform(key);
    if (!platform) {
      result.other[key] = value;
    } else if (typeof value === "string" && value.trim()) {
      // The standard spelling wins if a café has more than one.
      if (key === platform.key || !result.links[platform.key]) {
        result.links[platform.key] = value.trim();
      }
    }
  }
  return result;
}

export type SocialLinksUpdate =
  | { value: Record<string, Json | undefined> | null; error?: undefined }
  | { error: string };

/**
 * Applies submitted fields to the stored links. A missing field keeps its link,
 * an empty one removes it, and an unchanged one is not validated again.
 */
export function updateSocialLinks(
  stored: Json | null | undefined,
  formData: FormData,
): SocialLinksUpdate {
  const { links, other } = readSocialLinks(stored);
  const value: Record<string, Json | undefined> = { ...other };

  for (const platform of SOCIAL_PLATFORMS) {
    const current = links[platform.key];
    const submitted = formData.get(platform.field)?.toString().trim();

    if (submitted === undefined || submitted === current) {
      if (current) value[platform.key] = current;
    } else if (submitted) {
      const result = normalizeSocialLink(platform, submitted);
      if (result.error !== undefined) return { error: result.error };
      value[platform.key] = result.url;
    }
  }
  return { value: Object.keys(value).length > 0 ? value : null };
}
