import {describe, expect, it} from "bun:test";
import {buildGeminiFreeModel, GEMINI_FREE_MODELS, getGeminiFreeDescriptor, parseGeminiFreeModels, staticGeminiFreeModels} from "../src/catalog.ts";
import geminiFreeProvider from "../src/index.ts";

describe("catalog", () => {
	it("curates the 2026-11 free-tier ids", () => {
		const ids = GEMINI_FREE_MODELS.map(d => d.id);
		expect(ids).toContain("gemini-4-hydrogen");
		expect(ids).toContain("gemini-3.8-flash");
		expect(ids).toContain("gemini-3.5-flash-lite");
		expect(ids).toContain("gemma-4-31b-it");
		// Paid-only ids must never be curated.
		expect(ids).not.toContain("gemini-4-carbon");
		expect(ids).not.toContain("gemini-3.1-pro-preview");
	});

	it("builds models on the google-generative-ai API with zero cost", () => {
		const model = buildGeminiFreeModel(GEMINI_FREE_MODELS[0]!, "https://example.com");
		expect(model.api).toBe("google-generative-ai");
		expect(model.provider).toBe("gemini-free");
		expect(model.cost.input).toBe(0);
		expect(model.baseUrl).toBe("https://example.com");
	});

	it("parses ListModels payloads down to curated free ids", () => {
		const body = {
			models: [
				{name: "models/gemini-3.8-flash", supportedGenerationMethods: ["generateContent"]},
				{name: "models/gemini-4-carbon", supportedGenerationMethods: ["generateContent"]},
				{name: "models/gemini-embedding-001", supportedGenerationMethods: ["embedContent"]},
				{name: "models/gemini-3.6-flash", supportedGenerationMethods: ["generateContent", "countTokens"]},
			],
		};
		const models = parseGeminiFreeModels(body, "https://example.com");
		expect(models.map(m => m.id).sort()).toEqual(["gemini-3.6-flash", "gemini-3.8-flash"]);
	});

	it("survives malformed ListModels payloads", () => {
		expect(parseGeminiFreeModels(null, "https://example.com")).toEqual([]);
		expect(parseGeminiFreeModels({}, "https://example.com")).toEqual([]);
		expect(parseGeminiFreeModels({models: "nope"}, "https://example.com")).toEqual([]);
	});

	it("static list matches the curated descriptors", () => {
		const models = staticGeminiFreeModels("https://example.com");
		expect(models.length).toBe(GEMINI_FREE_MODELS.length);
		for (const d of GEMINI_FREE_MODELS) expect(getGeminiFreeDescriptor(d.id)).toBeDefined();
	});
});

describe("provider registration", () => {
	it("registers a gemini-free provider", () => {
		const registered: string[] = [];
		const pi = {
			registerProvider: (id: string, _config: unknown) => registered.push(id),
			on: (_event: string, _handler: unknown) => {},
		};
		geminiFreeProvider(pi as never);
		expect(registered).toEqual(["gemini-free"]);
	});
});
