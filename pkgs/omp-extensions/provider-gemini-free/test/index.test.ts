import {describe, expect, it} from "bun:test";
import type {ExtensionAPI, ProviderConfig} from "@oh-my-pi/pi-coding-agent";
import {modelsFetch} from "../src/catalog.ts";
import geminiFreeProvider from "../src/index.ts";

const endpoint = "https://generativelanguage.googleapis.com/v1beta";
const flash = {
	name: "models/gemini-3.8-flash",
	displayName: "Gemini 3.8 Flash",
	supportedGenerationMethods: ["countTokens", "generateContent"],
	inputTokenLimit: 1_048_576,
	outputTokenLimit: 65_536,
	thinking: true,
};

function pages(...responses: Response[]) {
	const requests: Request[] = [];
	const fetchImpl = Object.assign(async (input: RequestInfo | URL, init?: RequestInit) => {
		requests.push(new Request(input, init));
		const response = responses.shift();
		if (!response) throw new Error("Unexpected Gemini request");
		return response;
	}, {preconnect: fetch.preconnect});
	return {requests, fetchImpl};
}

function providerRegister(): ProviderConfig {
	const providers = new Map<string, ProviderConfig>();
	geminiFreeProvider({
		registerProvider(id, config) { providers.set(id, config); },
	} as ExtensionAPI);
	expect([...providers.keys()]).toEqual(["gemini-free"]);
	return providers.get("gemini-free")!;
}

describe("Gemini ListModels", () => {
	it("uses the resolved key only in headers and follows opaque page tokens without duplicating rows", async () => {
		const token = "next?x=1+/&secret";
		const {fetchImpl, requests} = pages(
			Response.json({models: [flash], nextPageToken: token}),
			Response.json({models: [flash, {...flash, name: "models/gemini-4-hydrogen"}]}),
		);
		const models = await modelsFetch("  resolved-key\n", fetchImpl);
		expect(models.map(model => model.id)).toEqual(["gemini-3.8-flash", "gemini-4-hydrogen"]);
		expect(requests).toHaveLength(2);
		expect(requests[0]!.url).toBe(`${endpoint}/models?pageSize=1000`);
		const next = new URL(requests[1]!.url);
		expect(next.searchParams.get("pageToken")).toBe(token);
		expect(next.searchParams.get("pageSize")).toBe("1000");
		for (const request of requests) {
			expect(request.method).toBe("GET");
			expect(request.headers.get("x-goog-api-key")).toBe("resolved-key");
			expect(request.url).not.toContain("resolved-key");
			expect(request.redirect).toBe("error");
		}
		expect(JSON.stringify(models)).not.toContain("resolved-key");
	});

	it("requires an exact documented model, generateContent and usable live token limits", async () => {
		const invalid = [
			null, {}, {name: 42},
			...["gemini-4-carbon", "gemini-4-neon", "gemini-3.1-pro-preview", "gemini-flash-latest",
				"gemini-3.8-flash-tts", "gemini-3.1-flash-image", "gemini-embedding-001", "constructor"]
				.map(id => ({...flash, name: `models/${id}`})),
			{...flash, name: "gemini-3.8-flash"},
			{...flash, name: "tunedModels/gemini-3.8-flash"},
			{...flash, supportedGenerationMethods: undefined},
			{...flash, supportedGenerationMethods: "generateContent"},
			{...flash, supportedGenerationMethods: ["countTokens", "embedContent"]},
			{...flash, inputTokenLimit: undefined},
			{...flash, inputTokenLimit: -1},
			{...flash, outputTokenLimit: 0},
			{...flash, outputTokenLimit: 1.5},
			{...flash, outputTokenLimit: "Infinity"},
		];
		const {fetchImpl} = pages(Response.json({models: invalid}), Response.json({models: []}));
		expect(await modelsFetch("key", fetchImpl)).toEqual([]);
		expect(await modelsFetch("key", fetchImpl)).toEqual([]);
	});

	it("advertises Free Tier estimates and the model's actual limits, not paid rates or hardcoded capacities", async () => {
		const {fetchImpl} = pages(Response.json({models: [{
			...flash, inputTokenLimit: "131072", outputTokenLimit: 4096, thinking: false,
		}]}));
		const [model] = await modelsFetch("key", fetchImpl);
		expect(model).toMatchObject({
			id: "gemini-3.8-flash",
			name: "Gemini 3.8 Flash (Free Tier assumed)",
			input: ["text", "image"],
			contextWindow: 131_072,
			maxTokens: 4096,
			reasoning: false,
			cost: {input: 0, output: 0, cacheRead: 0, cacheWrite: 0},
		});
		expect(model?.thinking).toBeUndefined();
	});

	it("maps documented thinking controls to OMP 19 without sending unsupported levels", async () => {
		const ids = [
			"gemini-helium", "gemini-4-hydrogen", "gemini-3.8-flash", "gemini-3.6-flash",
			"gemini-3.5-flash-lite", "gemini-3.1-flash-lite", "gemini-3-flash-preview",
			"gemini-2.5-flash-lite", "gemini-robotics-er-2-preview", "gemma-4-31b-it", "gemma-4-26b-a4b-it",
		];
		const rows = ids.map(id => ({...flash, name: `models/${id}`, displayName: undefined}));
		const {fetchImpl} = pages(Response.json({models: rows}));
		const models = await modelsFetch("key", fetchImpl);
		expect(models.map(model => model.id)).toEqual(ids);
		const thinking = Object.fromEntries(models.map(model => [model.id, model.thinking]));
		expect(thinking["gemini-helium"]?.efforts).toEqual(["minimal", "low", "medium", "high", "xhigh"]);
		expect(thinking["gemini-4-hydrogen"]?.efforts).toEqual(["low", "medium", "high", "xhigh"]);
		expect(thinking["gemini-3.8-flash"]).toEqual({mode: "google-level", efforts: ["low", "medium", "high"]});
		expect(thinking["gemini-2.5-flash-lite"]?.mode).toBe("budget");
		expect(thinking["gemma-4-26b-a4b-it"]?.efforts).toEqual(["minimal", "high"]);
	});

	it("never returns a partial catalog after an error or a pagination loop", async () => {
		const first = () => Response.json({models: [flash], nextPageToken: "again"});
		for (const failure of [new Response(null, {status: 429}), first(), Response.json({models: "wrong"}),
			Response.json({models: [], nextPageToken: 4}), new Response("not json")]) {
			const {fetchImpl} = pages(first(), failure);
			await expect(modelsFetch("key", fetchImpl)).rejects.toThrow();
		}
	});
});

