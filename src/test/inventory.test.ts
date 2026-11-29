import { describe, expect, it } from "vitest";

import { getStockStatus } from "@/lib/inventory";

describe("getStockStatus", () => {
  it("marks service items as services", () => {
    expect(getStockStatus({ item_type: "service", quantity_on_hand: 0, reorder_point: 5 })).toBe("service");
  });

  it("marks items with no stock as out", () => {
    expect(getStockStatus({ item_type: "product", quantity_on_hand: 0, reorder_point: 5 })).toBe("out");
  });

  it("marks items at the reorder point as low", () => {
    expect(getStockStatus({ item_type: "product", quantity_on_hand: 5, reorder_point: 5 })).toBe("low");
  });

  it("marks items above the reorder point as healthy", () => {
    expect(getStockStatus({ item_type: "product", quantity_on_hand: 6, reorder_point: 5 })).toBe("healthy");
  });
});