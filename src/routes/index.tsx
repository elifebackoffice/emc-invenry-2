import { useState } from "react";
import { useSuspenseQuery } from "@tanstack/react-query";
import { createFileRoute } from "@tanstack/react-router";
import { Building2, ChevronRight, Mail, MapPin, Package, PackageOpen, Phone, Search, Wrench } from "lucide-react";

import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import {
  Sheet,
  SheetContent,
  SheetDescription,
  SheetHeader,
  SheetTitle,
} from "@/components/ui/sheet";
import { supplierDirectoryQueryOptions } from "@/lib/supplier-queries";
import { getStockStatus } from "../lib/inventory";
import type { PublicSupplier } from "@/lib/suppliers.functions";

export const Route = createFileRoute("/")({
  loader: ({ context }) => context.queryClient.ensureQueryData(supplierDirectoryQueryOptions()),
  head: () => ({
    meta: [
      { title: "Suppliers | Supply Ledger" },
      { name: "description", content: "Browse suppliers, products, services, and current stock." },
      { property: "og:title", content: "Suppliers | Supply Ledger" },
      { property: "og:description", content: "Browse supplier products, services, and stock." },
      { property: "og:type", content: "website" },
      { name: "twitter:card", content: "summary_large_image" },
    ],
  }),
  component: SupplierDirectory,
});

function SupplierDirectory() {
  const { data: suppliers } = useSuspenseQuery(supplierDirectoryQueryOptions());
  const [search, setSearch] = useState("");
  const [selectedSupplier, setSelectedSupplier] = useState<PublicSupplier | null>(null);
  const searchTerm = search.trim().toLocaleLowerCase();
  const visibleSuppliers = suppliers.filter((supplier) => {
    const contents = [
      supplier.name,
      supplier.category ?? "",
      ...supplier.items.flatMap((item) => [item.name, item.sku ?? "", item.category ?? ""]),
    ]
      .join(" ")
      .toLocaleLowerCase();
    return contents.includes(searchTerm);
  });
  const productCount = suppliers.reduce(
    (total, supplier) => total + supplier.items.filter((item) => item.item_type === "product").length,
    0,
  );
  const serviceCount = suppliers.reduce(
    (total, supplier) => total + supplier.items.filter((item) => item.item_type === "service").length,
    0,
  );
  const lowStockCount = suppliers.reduce(
    (total, supplier) =>
      total + supplier.items.filter((item) => getStockStatus(item) === "low" || getStockStatus(item) === "out").length,
    0,
  );

  return (
    <main className="mx-auto w-full max-w-7xl px-4 py-8 sm:px-6 lg:py-10">
      <div className="flex flex-col justify-between gap-5 sm:flex-row sm:items-end">
        <div>
          <p className="text-xs font-semibold uppercase tracking-[0.12em] text-primary">Supplier network</p>
          <h1 className="mt-2 text-3xl font-semibold text-foreground">Suppliers</h1>
          <p className="mt-2 text-sm text-muted-foreground">
            {suppliers.length} suppliers <span aria-hidden="true">·</span> {productCount} products <span aria-hidden="true">·</span> {serviceCount} services
          </p>
        </div>
        <div className="flex w-full max-w-md items-center gap-3 rounded-md border bg-card px-3 py-2 sm:w-auto">
          <div className="flex size-9 shrink-0 items-center justify-center rounded-md bg-status-warning-soft text-status-warning">
            <Package className="size-4" aria-hidden="true" />
          </div>
          <div className="min-w-0">
            <p className="text-xs text-muted-foreground">Low stock</p>
            <p className="text-lg font-semibold leading-5 text-foreground">{lowStockCount}</p>
          </div>
          <span className="ml-auto text-xs text-muted-foreground">items</span>
        </div>
      </div>

      <div className="mt-8 border-y py-4">
        <div className="relative max-w-xl">
          <Search className="pointer-events-none absolute left-3 top-1/2 size-4 -translate-y-1/2 text-muted-foreground" aria-hidden="true" />
          <Input
            aria-label="Search suppliers, products, and services"
            className="pl-9"
            onChange={(event) => setSearch(event.currentTarget.value)}
            placeholder="Search suppliers, products, services"
            value={search}
          />
        </div>
      </div>

      {visibleSuppliers.length === 0 ? (
        <div className="flex min-h-64 flex-col items-center justify-center py-16 text-center">
          <div className="flex size-14 items-center justify-center rounded-md bg-muted text-muted-foreground">
            {search ? <Search className="size-6" aria-hidden="true" /> : <PackageOpen className="size-6" aria-hidden="true" />}
          </div>
          <h2 className="mt-4 text-lg font-semibold text-foreground">
            {search ? "No matching suppliers" : "No suppliers listed"}
          </h2>
          <p className="mt-1 max-w-sm text-sm text-muted-foreground">
            {search ? "Try a different supplier, product, or service name." : "Supplier listings will appear here."}
          </p>
        </div>
      ) : (
        <div className="grid grid-cols-1 gap-4 py-6 md:grid-cols-2 xl:grid-cols-3">
          {visibleSuppliers.map((supplier) => (
            <SupplierCard key={supplier.id} supplier={supplier} onOpen={() => setSelectedSupplier(supplier)} />
          ))}
        </div>
      )}

      <Sheet open={selectedSupplier !== null} onOpenChange={(open) => !open && setSelectedSupplier(null)}>
        <SheetContent className="w-full overflow-y-auto p-0 sm:max-w-2xl">
          {selectedSupplier ? <SupplierDetails supplier={selectedSupplier} /> : null}
        </SheetContent>
      </Sheet>
    </main>
  );
}

