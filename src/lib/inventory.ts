import type { CatalogItemRow } from "@/lib/suppliers.functions";

export type StockStatus = "service" | "out" | "low" | "healthy";

export function getStockStatus(
  item: Pick<CatalogItemRow, "item_type" | "quantity_on_hand" | "reorder_point">,
): StockStatus {
  if (item.item_type === "service") return "service";
  if (item.quantity_on_hand <= 0) return "out";
  if (item.quantity_on_hand <= item.reorder_point) return "low";
  return "healthy";
}