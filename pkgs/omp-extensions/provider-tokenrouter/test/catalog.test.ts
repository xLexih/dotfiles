import {describe, expect, it} from "bun:test";
import {modelBuild, routesFetch} from "../src/catalog.ts";

const card = {
	model_name: "z-ai/glm-5.3-flash",
	tags: "Text",
	quota_type: 0,
	model_ratio: 0.0375,
	completion_ratio: 3.3333333333333335,
	cache_ratio: 0.2,
	enable_groups: ["default", "vip"],
	supported_endpoint_types: ["openai", "openai-response"],
};
const pricing = {success: true, group_ratio: {default: 1, vip: 0.5}, data: [card]};
const access = {data: [{id: card.model_name}]};

function catalog(...responses: Response[]) {
	const requests: Request[] = [];
	const fetchImpl = Object.assign(async (input: RequestInfo | URL, init?: RequestInit) => {
		expect(init?.credentials).toBe("omit");
		requests.push(new Request(input, init));
		const response = responses.shift();
		if (!response) throw new Error("Unexpected TokenRouter request");
		return response;
	}, {preconnect: fetch.preconnect});
	return {fetchImpl, requests};
}

describe("TokenRouter model discovery", () => {
	it("sends the resolved credential only to the model list and matches exact IDs once", async () => {
		const {fetchImpl, requests} = catalog(
			Response.json({data: [...access.data, ...access.data, {id: "uncatalogued"}]}),
			Response.json({...pricing, data: [{...card, model_name: "public-only"}, card, card]}),
		);
		const routes = await routesFetch("  scoped-key\n", fetchImpl);
		expect(routes.map(route => route.id)).toEqual([card.model_name]);
		expect(requests.map(request => request.url)).toEqual([
			"https://api.tokenrouter.com/v1/models",
			"https://tokenrouter-backend-api.tokenrouter.com/backend-api/api/pricing?sort_type=1",
		]);
		expect(requests[0]!.headers.get("Authorization")).toBe("Bearer scoped-key");
		expect(requests[1]!.headers.has("Authorization")).toBeFalse();
		for (const request of requests) {
			expect(request.method).toBe("GET");
			expect(request.redirect).toBe("error");
		}
	});

	it("admits new routes and intersects both endpoint lists, never using an unsupported transport", async () => {
		const cards = [
			{model_name: "new-chat"},
			{model_name: "restricted"},
			{model_name: "responses", supported_endpoint_types: ["openai-response"]},
			{model_name: "native-only", supported_endpoint_types: ["anthropic", "gemini"]},
			{model_name: "denied"},
			{model_name: "image", tags: "Text,Image"},
			{model_name: "video", tags: "Video"},
			{model_name: "embedding", supported_endpoint_types: ["embeddings"]},
			{model_name: "per-request", quota_type: 1},
			{model_name: "unknown-price-group", enable_groups: ["vip"]},
		].map(row => ({...card, ...row}));
		const {fetchImpl} = catalog(Response.json({data: cards.map(({model_name: id}) => ({
			id,
			supported_endpoint_types: id === "restricted" ? ["openai-response"] : id === "denied" ? [] : undefined,
		}))}), Response.json({...pricing, data: cards}));
		const routes = await routesFetch("key", fetchImpl);
		expect(routes.map(({id, api}) => [id, api])).toEqual([
			["new-chat", "openai-completions"], ["restricted", "openai-responses"], ["responses", "openai-responses"],
		]);
	});

	it("never resurrects a retired route or reuses another key's list", async () => {
		const {fetchImpl, requests} = catalog(
			Response.json(access), Response.json(pricing),
			Response.json({data: [{id: "z-ai/glm-5.3-free"}]}), Response.json(pricing),
			Response.json({data: []}),
		);
		expect(await routesFetch("a", fetchImpl)).toHaveLength(1);
		expect(await routesFetch("b", fetchImpl)).toEqual([]);
		expect(await routesFetch("c", fetchImpl)).toEqual([]);
		expect(await routesFetch(undefined, fetchImpl)).toEqual([]);
		expect(await routesFetch("  ", fetchImpl)).toEqual([]);
		expect(requests.map(request => request.headers.get("Authorization"))).toEqual([
			"Bearer a", null, "Bearer b", null, "Bearer c",
		]);
	});

	it("rejects transport and schema failures instead of returning a fallback or exposing response bodies", async () => {
		for (const status of [401, 403, 429, 503]) {
			const {fetchImpl} = catalog(new Response("sensitive", {status}));
			await expect(routesFetch("key", fetchImpl)).rejects.toThrow(new RegExp(`^HTTP ${status}$`));
		}
		for (const body of [null, {}, {data: false}, {data: [{id: ""}]}, {data: [null]},
			{...access, error: {}}, {...access, success: false}, {...access, has_more: true}]) {
			await expect(routesFetch("key", catalog(Response.json(body)).fetchImpl)).rejects.toThrow("TokenRouter model");
		}
		const denied = catalog(Response.json(access), new Response("sensitive", {status: 502}));
		await expect(routesFetch("key", denied.fetchImpl)).rejects.toThrow(/^HTTP 502$/);
		for (const body of [null, {...pricing, success: false}, {...pricing, data: {}}, {...pricing, group_ratio: {}},
			{...pricing, data: [null]}, {...pricing, tiered_pricing: []}, {...pricing, error: "denied"}]) {
			const {fetchImpl} = catalog(Response.json(access), Response.json(body));
			await expect(routesFetch("key", fetchImpl)).rejects.toThrow("TokenRouter pricing");
		}
	});
});

describe("TokenRouter model capabilities", () => {
	const reference = {contextWindow: 200_000, maxTokens: 8192, input: ["text", "image"] as ("text" | "image")[], reasoning: true};

	it("uses host capabilities without inheriting host prices, IDs or request routing", async () => {
		const {fetchImpl} = catalog(Response.json(access), Response.json(pricing));
		const [route] = await routesFetch("key", fetchImpl);
		const model = modelBuild(route!, reference);
		expect(model).toMatchObject({
			...reference, id: card.model_name, name: card.model_name, api: "openai-completions",
			cost: {input: 0.075, output: 0.25, cacheRead: 0.015},
			compat: {supportsStore: false, supportsUsageInStreaming: true, maxTokensField: "max_tokens"},
		});
		expect(model).not.toHaveProperty("headers");
		expect(model.compat).not.toHaveProperty("streamFirstEventTimeoutMs");
		expect(modelBuild(route!).reasoning).toBeUndefined();
	});

	it("respects more restrictive live capabilities and output limits", async () => {
		const entry = {
			id: card.model_name, name: "  Scoped  ", context_length: "4096", max_output_tokens: "1024",
			input_modalities: ["text"], supports_reasoning: false, supports_tools: false,
			supported_endpoint_types: ["openai-response"],
		};
		const {fetchImpl} = catalog(Response.json({data: [entry]}), Response.json(pricing));
		const [route] = await routesFetch("key", fetchImpl);
		expect(modelBuild(route!, reference)).toMatchObject({
			name: "Scoped", api: "openai-responses", contextWindow: 4096, maxTokens: 1024,
			input: ["text"], reasoning: false, supportsTools: false, preferWebsockets: false,
			compat: {supportsConfigurationUpdate: false},
		});
	});
});