function SupplierCard({ supplier, onOpen }: { supplier: PublicSupplier; onOpen: () => void }) {
  const productCount = supplier.items.filter((item) => item.item_type === "product").length;
  const serviceCount = supplier.items.filter((item) => item.item_type === "service").length;
  const lowStockCount = supplier.items.filter(
    (item) => getStockStatus(item) === "low" || getStockStatus(item) === "out",
  ).length;

  return (
    <Button
      aria-label={`Open ${supplier.name} supplier details`}
      className="group flex h-full min-h-52 w-full flex-col items-stretch justify-between rounded-md border bg-card p-5 text-left shadow-sm hover:border-primary/40 hover:bg-card hover:shadow-md"
      onClick={onOpen}
      type="button"
      variant="ghost"
    >
      <div className="flex items-start gap-3">
        <span className="flex size-11 shrink-0 items-center justify-center rounded-md bg-secondary text-secondary-foreground">
          <Building2 className="size-5" aria-hidden="true" />
        </span>
        <div className="min-w-0 flex-1">
          <h2 className="truncate text-base font-semibold text-card-foreground">{supplier.name}</h2>
          <p className="mt-1 truncate text-sm text-muted-foreground">{supplier.category || "General supplier"}</p>
        </div>
        <ChevronRight className="mt-1 size-4 shrink-0 text-muted-foreground transition-transform group-hover:translate-x-0.5" aria-hidden="true" />
      </div>
      <div className="mt-6 grid grid-cols-3 gap-3 border-t pt-4 text-left">
        <div>
          <p className="text-lg font-semibold text-foreground">{productCount}</p>
          <p className="text-xs text-muted-foreground">Products</p>
        </div>
        <div>
          <p className="text-lg font-semibold text-foreground">{serviceCount}</p>
          <p className="text-xs text-muted-foreground">Services</p>
        </div>
        <div>
          <p className={`text-lg font-semibold ${lowStockCount > 0 ? "text-status-warning" : "text-status-good"}`}>
            {lowStockCount}
          </p>
          <p className="text-xs text-muted-foreground">Low stock</p>
        </div>
      </div>
      <div className="mt-4 flex min-w-0 items-center gap-2 border-t pt-3 text-xs text-muted-foreground">
        <span className="truncate">{supplier.email || supplier.phone || supplier.website || "Supplier details"}</span>
        <span className="ml-auto shrink-0 text-primary">View details</span>
      </div>
    </Button>
  );
}

