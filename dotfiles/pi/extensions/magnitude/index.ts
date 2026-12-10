import { getAgentDir, type ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { readFile } from "node:fs/promises";
import { join } from "node:path";

interface CatalogModel {
  id: string;
  name?: string;
  context_length: number;
  architecture?: { input_modalities?: string[]; output_modalities?: string[] };
  top_provider?: { max_completion_tokens: number };
}

async function providerSettings() {
  const settings = await readFile(join(getAgentDir(), "models.json"), "utf8")
    .then((text) => JSON.parse(text)?.providers?.magnitude as { baseUrl?: unknown; apiKey?: unknown } | undefined)
    .catch(() => undefined);
  if (
    typeof settings?.baseUrl !== "string" ||
    typeof settings?.apiKey !== "string" ||
    !/^[-A-Za-z0-9._~+/]+=*$/u.test(settings.apiKey)
  ) {
    throw new Error("Missing or invalid Magnitude settings in Pi models.json");
  }
  const endpoint = URL.parse(settings.baseUrl);
  if (endpoint?.protocol !== "https:" || endpoint.username || endpoint.password || endpoint.search || endpoint.hash) {
    throw new Error("Magnitude requires an HTTPS base URL without credentials, query, or fragment");
  }
  return { baseUrl: endpoint.href.replace(/\/+$/u, ""), apiKey: settings.apiKey };
}

async function registerCatalog(pi: ExtensionAPI) {
  const { baseUrl, apiKey } = await providerSettings();
  const response = await fetch(`${baseUrl}/models`, {
    headers: { Authorization: `Bearer ${apiKey}` },
    redirect: "error",
    signal: AbortSignal.timeout(5000),
  }).catch(() => {
    throw new Error("Could not reach the Magnitude model catalog");
  });
  if (!response.ok) throw new Error(`Magnitude model catalog returned HTTP ${response.status}`);
  const catalog = (await response.json().catch(() => undefined)) as { data?: CatalogModel[] } | undefined;
  if (!Array.isArray(catalog?.data)) throw new Error("Invalid Magnitude model catalog");

  const models = catalog.data.flatMap((entry) => {
    if (!entry || typeof entry.id !== "string" || !entry.id) throw new Error("Missing Magnitude model ID");
    if (!entry.architecture?.output_modalities?.includes("text")) return [];
    const contextWindow = entry.context_length;
    const maxTokens = entry.top_provider?.max_completion_tokens;
    if (
      !Number.isSafeInteger(contextWindow) ||
      contextWindow < 1 ||
      typeof maxTokens !== "number" ||
      !Number.isSafeInteger(maxTokens) ||
      maxTokens < 1 ||
      maxTokens > contextWindow
    ) {
      throw new Error("Invalid Magnitude model token limits");
    }
    const input: ("text" | "image")[] = ["text"];
    if (entry.architecture.input_modalities?.includes("image")) input.push("image");
    return [
      {
        type: "chat" as const,
        id: entry.id,
        name: typeof entry.name === "string" && entry.name ? entry.name : entry.id,
        reasoning: false,
        input,
        cost: { input: 0, output: 0, cacheRead: 0, cacheWrite: 0 },
        contextWindow,
        maxTokens,
      },
    ];
  });
  pi.registerProvider("magnitude", { baseUrl, apiKey, api: "openai-completions", models });
  return models.length;
}

export default async function (pi: ExtensionAPI) {
  let pending: Promise<number> | undefined;
  const refresh = () =>
    (pending ??= registerCatalog(pi).finally(() => {
      pending = undefined;
    }));
  const message = (error: unknown) => (error instanceof Error ? error.message : "Magnitude discovery failed");

  pi.registerCommand("magnitude-refresh", {
    description: "Refresh the Magnitude model list",
    handler: async (_args, ctx) => {
      try {
        const count = await refresh();
        ctx.ui.notify(`Magnitude: ${count} models available`, "info");
      } catch (error) {
        ctx.ui.notify(message(error), "error");
      }
    },
  });

  try {
    await refresh();
  } catch (error) {
    pi.on("session_start", (_event, ctx) => {
      ctx.ui.notify(message(error), "warning");
    });
  }
}
