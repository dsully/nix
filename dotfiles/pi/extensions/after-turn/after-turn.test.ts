import { expect, test } from "bun:test";
import { oneLine, remainder, stripTags } from "./text.js";

test("the ghost shows what is left of the suggestion while the typed text matches its start", () => {
  expect(remainder("Go ahead and fix it", "")).toBe("Go ahead and fix it");
  expect(remainder("Go ahead and fix it", "go ah")).toBe("ead and fix it");
  expect(remainder("Go ahead and fix it", "no")).toBe("");
  expect(remainder("Go ahead and fix it", "Go ahead and fix it")).toBe("");
  expect(remainder("", "")).toBe("");
});

test("Magic Context tags are removed and other section signs stay", () => {
  expect(stripTags("§22§ The checkpoint warning")).toBe("The checkpoint warning");
  expect(stripTags("see §4 of the spec")).toBe("see §4 of the spec");
});

test("notes become one plain line", () => {
  expect(oneLine("Renamed `spread`\n\nin stats.py ")).toBe("Renamed spread in stats.py");
});
