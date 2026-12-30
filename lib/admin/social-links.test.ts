import assert from "node:assert/strict";
import { test } from "node:test";
import {
  normalizeSocialLink,
  readSocialLinks,
  SOCIAL_PLATFORMS,
  updateSocialLinks,
  type SocialPlatformKey,
} from "./social-links";

function normalize(key: SocialPlatformKey, input: string): string | undefined {
  const platform = SOCIAL_PLATFORMS.find((item) => item.key === key)!;
  const result = normalizeSocialLink(platform, input);
  return "url" in result ? result.url : undefined;
}

function form(fields: Record<string, string>): FormData {
  const data = new FormData();
  for (const [name, value] of Object.entries(fields)) data.set(name, value);
  return data;
}

test("handles become full profile links", () => {
  assert.equal(normalize("Instagram", " @cafe.yyc "), "https://www.instagram.com/cafe.yyc");
  assert.equal(normalize("TikTok", "@cafe"), "https://www.tiktok.com/@cafe");
  assert.equal(normalize("X", "@cafe"), "https://x.com/cafe");
  assert.equal(normalize("Facebook", "@cafe"), undefined);
  for (const input of ["@", "@.", "@..", "@bad/handle"]) {
    assert.equal(normalize("Instagram", input), undefined, input);
  }
});

test("links are upgraded to https and stripped of share tracking", () => {
  assert.equal(normalize("Instagram", "instagram.com/cafe/?igsh=abc#x"), "https://instagram.com/cafe/");
  assert.equal(normalize("X", "http://twitter.com/cafe?s=20"), "https://twitter.com/cafe");
  assert.equal(
    normalize("Facebook", "https://m.facebook.com/profile.php?id=12"),
    "https://m.facebook.com/profile.php?id=12",
  );
});

test("links for another site or an unsafe scheme are rejected", () => {
  for (const input of [
    "cafe",
    "https://example.com/cafe",
    "https://notinstagram.com/cafe",
    "https://instagram.com.evil.test/cafe",
    "https://instagram.com@evil.test/cafe",
    "https://user:pass@instagram.com/cafe",
    "https://instagram.com",
    "javascript:alert(1)",
  ]) {
    assert.equal(normalize("Instagram", input), undefined, input);
  }
});

test("stored spellings fold into one key, preferring the standard one", () => {
  assert.deepEqual(readSocialLinks({ "Tik tok": "https://a", x: "https://b" }).links, {
    TikTok: "https://a",
    X: "https://b",
  });
  for (const stored of [
    { X: "https://new", x: "https://old" },
    { x: "https://old", X: "https://new" },
  ]) {
    assert.deepEqual(readSocialLinks(stored).links, { X: "https://new" });
  }
  assert.deepEqual(readSocialLinks(null), { links: {}, other: {} });
});

test("updates keep missing fields and unknown platforms, and remove blanks", () => {
  const stored = {
    Instagram: "https://www.instagram.com/cafe",
    "Tik Tok": "https://www.tiktok.com/@cafe",
    Facebook: "https://www.facebook.com/cafe",
    Threads: "https://www.threads.net/@cafe",
  };
  assert.deepEqual(updateSocialLinks(stored, form({ social_facebook: " ", social_x: "@cafe" })), {
    value: {
      Instagram: "https://www.instagram.com/cafe",
      TikTok: "https://www.tiktok.com/@cafe",
      Threads: "https://www.threads.net/@cafe",
      X: "https://x.com/cafe",
    },
  });
});

test("removing the last link stores null", () => {
  assert.deepEqual(updateSocialLinks({ X: "https://x.com/cafe" }, form({ social_x: "" })), { value: null });
  assert.deepEqual(updateSocialLinks(null, form({})), { value: null });
});

test("an unchanged legacy link does not block saving, but a bad edit does", () => {
  const stored = { Instagram: "https://linktr.ee/cafe" };
  assert.deepEqual(updateSocialLinks(stored, form({ social_instagram: "https://linktr.ee/cafe" })), {
    value: stored,
  });
  assert.match(
    updateSocialLinks(stored, form({ social_instagram: "https://linktr.ee/other" })).error ?? "",
    /^Instagram:/,
  );
});