describe("Gemini Free Tier registration", () => {
	it("does not borrow a paid Google project or direct keys to an environment-supplied URL", async () => {
		const env = {GEMINI_API_KEY: "paid", GOOGLE_API_KEY: "paid", GEMINI_BASE_URL: "https://example.org", GEMINI_FREE_API_KEY: " "};
		const saved = Object.keys(env).map(name => [name, process.env[name]] as const);
		try {
			Object.assign(process.env, env);
			const provider = providerRegister();
			expect(provider.baseUrl).toBe(endpoint);
			expect(provider.api).toBe("google-generative-ai");
			expect(provider.apiKey).toBeUndefined();
			expect(provider.models).toBeUndefined();
			expect(provider.fetchDynamicModels).toBe(modelsFetch);
			process.env.GEMINI_FREE_API_KEY = "project-key";
			const configured = providerRegister();
			expect(configured.apiKey).toBe("GEMINI_FREE_API_KEY");
			expect(JSON.stringify(configured)).not.toContain("project-key");
			expect(await configured.fetchDynamicModels!(undefined)).toEqual([]);
			expect(await configured.fetchDynamicModels!("   ")).toEqual([]);
		} finally {
			for (const [name, value] of saved) {
				if (value === undefined) delete process.env[name];
				else process.env[name] = value;
			}
		}
	});

	it("validates login using the same filtered pages, not an inference request", async () => {
		const {fetchImpl, requests} = pages(
			Response.json({models: [], nextPageToken: "next"}),
			Response.json({models: [flash]}),
			Response.json({models: []}),
			new Response("private error", {status: 403}),
		);
		const callbacks = {
			onAuth: () => { throw new Error("Unexpected browser login"); },
			onPrompt: async () => " pasted-key ",
			fetch: fetchImpl,
		};
		const login = providerRegister().oauth!.login;
		expect(await login(callbacks)).toBe("pasted-key");
		expect(requests[1]!.headers.get("x-goog-api-key")).toBe("pasted-key");
		await expect(login(callbacks)).rejects.toThrow("No supported Gemini Free Tier models");
		await expect(login(callbacks)).rejects.toThrow("HTTP 403");
		await expect(login({...callbacks, onPrompt: async () => " "})).rejects.toThrow("required");
		await expect(login({...callbacks, signal: AbortSignal.abort()})).rejects.toThrow();
		expect(requests).toHaveLength(4);
	});
});
