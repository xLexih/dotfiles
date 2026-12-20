import type {ProviderModelConfig} from "@oh-my-pi/pi-coding-agent";
import {finiteNumber, json, record} from "../../shared/index";
import {brokerCapabilities} from "./compat.ts";

export const OPENBROKER_BASE_URL = "https://api.openbroker.gonka.gg/v1";
export const BROKER_MODELS_URL = `${OPENBROKER_BASE_URL}/models`;
export const CHAIN_BASE_URL = "https://rpc.gonka.gg/chain-api/productscience/inference/inference";
export const CHAIN_MODELS_URL = `${CHAIN_BASE_URL}/models_all`;

const LOCAL_OUTPUT_BUDGET = 16_384;
const TOOL_PARSERS: Record<string, true> = {minimax_m2: true, deepseek_v4: true, glm47: true, kimi_k2: true};

type Row = Record<string, unknown>;
type BrokerModel = ProviderModelConfig & {omitMaxOutputTokens: boolean; supportsTools: boolean};

function tokenLimit(value: unknown, field: string): number {
  const count = finiteNumber(value);
  if (count === undefined || !Number.isSafeInteger(count) || count <= 0 ||
    (typeof value === "string" && !/^\d+$/.test(value))) {
    throw new Error(`invalid ${field}`);
  }
  return count;
}

function flagValue(args: string[], flag: string): string | undefined {
  let result: string | undefined;
  for (const [index, arg] of args.entries()) {
    if (arg !== flag && !arg.startsWith(`${flag}=`)) continue;
    const value = arg === flag ? args[index + 1] : arg.slice(flag.length + 1);
    if (!value?.trim() || value.startsWith("--") || result !== undefined) throw new Error(`invalid ${flag}`);
    result = value;
  }
  return result;
}

function outputLimit(row: Row): number | undefined {
  const direct = row.max_completion_tokens;
  const nested = record(row.top_provider)?.max_completion_tokens;
  if (direct === undefined && nested === undefined) return undefined;
  if (direct === undefined) return tokenLimit(nested, "top_provider.max_completion_tokens");
  const limit = tokenLimit(direct, "max_completion_tokens");
  if (nested !== undefined && tokenLimit(nested, "top_provider.max_completion_tokens") !== limit) {
    throw new Error("conflicting max_completion_tokens");
  }
  return limit;
}

function brokerModel(id: string, row: Row, chain: Row | undefined): BrokerModel {
  if (!chain) throw new Error("missing serving metadata");
  const args = chain.model_args;
  if (!Array.isArray(args) || !args.every(arg => typeof arg === "string")) throw new Error("invalid model_args");
  const contextWindow = tokenLimit(flagValue(args, "--max-model-len"), "--max-model-len");
  const output = outputLimit(row);
  const toolParser = flagValue(args, "--tool-call-parser");
  const supportsTools = !!toolParser && Object.hasOwn(TOOL_PARSERS, toolParser) && args.includes("--enable-auto-tool-choice");
  const capabilities = brokerCapabilities(flagValue(args, "--reasoning-parser"), supportsTools);
  const name = typeof row.name === "string" && row.name.trim() ? row.name.trim() : id;
  return {
    id,
    name: output === undefined ? `${name} (output limit unknown)` : name,
    input: ["text"],
    contextWindow,
    maxTokens: Math.min(output ?? LOCAL_OUTPUT_BUDGET, contextWindow),
    omitMaxOutputTokens: output === undefined,
    cost: {input: 0, output: 0, cacheRead: 0, cacheWrite: 0},
    ...capabilities,
  };
}

function textChat(row: Row): boolean {
  const architecture = record(row.architecture);
  for (const field of ["input_modalities", "output_modalities"]) {
    for (const modalities of [row[field], architecture?.[field]]) {
      if (modalities !== undefined && (!Array.isArray(modalities) || !modalities.includes("text"))) return false;
    }
  }
  return true;
}

function rowsById(entries: unknown[]): Map<string, Row | undefined> {
  const rows = new Map<string, Row | undefined>();
  for (const entry of entries) {
    const row = record(entry);
    if (typeof row?.id !== "string" || !row.id.trim()) continue;
    const id = row.id.trim();
    rows.set(id, rows.has(id) ? undefined : row);
  }
  return rows;
}

export function mergeBrokerModels(body: unknown, entries: unknown[], warn: (message: string) => void): BrokerModel[] {
  const data = record(body)?.data;
  if (!Array.isArray(data)) throw new Error("Invalid OpenBroker model list");
  const chain = rowsById(entries);
  const models: BrokerModel[] = [];
  const failures: string[] = [];
  for (const [id, row] of rowsById(data)) {
    if (row && !textChat(row)) continue;
    try {
      if (!row || (chain.has(id) && !chain.get(id))) throw new Error("duplicate model id");
      models.push(brokerModel(id, row, chain.get(id)));
    } catch (error) {
      failures.push(`${id}: ${error instanceof Error ? error.message : String(error)}`);
    }
  }
  if (failures.length) {
    const message = `OpenBroker skipped ${failures.join("; ")}`;
    if (!models.length) throw new Error(message);
    warn(message);
  }
  if (!models.length) throw new Error("OpenBroker returned no chat models");
  return models;
}

async function chainModels(signal: AbortSignal, fetchImpl: typeof fetch): Promise<unknown[]> {
  const entries: unknown[] = [];
  const seen = new Set<string>();
  let url = CHAIN_MODELS_URL;
  while (true) {
    const page = record(await json(url, {signal}, fetchImpl));
    if (!Array.isArray(page?.model)) throw new Error("Invalid Gonka serving catalog");
    entries.push(...page.model);
    const next = record(page.pagination)?.next_key;
    if (next == null || next === "") return entries;
    if (typeof next !== "string" || seen.has(next)) throw new Error("Invalid Gonka pagination key");
    seen.add(next);
    url = `${CHAIN_MODELS_URL}?pagination.key=${encodeURIComponent(next)}`;
  }
}

export async function fetchBrokerModels(fetchImpl: typeof fetch, warn: (message: string) => void): Promise<BrokerModel[]> {
  const signal = AbortSignal.timeout(10_000);
  const [broker, chain] = await Promise.all([
    json(BROKER_MODELS_URL, {signal}, fetchImpl),
    chainModels(signal, fetchImpl),
  ]);
  return mergeBrokerModels(broker, chain, warn);
}
