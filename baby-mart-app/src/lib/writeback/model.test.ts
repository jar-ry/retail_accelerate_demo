import { describe, expect, it } from "vitest";
import { changedFields, clean, groupStatuses, type ActionFields } from "./model";

const base: ActionFields = {
  level2Status: "Supplier RTV claim pending",
  owner: "Category",
  cm: "Priya Nair",
  notes: null,
  writeOffRequested: false,
  actionDue: "2027-01-15",
};

describe("write-back model", () => {
  it("finds the fields an edit changes", () => {
    expect(changedFields(base, { ...base, owner: "DC", notes: "Called the supplier" })).toEqual(["owner", "notes"]);
  });

  it("does not count whitespace or a cleared-then-blank field as a change", () => {
    expect(changedFields(base, { ...base, cm: "  Priya Nair  ", notes: "   " })).toEqual([]);
    expect(changedFields({ ...base, notes: "" }, { ...base, notes: null })).toEqual([]);
  });

  it("cleans text to trimmed values and blanks to null", () => {
    expect(clean({ ...base, owner: " ", cm: " Tom Walsh " })).toMatchObject({ owner: null, cm: "Tom Walsh" });
  });

  it("groups statuses under Level 1 in list order, hiding retired ones unless the row has one", () => {
    const statuses = [
      { level2: "A1", level1: "TBC", active: true },
      { level2: "B1", level1: "Supply Chain LOC code", active: true },
      { level2: "A2", level1: "TBC", active: true },
      { level2: "Old", level1: "TBC", active: false },
    ];
    expect(groupStatuses(statuses).map((g) => [g.level1, g.options.map((o) => o.level2)])).toEqual([
      ["TBC", ["A1", "A2"]],
      ["Supply Chain LOC code", ["B1"]],
    ]);
    expect(groupStatuses(statuses, "Old")[0].options.map((o) => o.level2)).toEqual(["A1", "A2", "Old"]);
  });
});
