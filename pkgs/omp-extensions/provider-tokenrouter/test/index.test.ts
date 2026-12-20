import {expect, test} from "bun:test";
import type {ExtensionAPI, ProviderConfig} from "@oh-my-pi/pi-coding-agent";
import tokenrouterProvider from "../src/index.ts";

function providerRegister(): ProviderConfig {
	const providers = new Map<string, ProviderConfig>();
	tokenrouterProvider({
		registerProvider(id, config) { providers.set(id, config); },
	} as ExtensionAPI);
	expect([...providers.keys()]).toEqual(["tokenrouter"]);
	return providers.get("tokenrouter")!;
}

test("registration never stores key material or overrides the login key with a fixed header", async () => {
	const original = process.env.TOKENROUTER_API_KEY;
	try {
		process.env.TOKENROUTER_API_KEY = " ";
		expect(providerRegister().apiKey).toBeUndefined();
		process.env.TOKENROUTER_API_KEY = "env-key";
		const provider = providerRegister();
		expect(provider.apiKey).toBe("TOKENROUTER_API_KEY");
		expect(provider.baseUrl).toBe("https://api.tokenrouter.com/v1");
		expect(provider.api).toBe("openai-completions");
		expect(provider.authHeader).toBeUndefined();
		expect(provider.models).toBeUndefined();
		expect(JSON.stringify(provider)).not.toContain("env-key");
		expect(await provider.fetchDynamicModels!(undefined)).toEqual([]);
	} finally {
		if (original === undefined) delete process.env.TOKENROUTER_API_KEY;
		else process.env.TOKENROUTER_API_KEY = original;
	}
});

test("login validates a key against scoped chat access, not an inference or management endpoint", async () => {
	const calls: string[] = [];
	const id = "openai/gpt-4o-mini";
	const responses = [
		Response.json({data: [{id}]}),
		Response.json({success: true, group_ratio: {default: 1}, data: [{
			model_name: id, tags: "Text", quota_type: 0, model_ratio: 0.075, completion_ratio: 4,
			enable_groups: ["default"], supported_endpoint_types: ["openai"],
		}]}),
		Response.json({data: []}),
		new Response("invalid credential", {status: 401}),
	];
	const callbacks = {
		onAuth() { throw new Error("Unexpected OAuth redirect"); },
		onPrompt: async () => " pasted-key ",
		fetch: Object.assign(async (input: RequestInfo | URL, init?: RequestInit) => {
			const request = new Request(input, init);
			calls.push(new URL(request.url).pathname);
			if (calls.length === 1) expect(request.headers.get("Authorization")).toBe("Bearer pasted-key");
			return responses.shift()!;
		}, {preconnect: fetch.preconnect}),
	};
	const login = providerRegister().oauth!.login;
	expect(await login(callbacks)).toBe("pasted-key");
	expect(calls).toEqual(["/v1/models", "/backend-api/api/pricing"]);
	await expect(login(callbacks)).rejects.toThrow("No supported TokenRouter chat models");
	await expect(login(callbacks)).rejects.toThrow("HTTP 401");
	await expect(login({...callbacks, signal: AbortSignal.abort(new Error("cancelled"))})).rejects.toThrow("cancelled");
	expect(calls).toHaveLength(4);
});
