// ─── Head of Planning: formatting ─────────────────────────────────────────────
//
// Rates arrive as decimals (0.0432) and render as percentages; a difference
// between two rates renders in points. Other planning screens use whole-number
// percentages, which is why this is a separate module rather than a shared
// formatter: mixing the two conventions is how 4.3% becomes 430%.

export * from "@/lib/format";
