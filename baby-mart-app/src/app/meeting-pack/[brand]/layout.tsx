// Static pages for this route in the hosted example (src/lib/sample/static-params.ts);
// nothing in the live app. The pack opens from a brand's Supplier Meeting page
// and reads the same data, so it has a page for every meeting page captured.
import { paramsFor } from "@/lib/sample/static-params";

export function generateStaticParams({ params }: { params: Record<string, string> }) {
  return paramsFor("/meeting/[brand]", params);
}

export default function Layout({ children }: { children: React.ReactNode }) {
  return children;
}
