import type {ProviderModelConfig} from "@oh-my-pi/pi-coding-agent";
import {finiteNumber} from "../../shared/index";
import type {Status} from "./api.ts";

type Cost = ProviderModelConfig["cost"];

function standardTier(expression: string): Cost | undefined {
  const match = /\btier\(\s*"standard"\s*,\s*([^()]*)\)/.exec(expression);
  if (!match) return;
  const terms = new Map<string, number>();
  for (const term of match[1]!.split("+")) {
    const parts = /^\s*(p|c|cr|cc|cc1h)\s*\*\s*(\d+(?:\.\d+)?|\.\d+)\s*$/.exec(term);
    if (!parts || terms.has(parts[1]!)) return;
    const value = finiteNumber(parts[2]);
    if (value === undefined) return;
    terms.set(parts[1]!, value);
  }
  const input = terms.get("p");
  const output = terms.get("c");
  if (input === undefined || output === undefined) return;
  return {
    input, output,
    cacheRead: terms.get("cr") ?? input,
    cacheWrite: terms.get("cc") ?? terms.get("cc1h") ?? input,
  };
}

function unitCost(row: Record<string, unknown>, quotaPerUnit: number): Cost | undefined {
  if (row.billing_mode === "tiered_expr" || row.billing_expr) {
    if (typeof row.billing_expr === "string") return standardTier(row.billing_expr);
    return;
  }
  if (row.billing_mode && row.billing_mode !== "ratio") return;
  const model = finiteNumber(row.model_ratio);
  const completion = finiteNumber(row.completion_ratio);
  const read = finiteNumber(row.cache_ratio ?? 1);
  const write = finiteNumber(row.create_cache_ratio ?? 1);
  if (model === undefined || completion === undefined || read === undefined || write === undefined) return;
  const input = model * 1_000_000 / quotaPerUnit;
  return {input, output: input * completion, cacheRead: input * read, cacheWrite: input * write};
}

export function costUsd(row: Record<string, unknown>, groupRatio: number, status: Status): Cost | undefined {
  const cost = unitCost(row, status.quotaPerUnit);
  if (!cost) return;
  const multiplier = groupRatio * status.usdPerUnit;
  const usd = {
    input: cost.input * multiplier,
    output: cost.output * multiplier,
    cacheRead: cost.cacheRead * multiplier,
    cacheWrite: cost.cacheWrite * multiplier,
  };
  if (Object.values(usd).every(price => Number.isFinite(price) && price >= 0)) return usd;
}
