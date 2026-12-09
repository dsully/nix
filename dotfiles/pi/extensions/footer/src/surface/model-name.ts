const RATE = String.raw`<?\$[\d.]+ in / <?\$[\d.]+ out`;
const BARE_PRICE = new RegExp(String.raw` \(${RATE}\)$`);
const TAGGED_PRICE = new RegExp(String.raw` · ${RATE}\)$`);

function stripPrice(name: string): string {
  return name.replace(BARE_PRICE, "").replace(TAGGED_PRICE, ")");
}

export function shortenModel(modelId: string | undefined, modelName?: string): string {
  const preferredName = modelName ? stripPrice(modelName.trim()) : "";
  if (!modelId) return preferredName || "no-model";
  if (preferredName) return preferredName;
  let id = modelId;
  id = id.replace(/^claude-/, "");
  id = id.replace(/^anthropic[/:]/, "");
  id = id.replace(/-20\d{6,8}$/, "");
  id = id.replace(/-latest$/, "");
  id = id.replace(/-/g, " ");
  id = id.replace(/\bsonnet\b/i, "Sonnet");
  id = id.replace(/\bopus\b/i, "Opus");
  id = id.replace(/\bhaiku\b/i, "Haiku");
  id = id.replace(/\bgpt\b/i, "GPT");
  id = id.replace(/\bglm\b/i, "GLM");
  return id.trim() || modelId;
}
