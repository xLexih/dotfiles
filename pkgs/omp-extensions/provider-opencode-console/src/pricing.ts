import type {ModelCost, TokenCost} from "@oh-my-pi/pi-ai/types";
import {finiteNumber, record} from "../../shared/index";

function multiplierRead(value: unknown, today: string): number | undefined {
  if (value === undefined) return 1;
  if (!Array.isArray(value)) return;
  let multiplier = 1;
  for (const item of value) {
    const rule = record(item);
    const when = record(rule?.when);
    if (!when) return;
    if (when.batch || when.service_tier) continue;
    const date = record(when.date);
    if (!date || Object.keys(when).length !== 1) return;
    if (Object.keys(date).some(key => key !== "gte" && key !== "lt")) return;
    if (typeof date.gte !== "string" && typeof date.lt !== "string") return;
    if (typeof date.gte === "string" && today < date.gte) continue;
    if (typeof date.lt === "string" && today >= date.lt) continue;
    const factor = finiteNumber(record(rule?.factor)?.text ?? rule?.factor);
    if (factor === undefined || factor <= 0) return;
    multiplier *= factor;
  }
  return multiplier;
}

function ratesRead(
  input: Record<string, unknown>,
  output: Record<string, unknown>,
  multiplier: number,
): TokenCost | undefined {
  const inputPrice = finiteNumber(input.price);
  const outputPrice = finiteNumber(output.price);
  if (!inputPrice || !outputPrice || inputPrice < 0 || outputPrice < 0) return;
  const cache = record(input.cache);
  if (input.cache !== undefined && !cache) return;
  const read = cache?.read === undefined ? 0 : finiteNumber(cache.read);
  const write = cache?.write === undefined ? 0 : finiteNumber(record(cache.write)?.["30m"] ?? cache.write);
  if (read === undefined || write === undefined || read < 0 || write < 0) return;
  const rates = {
    input: inputPrice * multiplier,
    output: outputPrice * multiplier,
    cacheRead: read * multiplier,
    cacheWrite: write * multiplier,
  };
  if (Object.values(rates).every(Number.isFinite)) return rates;
}

function thresholdRead(tier: Record<string, unknown>): number | undefined {
  const when = record(tier.when);
  const context = record(when?.context);
  if (!when || !context || Object.keys(when).length !== 1 || Object.keys(context).length !== 1) return;
  return finiteNumber(context.gt);
}

export function priceRead(value: unknown, today: string): ModelCost | undefined {
  const cost = record(value);
  const text = record(cost?.text);
  const input = record(text?.input);
  const output = record(text?.output);
  if (!input || !output || input.unit !== undefined || output.unit !== undefined) return;
  const multiplier = multiplierRead(cost?.multipliers, today);
  if (!multiplier) return;
  const base = ratesRead(input, output, multiplier);
  if (!base || (input.overrides === undefined && output.overrides === undefined)) return base;

  if (!Array.isArray(input.overrides) || !Array.isArray(output.overrides)) return;
  if (input.overrides.length !== 1 || output.overrides.length !== 1) return;
  const longInput = record(input.overrides[0]);
  const longOutput = record(output.overrides[0]);
  if (!longInput || !longOutput) return;
  const inputThreshold = thresholdRead(longInput);
  if (!inputThreshold || inputThreshold < 0 || !Number.isSafeInteger(inputThreshold)) return;
  if (inputThreshold !== thresholdRead(longOutput)) return;
  const long = ratesRead(longInput, longOutput, multiplier);
  if (long) return {...base, longContext: {...long, inputThreshold}};
}
