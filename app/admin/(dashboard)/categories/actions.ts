"use server";

import { revalidatePath } from "next/cache";
import { z } from "zod";
import { createClient } from "@/lib/supabase/server";
import { requireStaff } from "@/lib/admin/auth";
import type { AdminSaveResult } from "@/lib/admin/save-result";

const categorySchema = z.object({
  title: z.string().min(1, "Title is required").trim(),
  description: z.string().optional().nullable(),
});

export async function saveCategoryAction(
  id: string | null,
  formData: FormData,
): Promise<AdminSaveResult> {
  await requireStaff("editor");

  const title = formData.get("title")?.toString().trim() || "";

  const parsed = categorySchema.safeParse({
    title,
    description: formData.get("description") || null,
  });

  if (!parsed.success) {
    return { error: parsed.error.issues[0].message };
  }

  const supabase = await createClient();

  if (id && id !== "new") {
    const { error } = await supabase
      .from("Category")
      .update(parsed.data)
      .eq("id", id);
    if (error) return { error: error.message };
  } else {
    const { data, error } = await supabase
      .from("Category")
      .insert(parsed.data)
      .select("id")
      .single();
    if (error) return { error: error.message };
    id = data.id;
  }

  revalidatePath("/admin/categories");
  revalidatePath(`/admin/categories/${id}`);
  return { id };
}

export async function deleteCategoryAction(id: string) {
  await requireStaff("admin");
  const supabase = await createClient();
  const { error } = await supabase.from("Category").delete().eq("id", id);
  if (error) throw new Error(error.message);
  revalidatePath("/admin/categories");
}
