import type {ProviderModelConfig} from "@oh-my-pi/pi-coding-agent";
import {finiteNumber, json, record} from "../../shared/index";
import {baseUrl} from "./account";

const modelId = /^[a-z0-9][a-z0-9._-]*\/[a-z0-9][a-z0-9._-]*$/i;
const excluded = /^(?:cline-free|cline-cloud|cline-pass)\/|(?:^|[-_/])free(?:$|[-_])|guard|moderation|content-safety/i;

function tokenLimit(value: unknown) {
  const limit = finiteNumber(value);
  return limit !== undefined && Number.isSafeInteger(limit) && limit > 0 ? limit : undefined;
}

function millionRate(value: unknown) {
  const rate = finiteNumber(value);
  if (rate === undefined || rate < 0) return;
  const price = rate * 1_000_000;
  if (Number.isFinite(price)) return price;
}

function modelRead(row: Record<string, unknown>, id: string): ProviderModelConfig | undefined {
  const parameters = row.supported_parameters;
  const architecture = record(row.architecture);
  const inputs = architecture?.input_modalities;
  const outputs = architecture?.output_modalities;
  if (!Array.isArray(parameters) || !parameters.includes("tools")) return;
  if (!Array.isArray(inputs) || !inputs.includes("text")) return;
  if (!Array.isArray(outputs) || outputs.length !== 1 || outputs[0] !== "text") return;
  if (!parameters.includes("max_tokens") && !parameters.includes("max_completion_tokens")) return;
  if (row.expiration_date != null && (typeof row.expiration_date !== "string" ||
      !(Date.parse(row.expiration_date) > Date.now()))) return;

  const top = record(row.top_provider);
  const context = tokenLimit(row.context_length ?? top?.context_length);
  const topContext = tokenLimit(top?.context_length ?? context);
  const maxTokens = tokenLimit(top?.max_completion_tokens);
  if (!context || !topContext || !maxTokens) return;
  const contextWindow = Math.min(context, topContext);
  if (maxTokens > contextWindow) return;

  const pricing = record(row.pricing);
  if (!pricing) return;
  const input = millionRate(pricing.prompt);
  const output = millionRate(pricing.completion);
  if (!input || !output) return;
  const cacheRead = millionRate(pricing.input_cache_read ?? pricing.prompt);
  const cacheWrite = millionRate(pricing.input_cache_write ?? pricing.prompt);
  if (cacheRead === undefined || cacheWrite === undefined) return;

  const effort = parameters.includes("reasoning_effort");
  return {
    id,
    name: typeof row.name === "string" && row.name.trim() ? row.name.trim() : id,
    input: inputs.includes("image") ? ["text", "image"] : ["text"],
    reasoning: effort || parameters.includes("reasoning") || parameters.includes("include_reasoning"),
    contextWindow,
    maxTokens,
    cost: {input, output, cacheRead, cacheWrite},
    compat: {
      supportsDeveloperRole: false,
      supportsStore: false,
      supportsUsageInStreaming: false,
      supportsStrictMode: false,
      supportsReasoningEffort: effort,
      supportsToolChoice: parameters.includes("tool_choice"),
      maxTokensField: parameters.includes("max_completion_tokens") ? "max_completion_tokens" : "max_tokens",
    },
  };
}

export async function modelsFetch(fetchImpl: typeof fetch = fetch): Promise<ProviderModelConfig[]> {
  const [catalog, promotions] = await Promise.all([
    json(`${baseUrl}/ai/cline/models`, {}, fetchImpl),
    json(`${baseUrl}/ai/cline/recommended-models`, {}, fetchImpl),
  ]);
  const rows = Array.isArray(catalog) ? catalog : record(catalog)?.data;
  const details = record(record(promotions)?.data) ?? record(promotions);
  if (!Array.isArray(rows) || !Array.isArray(details?.free)) throw new Error("Invalid Cline catalog");
  const seen = new Set<string>();
  for (const entry of details.free) {
    const id = record(entry)?.id;
    if (typeof id !== "string" || !id.trim()) throw new Error("Invalid Cline free-model list");
    seen.add(id.trim());
  }
  const models: ProviderModelConfig[] = [];
  for (const entry of rows) {
    const row = record(entry);
    const id = row?.id;
    if (!row || typeof id !== "string" || !modelId.test(id) || excluded.test(id) || seen.has(id)) continue;
    const model = modelRead(row, id);
    if (!model) continue;
    seen.add(id);
    models.push(model);
  }
  return models;
}
