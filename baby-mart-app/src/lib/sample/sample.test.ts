import { describe, expect, it } from "vitest";
import { sampleId, sampleKey, stableStringify } from "./key";
import { replaySchedule, replaySeconds, responseDelayMs } from "./replay";
import { matchRoute, paramsFor } from "./static-params";

describe("hosted example static pages", () => {
  const pages = ["/brand/Huggies", "/brand/Rascal + Friends/skus", "/meeting/Huggies", "/replenishment/demand/store/Chadstone",
    "/replenishment/demand/Huggies/Crawler Nappies"];

  it("matches a route pattern and decodes the params", () => {
    expect(matchRoute("/brand/[name]", "/brand/Rascal%20%2B%20Friends")).toEqual({ name: "Rascal + Friends" });
    expect(matchRoute("/brand/[name]", "/meeting/Huggies")).toBeNull();
    expect(matchRoute("/brand/[name]", "/brand/Huggies/skus")).toBeNull();
    expect(matchRoute("/brand/[name]", "/brand/Huggies/skus", true)).toEqual({ name: "Huggies" });
  });

  it("gives a parent route the params of its captured child pages", () => {
    expect(paramsFor("/brand/[name]", {}, pages)).toEqual([{ name: "Huggies" }, { name: "Rascal + Friends" }]);
  });

  it("keeps a fixed sibling folder out of a dynamic segment", () => {
    // /replenishment/demand/store is its own folder, not a brand called "store".
    expect(paramsFor("/replenishment/demand/[brand]", {}, pages, ["store"])).toEqual([{ brand: "Huggies" }]);
    expect(paramsFor("/replenishment/demand/[brand]/[sku]", { brand: "Huggies" }, pages)).toEqual([{ sku: "Crawler Nappies" }]);
  });
});

describe("sample request keys", () => {
  it("treats a decoded and an encoded path as the same page", () => {
    expect(sampleKey("GET", "/api/brand/Rascal + Friends")).toBe(sampleKey("get", "/api/brand/Rascal%20%2B%20Friends"));
    expect(sampleKey("GET", "/api/meeting/Huggies/")).toBe(sampleKey("GET", "/api/meeting/Huggies"));
  });

  it("sorts the query so parameter order does not matter", () => {
    expect(sampleKey("GET", "/api/supply/demand/trends", "?includePY=true&b=1")).toBe(
      sampleKey("GET", "/api/supply/demand/trends", "?b=1&includePY=true"),
    );
    expect(sampleKey("GET", "/api/x", "?a=1")).not.toBe(sampleKey("GET", "/api/x", "?a=2"));
  });

  it("keys a POST by its body, whatever the key order", () => {
    const a = sampleKey("POST", "/api/negotiation", "", JSON.stringify({ action: "approve", briefId: "NEG-1" }));
    const b = sampleKey("POST", "/api/negotiation", "", JSON.stringify({ briefId: "NEG-1", action: "approve" }));
    expect(a).toBe(b);
    expect(sampleKey("GET", "/api/x", "", "{\"a\":1}")).toBe("GET /api/x");
  });

  it("keys an agent question by the question, not the live thread", () => {
    const first = { agent: "brandInvestigator", message: "Why is Huggies down on last year? ", threadId: 812, parentMessageId: 3, stage: "BRAND" };
    const again = { agent: "brandInvestigator", message: "Why is Huggies down on last year?", threadId: null, parentMessageId: null, stage: "BRAND" };
    expect(sampleKey("POST", "/api/agent/chat", "", JSON.stringify(first))).toBe(sampleKey("POST", "/api/agent/chat", "", JSON.stringify(again)));
    expect(sampleKey("POST", "/api/agent/chat", "", JSON.stringify({ ...again, agent: "category" }))).not.toBe(
      sampleKey("POST", "/api/agent/chat", "", JSON.stringify(again)),
    );
  });

  it("gives every key a stable 14-character file id", () => {
    const id = sampleId("GET /api/dashboard");
    expect(id).toMatch(/^[0-9a-z]{14}$/);
    expect(sampleId("GET /api/dashboard")).toBe(id);
    expect(sampleId("GET /api/dashboard?x=1")).not.toBe(id);
  });

  it("serialises nested objects with sorted keys", () => {
    expect(stableStringify({ b: [{ d: 1, c: 2 }], a: null })).toBe('{"a":null,"b":[{"c":2,"d":1}]}');
  });
});

describe("sample replay timing", () => {
  it("replays an agent run in 4 to 8 seconds, longer runs nearer 8", () => {
    expect(replaySeconds(5, 0)).toBeGreaterThanOrEqual(4);
    expect(replaySeconds(600, 1)).toBeLessThanOrEqual(8);
    expect(replaySeconds(90, 0)).toBeGreaterThan(replaySeconds(10, 0));
  });

  it("keeps the recorded order and spacing, ending at the replay time", () => {
    const at = replaySchedule([{ t: 1, line: "a" }, { t: 5, line: "b" }, { t: 10, line: "c" }], 5);
    expect(at).toEqual([500, 2500, 5000]);
    expect(replaySchedule([], 5)).toEqual([]);
  });

  it("keeps quick calls quick and makes slow (AI) calls wait 4 to 8 seconds", () => {
    expect(responseDelayMs(300, 0.5)).toBeLessThan(500);
    expect(responseDelayMs(20000, 0)).toBeGreaterThanOrEqual(4000);
    expect(responseDelayMs(120000, 1)).toBeLessThanOrEqual(8000);
  });
});
