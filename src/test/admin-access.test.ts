import { describe, expect, it } from "vitest";

import { adminPermissionListSchema, inviteAdminSchema } from "@/lib/admin-access";

describe("administrator permissions", () => {
  it.each(["suppliers.manage", "catalog.manage", "inventory.read", "inventory.manage"] as const)(
    "accepts the %s permission",
    (permission) => {
      expect(adminPermissionListSchema.parse([permission])).toEqual([permission]);
    },
  );

  it("keeps administrator-management access exclusive to the Super Admin", () => {
    expect(adminPermissionListSchema.safeParse(["admin.manage"]).success).toBe(false);
  });

  it("normalizes an invited administrator email", () => {
    expect(
      inviteAdminSchema.parse({ email: "  ADMIN@example.com ", permissions: ["suppliers.manage"] }),
    ).toEqual({ email: "admin@example.com", permissions: ["suppliers.manage"] });
  });
});