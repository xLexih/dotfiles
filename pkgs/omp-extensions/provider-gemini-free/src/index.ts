import type {ExtensionFactory} from "@oh-my-pi/pi-coding-agent";
import type {OAuthLoginCallbacks} from "@oh-my-pi/pi-ai/oauth/types";
import {buildGeminiFreeModel, GEMINI_FREE_MODELS, parseGeminiFreeModels, staticGeminiFreeModels} from "./catalog.ts";

const DEFAULT_BASE_URL = "https://generativelanguage.googleapis.com";

function resolveBaseUrl(): string {
	return process.env.GEMINI_BASE_URL?.trim().replace(/\/+$/, "") || DEFAULT_BASE_URL;
}

async function loginGemini(callbacks: OAuthLoginCallbacks): Promise<string> {
	const apiKey = (await callbacks.onPrompt({message: "Paste your Gemini API key (aistudio.google.com/apikey)", placeholder: "AIza..."})).trim();
	if (callbacks.signal?.aborted) throw new Error("Gemini login cancelled");
	if (!apiKey) throw new Error("A Gemini API key is required");
	callbacks.onProgress?.("Validating Gemini API key...");
	const response = await (callbacks.fetch ?? fetch)(`${resolveBaseUrl()}/v1beta/models`, {
		headers: {"x-goog-api-key": apiKey},
		signal: AbortSignal.timeout(15_000),
	});
	if (!response.ok) throw new Error(`Gemini API key validation failed (${response.status})`);
	return apiKey;
}

const geminiFreeProvider: ExtensionFactory = pi => {
	const baseUrl = resolveBaseUrl();

	pi.registerProvider("gemini-free", {
		baseUrl,
		api: "google-generative-ai" as never,
		// Static curated catalog; `fetchDynamicModels` filters the live
		// ListModels payload down to free-tier ids. A missing/invalid key
		// keeps the static list — quota errors surface on first call.
		models: staticGeminiFreeModels(baseUrl),
		...(process.env.GEMINI_API_KEY?.trim() ? {apiKey: process.env.GEMINI_API_KEY.trim()} : {}),
		oauth: {name: "Google AI Studio", login: loginGemini},
		fetchDynamicModels: async apiKey => {
			if (!apiKey?.trim()) return [];
			const response = await fetch(`${baseUrl}/v1beta/models`, {
				headers: {"x-goog-api-key": apiKey},
				signal: AbortSignal.timeout(10_000),
			});
			if (!response.ok) return [];
			// Live list filtered to curated free ids; fall back to the static
			// catalog when it parses to nothing.
			const live = parseGeminiFreeModels(await response.json(), baseUrl);
			return live.length ? live : staticGeminiFreeModels(baseUrl);
		},
	});
};

export default geminiFreeProvider;
export {GEMINI_FREE_MODELS, buildGeminiFreeModel};
