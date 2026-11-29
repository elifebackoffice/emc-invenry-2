import { createClient } from "@supabase/supabase-js";
import { createServerFn } from "@tanstack/react-start";

import type { Tables } from "@/integrations/supabase/types";

export type SupplierRow = Tables<"suppliers">;
export type CatalogItemRow = Tables<"catalog_items">;
export type PublicSupplier = SupplierRow & { items: CatalogItemRow[] };

export const listPublicSupplierDirectory = createServerFn({ method: "GET" }).handler(async () => {
  const supabaseUrl = process.env["SUPABASE_URL"];
  const publishableKey = process.env["SUPABASE_PUBLISHABLE_KEY"];

  if (!supabaseUrl || !publishableKey) {
    throw new Error("Supplier directory is temporarily unavailable.");
  }

  const publicClient = createClient<import("@/integrations/supabase/types").Database>(
    supabaseUrl,
    publishableKey,
    {
      auth: {
        storage: undefined,
        persistSession: false,
        autoRefreshToken: false,
      },
      global: {
        fetch: (input, init) => {
          const headers = new Headers(init?.headers);
          if (
            publishableKey.startsWith("sb_") &&
            headers.get("Authorization") === `Bearer ${publishableKey}`
          ) {
            headers.delete("Authorization");
          }
          headers.set("apikey", publishableKey);
          return fetch(input, { ...init, headers });
        },
      },
    },
  );

  const [supplierResult, itemResult] = await Promise.all([
    publicClient.from("suppliers").select("*").eq("is_active", true).order("name"),
    publicClient.from("catalog_items").select("*").eq("is_active", true).order("name"),
  ]);

  if (supplierResult.error || itemResult.error) {
    throw new Error("Supplier directory is temporarily unavailable.");
  }

  const itemsBySupplier = new Map<string, CatalogItemRow[]>();
  for (const item of itemResult.data) {
    const existing = itemsBySupplier.get(item.supplier_id) ?? [];
    existing.push(item);
    itemsBySupplier.set(item.supplier_id, existing);
  }

  return supplierResult.data.map((supplier) => ({
    ...supplier,
    items: itemsBySupplier.get(supplier.id) ?? [],
  }));
});