// Static pages for this route in the hosted example (src/lib/sample/static-params.ts);
// nothing in the live app.
import { Suspense } from "react";
import { paramsFor } from "@/lib/sample/static-params";

export function generateStaticParams({ params }: { params: Record<string, string> }) {
  return paramsFor("/replenishment/demand/store/[storeName]", params);
}

// The page reads useSearchParams(), which needs a Suspense boundary once the
// route has generateStaticParams.
export default function Layout({ children }: { children: React.ReactNode }) {
  return <Suspense>{children}</Suspense>;
}
