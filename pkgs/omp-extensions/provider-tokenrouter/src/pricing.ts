import type {ModelCost} from "@oh-my-pi/pi-ai";
import {finiteNumber, record} from "../../shared/index";

function rate(value: unknown, multiplier = 1): number {
	const number = finiteNumber(value);
	if (number === undefined || number < 0 || !Number.isFinite(number * multiplier)) {
		throw new Error("Invalid TokenRouter token price");
	}
	return number * multiplier;
}

function tierRates(value: unknown, threshold: number, group: number): [number, number] {
	const base = Array.isArray(value) ? record(value[0]) : undefined;
	const long = Array.isArray(value) ? record(value[1]) : undefined;
	if (!Array.isArray(value) || value.length !== 2 || finiteNumber(base?.minTokens) !== 0 ||
		finiteNumber(base?.maxTokens) !== threshold || finiteNumber(long?.minTokens) !== threshold ||
		long?.maxTokens !== null) {
		throw new Error("Unsupported TokenRouter price tiers");
	}
	return [rate(base?.pricePerUnit, group), rate(long.pricePerUnit, group)];
}

export function costBuild(row: Record<string, unknown>, group: number, tier: unknown): ModelCost {
	// The public card quotes USD per million in tiers, but $0.002 per thousand per ratio unit elsewhere.
	if (tier === undefined) {
		const input = rate(row.model_ratio, 2 * group);
		if (input > 0 && row.completion_ratio_configured === false) {
			throw new Error("Missing TokenRouter completion price");
		}
		return {
			input,
			output: rate(row.completion_ratio, input),
			cacheRead: row.cache_ratio === undefined ? input : rate(row.cache_ratio, input),
			cacheWrite: row.create_cache_ratio === undefined ? input : rate(row.create_cache_ratio, input),
		};
	}

	const tiers = record(tier);
	const threshold = Array.isArray(tiers?.input) ? finiteNumber(record(tiers.input[0])?.maxTokens) : undefined;
	if (!tiers || !threshold || !Number.isSafeInteger(threshold) || threshold < 0) {
		throw new Error("Invalid TokenRouter price threshold");
	}
	const input = tierRates(tiers.input, threshold, group);
	const output = tierRates(tiers.output, threshold, group);
	const read = tiers.cache_read === undefined ? input : tierRates(tiers.cache_read, threshold, group);
	const write = tiers.cache_write === undefined ? input : tierRates(tiers.cache_write, threshold, group);
	return {
		input: input[0], output: output[0], cacheRead: read[0], cacheWrite: write[0],
		longContext: {
			inputThreshold: threshold,
			input: input[1], output: output[1], cacheRead: read[1], cacheWrite: write[1],
		},
	};
}
