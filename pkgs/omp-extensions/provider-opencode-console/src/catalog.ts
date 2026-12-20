import type {ProviderModelConfig} from "@oh-my-pi/pi-coding-agent";
import {finiteNumber, record, request} from "../../shared/index";
import {priceRead} from "./pricing.ts";

const modelsUrl = "https://opencode.ai/inference/v1/models";

function modelRead(value: unknown, today: string): ProviderModelConfig | undefined {
  const row = record(value);
  if (row?.type !== "chat") return;
  const {id, name} = row;
  if (typeof id !== "string" || !id.trim() || id === "big-pickle" || id.endsWith("-free")) return;
  if (typeof name !== "string" || !name.trim()) return;

  const capabilities = record(row.capabilities);
  if (record(capabilities?.tools)?.supported !== true) return;
  const reasoning = record(capabilities?.reasoning)?.supported;
  if (typeof reasoning !== "boolean") return;
  const modalities = record(row.modalities);
  const input = modalities?.input;
  const output = modalities?.output;
  if (!Array.isArray(input) || !input.includes("text") || !Array.isArray(output) || !output.includes("text")) return;

  const limit = record(row.limit);
  const contextWindow = finiteNumber(limit?.context);
  const maxTokens = finiteNumber(limit?.output);
  if (!contextWindow || !maxTokens || !Number.isSafeInteger(contextWindow) || !Number.isSafeInteger(maxTokens)) return;
  if (maxTokens < 1 || maxTokens > contextWindow) return;
  const cost = priceRead(row.cost, today);
  if (!cost) return;

  const vision = input.some(m => typeof m === "string" && (m === "image" || m.startsWith("image/")));
  return {
    id,
    name: `${name.trim()} (paid)`,
    reasoning,
    input: vision ? ["text", "image"] : ["text"],
    cost,
    contextWindow,
    maxTokens,
  };
}

export async function catalogFetch(
  key: string,
  fetchImpl: typeof fetch = fetch,
  signal?: AbortSignal,
): Promise<{models: ProviderModelConfig[]; denied?: string}> {
  const response = await request(modelsUrl, {
    headers: {Authorization: `Bearer ${key}`},
    redirect: "error",
    signal,
  }, fetchImpl, 12_000);
  if (!response.ok) {
    await response.body?.cancel();
    const message = `OpenCode Console model discovery failed (HTTP ${response.status})`;
    if (response.status === 401 || response.status === 403) {
      return {models: [], denied: `${message}. Check the key and Models Read permission.`};
    }
    throw new Error(message);
  }

  const data = record(await response.json())?.data;
  if (!Array.isArray(data)) throw new Error("Invalid OpenCode Console model list");
  const today = new Date().toISOString().slice(0, 10);
  const models = new Map<string, ProviderModelConfig>();
  for (const item of data) {
    const model = modelRead(item, today);
    if (model) models.set(model.id, model);
  }
  return {models: [...models.values()]};
}
