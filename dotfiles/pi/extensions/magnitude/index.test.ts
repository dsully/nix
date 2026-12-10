import { expect, mock, spyOn, test } from "bun:test";
import { mkdtemp, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

const agentDir = await mkdtemp(join(tmpdir(), "magnitude-"));
mock.module("@earendil-works/pi-coding-agent", () => ({ getAgentDir: () => agentDir }));
const { default: magnitude } = await import("./index");

const baseUrl = "https://magnitude.sully.org/inference/v1";
const apiKey = "mag-test";
const row = (id: string, context_length: number) => ({
  id,
  name: id,
  context_length,
  architecture: { input_modalities: ["text", "image"], output_modalities: ["text"] },
  top_provider: { max_completion_tokens: 4096 },
});

test("registers the live catalog, removes stale models and keeps it on failure", async () => {
  await writeFile(join(agentDir, "models.json"), JSON.stringify({ providers: { magnitude: { baseUrl, apiKey } } }));
  const fetcher = spyOn(globalThis, "fetch")
    .mockResolvedValueOnce(Response.json({ data: [row("small", 16384)] }))
    .mockResolvedValueOnce(Response.json({ data: [row("large", 131072)] }))
    .mockResolvedValueOnce(new Response(null, { status: 503 }))
    .mockResolvedValueOnce(Response.json({ data: [] }));
  const pi = { registerProvider: mock(), registerCommand: mock(), on: mock() };
  const ctx = { ui: { notify: mock() } };
  try {
    await magnitude(pi as unknown as ExtensionAPI);
    expect(fetcher.mock.calls[0]?.[0]).toBe(`${baseUrl}/models`);
    expect(fetcher.mock.calls[0]?.[1]?.headers).toEqual({ Authorization: `Bearer ${apiKey}` });
    const command = pi.registerCommand.mock.calls[0]![1];
    expect(pi.registerProvider.mock.calls[0]?.[1].models).toMatchObject([
      { id: "small", contextWindow: 16384, maxTokens: 4096, input: ["text", "image"] },
    ]);
    await command.handler("", ctx);
    expect(pi.registerProvider.mock.calls[1]?.[1].models).toMatchObject([{ id: "large", contextWindow: 131072 }]);
    await command.handler("", ctx);
    expect(pi.registerProvider).toHaveBeenCalledTimes(2);
    expect(ctx.ui.notify).toHaveBeenLastCalledWith(expect.stringContaining("503"), "error");
    await command.handler("", ctx);
    expect(pi.registerProvider.mock.calls[2]?.[1].models).toEqual([]);
  } finally {
    fetcher.mockRestore();
  }
});
