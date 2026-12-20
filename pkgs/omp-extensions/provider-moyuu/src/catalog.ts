import type {ProviderModelConfig} from "@oh-my-pi/pi-coding-agent";
import {finiteNumber, record} from "../../shared/index";
import {pricingFetch, statusFetch, strings, tokenBlock, usageFetch, visibleIdsFetch} from "./api.ts";
import {compat} from "./compat.ts";
import {costUsd} from "./pricing.ts";

type Entry = {row: Record<string, unknown>; groups: string[]};

const limits: [RegExp, number, number][] = [
  [/^claude-/i, 200_000, 64_000],
  [/^(gpt-|codex-)/i, 272_000, 128_000],
  [/^gemini-/i, 1_048_576, 65_536],
  [/^(genie-|glm-)/i, 1_048_576, 16_384],
  [/^deepseek-/i, 163_840, 16_384],
  [/^grok-/i, 256_000, 16_384],
  [/^minimax/i, 204_800, 16_384],
];

function groupEstimate(entries: Map<string, Entry>, ratios: Map<string, number>) {
  let best: string | undefined;
  let highest = 0;
  for (const [group, ratio] of ratios) {
    if (group === "auto" || ratio <= highest) continue;
    if (entries.values().every(entry => entry.groups.includes(group))) {
      best = group;
      highest = ratio;
    }
  }
  return best ?? "auto";
}

export async function catalogFetch(key: string, forcedGroup: string | undefined, fetchImpl: typeof fetch) {
  const [ids, usage, pricing, status] = await Promise.all([
    visibleIdsFetch(key, fetchImpl), usageFetch(key, fetchImpl), pricingFetch(fetchImpl), statusFetch(fetchImpl),
  ]);
  const blocked = tokenBlock(usage);
  if (blocked) throw new Error(blocked);
  const entries = new Map<string, Entry>();
  for (const value of pricing.data) {
    const row = record(value);
    const id = typeof row?.model_name === "string" ? row.model_name.trim() : "";
    if (!row || !ids.has(id) || (usage.limits && !usage.limits.has(id)) || entries.has(id)) continue;
    const groups = strings(row.enable_groups);
    if (groups.some(group => pricing.groups.has(group))) entries.set(id, {row, groups});
  }
  if (forcedGroup && forcedGroup !== "auto" && !pricing.groups.has(forcedGroup)) {
    throw new Error("Unknown MOYUU_GROUP; check Moyuu pricing");
  }

  const models: ProviderModelConfig[] = [];
  if (!entries.size) return {models, group: undefined, limits: usage.limits};
  const group = forcedGroup ?? groupEstimate(entries, pricing.groups);
  for (const [id, {row, groups}] of entries) {
    if (finiteNumber(row.quota_type) !== 0 || /image|video/i.test(id)) continue;
    if (!strings(row.supported_endpoint_types).includes("openai")) continue;
    const route = group === "auto" ? pricing.auto.find(name => groups.includes(name)) : group;
    if (!route || !groups.includes(route)) continue;
    const ratio = pricing.groups.get(route);
    if (ratio === undefined) continue;
    const cost = costUsd(row, ratio, status);
    if (!cost) continue;
    const family = limits.find(([pattern]) => pattern.test(id));
    models.push({
      id, name: id, compat, cost,
      input: /^(claude|gpt|gemini|grok)-/i.test(id) ? ["text", "image"] : ["text"],
      contextWindow: family?.[1] ?? 131_072,
      maxTokens: family?.[2] ?? 16_384,
    });
  }
  models.sort((a, b) => a.id.localeCompare(b.id));
  return {models, group, limits: usage.limits};
}
