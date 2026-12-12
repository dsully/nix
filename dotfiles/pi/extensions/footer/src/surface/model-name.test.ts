import { describe, expect, test } from "bun:test";
import { shortenModel } from "./model-name.js";

describe("shortenModel", () => {
  test("drops a provider price tag from the model name", () => {
    expect(shortenModel("x", "Claude Opus 4.6 (Floodgate · $15 in / $75 out)")).toBe("Claude Opus 4.6 (Floodgate)");
    expect(shortenModel("x", "M (F · <$0.001 in / $1 out)")).toBe("M (F)");
    expect(shortenModel("x", "some-model ($15 in / $75 out)")).toBe("some-model");
    expect(shortenModel("x", "Gemini 3.5 Flash (GenAI Bridge · $0.075 in / $0.3 out)")).toBe(
      "Gemini 3.5 Flash (GenAI Bridge)",
    );
  });

  test("keeps names without a price tag", () => {
    expect(shortenModel("x", "Kimi K3 (GenAI Bridge)")).toBe("Kimi K3 (GenAI Bridge)");
  });
});
