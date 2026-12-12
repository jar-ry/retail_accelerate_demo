// Static pages for this route in the hosted example (src/lib/sample/static-params.ts);
// nothing in the live app.
import { paramsFor } from "@/lib/sample/static-params";

export function generateStaticParams({ params }: { params: Record<string, string> }) {
  return paramsFor("/replenishment/brand/[brandName]/sku/[skuClass]", params);
}

export default function Layout({ children }: { children: React.ReactNode }) {
  return children;
}