function SupplierDetails({ supplier }: { supplier: PublicSupplier }) {
  const productCount = supplier.items.filter((item) => item.item_type === "product").length;
  const serviceCount = supplier.items.filter((item) => item.item_type === "service").length;

  return (
    <>
      <div className="border-b px-6 py-7 pr-16">
        <SheetHeader>
          <p className="text-xs font-semibold uppercase tracking-[0.12em] text-primary">Supplier profile</p>
          <SheetTitle className="mt-1 text-2xl">{supplier.name}</SheetTitle>
          <SheetDescription>{supplier.category || "General supplier"}</SheetDescription>
        </SheetHeader>
        <div className="mt-5 flex flex-wrap gap-2">
          {supplier.email ? <ContactLink href={`mailto:${supplier.email}`} icon={<Mail />} label={supplier.email} /> : null}
          {supplier.phone ? <ContactLink href={`tel:${supplier.phone}`} icon={<Phone />} label={supplier.phone} /> : null}
          {supplier.address ? <span className="inline-flex items-center gap-2 text-sm text-muted-foreground"><MapPin className="size-4" aria-hidden="true" />{supplier.address}</span> : null}
        </div>
        {supplier.description ? <p className="mt-4 max-w-xl text-sm leading-6 text-muted-foreground">{supplier.description}</p> : null}
      </div>

      <div className="px-6 py-6">
        <div className="flex items-end justify-between gap-4">
          <div>
            <h3 className="text-lg font-semibold text-foreground">Products & services</h3>
            <p className="mt-1 text-sm text-muted-foreground">{productCount} products <span aria-hidden="true">·</span> {serviceCount} services</p>
          </div>
          {supplier.website ? (
            <a className="inline-flex items-center gap-1 text-sm font-medium text-primary hover:underline" href={supplier.website.startsWith("http") ? supplier.website : `https://${supplier.website}`} target="_blank" rel="noreferrer">
              Website <ChevronRight className="size-4" aria-hidden="true" />
            </a>
          ) : null}
        </div>
        {supplier.items.length === 0 ? (
          <p className="mt-8 py-8 text-center text-sm text-muted-foreground">No active catalog items.</p>
        ) : (
          <div className="mt-5 divide-y border-y">
            {supplier.items.map((item) => {
              const status = getStockStatus(item);
              return (
                <div key={item.id} className="grid grid-cols-[minmax(0,1fr)_auto] items-center gap-4 py-4 sm:grid-cols-[minmax(0,1fr)_auto_auto]">
                  <div className="min-w-0">
                    <div className="flex flex-wrap items-center gap-2">
                      <p className="font-medium text-foreground">{item.name}</p>
                      <Badge variant="outline" className="font-normal">{item.item_type === "product" ? "Product" : "Service"}</Badge>
                    </div>
                    <p className="mt-1 truncate text-xs text-muted-foreground">
                      {[item.sku ? `SKU ${item.sku}` : null, item.category, item.description].filter(Boolean).join(" · ") || "Catalog item"}
                    </p>
                  </div>
                  {item.item_type === "product" ? (
                    <div className="text-right">
                      <p className="font-semibold tabular-nums text-foreground">{formatQuantity(item.quantity_on_hand)} <span className="text-xs font-normal text-muted-foreground">{item.unit}</span></p>
                      <p className="text-xs text-muted-foreground">Reorder at {formatQuantity(item.reorder_point)}</p>
                    </div>
                  ) : (
                    <div className="inline-flex items-center gap-1.5 text-sm text-muted-foreground"><Wrench className="size-4" aria-hidden="true" />Service</div>
                  )}
                  <div className="col-span-2 flex justify-end sm:col-span-1">
                    <StockBadge status={status} />
                  </div>
                </div>
              );
            })}
          </div>
        )}
      </div>
    </>
  );
}

function ContactLink({ href, icon, label }: { href: string; icon: React.ReactNode; label: string }) {
  return (
    <a className="inline-flex max-w-full items-center gap-2 text-sm text-muted-foreground hover:text-primary" href={href}>
      <span className="size-4 shrink-0 [&_svg]:size-4" aria-hidden="true">{icon}</span>
      <span className="truncate">{label}</span>
    </a>
  );
}

function StockBadge({ status }: { status: "service" | "out" | "low" | "healthy" }) {
  const properties = {
    service: { label: "Service", className: "bg-secondary text-secondary-foreground" },
    out: { label: "Out of stock", className: "bg-status-danger-soft text-status-danger" },
    low: { label: "Low stock", className: "bg-status-warning-soft text-status-warning" },
    healthy: { label: "In stock", className: "bg-status-good-soft text-status-good" },
  }[status];

  return <Badge className={`border-transparent ${properties.className}`}>{properties.label}</Badge>;
}

function formatQuantity(quantity: number) {
  return new Intl.NumberFormat(undefined, { maximumFractionDigits: 3 }).format(quantity);
}
