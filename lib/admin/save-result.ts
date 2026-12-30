/**
 * What every admin save action returns. An error can still carry an `id` when
 * the record was created but a later step failed, so that saving again updates
 * that record instead of creating a duplicate.
 */
export type AdminSaveResult = { id: string; error?: undefined } | { error: string; id?: string };

export type AdminSaveAction = (id: string | null, formData: FormData) => Promise<AdminSaveResult>;
