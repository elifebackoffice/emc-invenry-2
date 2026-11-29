import { queryOptions } from "@tanstack/react-query";

import { listPublicSupplierDirectory } from "@/lib/suppliers.functions";

export const supplierDirectoryQueryOptions = () =>
  queryOptions({
    queryKey: ["supplier-directory"],
    queryFn: () => listPublicSupplierDirectory(),
  });