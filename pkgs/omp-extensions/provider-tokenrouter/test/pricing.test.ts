import {expect, test} from "bun:test";
import {costBuild} from "../src/pricing.ts";

const card = {model_ratio: "0.75", completion_ratio: 4, cache_ratio: "0.5", create_cache_ratio: 1.25};

test("ratio prices convert to USD per million once, including group and cache rates", () => {
	expect(costBuild(card, 0.5, undefined)).toEqual({input: 0.75, output: 3, cacheRead: 0.375, cacheWrite: 0.9375});
	expect(costBuild({...card, cache_ratio: 0}, 1, undefined).cacheRead).toBe(0);
	expect(costBuild({...card, model_ratio: 0, completion_ratio_configured: false}, 1, undefined)).toEqual({
		input: 0, output: 0, cacheRead: 0, cacheWrite: 0,
	});
});

test("a missing discount leaves prompt tokens at input price, not zero", () => {
	const row = {model_ratio: 0.15, completion_ratio: 4};
	expect(costBuild(row, 1, undefined)).toEqual({input: 0.3, output: 1.2, cacheRead: 0.3, cacheWrite: 0.3});
});

test("invalid ratios and overflow never turn into a free model", () => {
	for (const value of [null, " ", false, -1, Infinity, "NaN", Number.MAX_VALUE]) {
		expect(() => costBuild({...card, model_ratio: value}, 1, undefined)).toThrow("TokenRouter token price");
	}
	for (const row of [{}, {...card, completion_ratio: undefined}, {...card, cache_ratio: -1},
		{...card, create_cache_ratio: ""}, {...card, completion_ratio_configured: false}]) {
		expect(() => costBuild(row, 1, undefined)).toThrow("TokenRouter");
	}
});

function tiers(base: number, long: number) {
	return [
		{minTokens: 0, maxTokens: 272_000, pricePerUnit: base},
		{minTokens: 272_000, maxTokens: null, pricePerUnit: long},
	];
}

test("tier prices replace ratios rather than multiplying them", () => {
	const pricing = {input: tiers(8, 16), output: tiers(40, 60), cache_read: tiers(0.4, 0.8), cache_write: tiers(10, 20)};
	expect(costBuild(card, 1, pricing)).toEqual({
		input: 8, output: 40, cacheRead: 0.4, cacheWrite: 10,
		longContext: {inputThreshold: 272_000, input: 16, output: 60, cacheRead: 0.8, cacheWrite: 20},
	});
});

test("incomplete, discontinuous or unsupported tiers are not silently flattened", () => {
	const input = tiers(8, 16);
	const output = tiers(40, 60);
	for (const invalid of [null, {}, {input}, {input, output: [...output, output[1]]},
		{input, output: [output[0], {...output[1], minTokens: 275_000}]}, {input, output, cache_read: []}]) {
		expect(() => costBuild(card, 1, invalid)).toThrow("TokenRouter");
	}
});
