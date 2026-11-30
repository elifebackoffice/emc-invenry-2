import { z } from "zod";

export const ADMIN_PERMISSION_OPTIONS = [
  {
    key: "suppliers.manage",
    label: "Supplier management",
    description: "Create and update supplier records.",
  },
  {
    key: "catalog.manage",
    label: "Catalog management",
    description: "Add and update products and services.",
  },
  {
    key: "inventory.read",
    label: "Inventory history",
    description: "Review stock movement records.",
  },
  {
    key: "inventory.manage",
    label: "Stock adjustments",
    description: "Record and correct stock changes.",
  },
] as const;

export const ADMIN_PERMISSION_KEYS = ADMIN_PERMISSION_OPTIONS.map((option) => option.key) as [
  (typeof ADMIN_PERMISSION_OPTIONS)[number]["key"],
  ...Array<(typeof ADMIN_PERMISSION_OPTIONS)[number]["key"]>,
];

export type AdminPermissionKey = (typeof ADMIN_PERMISSION_OPTIONS)[number]["key"];

export const adminPermissionListSchema = z
  .array(z.enum(ADMIN_PERMISSION_KEYS))
  .max(ADMIN_PERMISSION_OPTIONS.length)
  .refine((permissions) => new Set(permissions).size === permissions.length, {
    message: "Choose each access level once.",
  });

export const inviteAdminSchema = z.object({
  email: z.string().trim().max(254).email().transform((email) => email.toLowerCase()),
  permissions: adminPermissionListSchema,
});

export const updateAdminSchema = z.object({
  userId: z.string().uuid(),
  permissions: adminPermissionListSchema,
});

export const removeAdminSchema = z.object({
  userId: z.string().uuid(),
});