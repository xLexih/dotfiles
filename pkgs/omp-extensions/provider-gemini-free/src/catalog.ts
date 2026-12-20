import type {Effort} from "@oh-my-pi/pi-ai";
import type {ProviderModelConfig} from "@oh-my-pi/pi-coding-agent";
import {finiteNumber, json, record} from "../../shared/index";

export const BASE_URL = "https://generativelanguage.googleapis.com/v1beta";

type Thinking = NonNullable<ProviderModelConfig["thinking"]>;

function levels(...efforts: `${Effort}`[]): Thinking {
	return {mode: "google-level", efforts: efforts as Effort[]};
}

const flash = levels("minimal", "low", "medium", "high");
const gemma = {...levels("minimal", "high"), suppressWhenOff: true};

// ListModels has no pricing or tier field. Review exact IDs against the sources in README.md.
const freeTier: Record<string, Thinking> = {
	"gemini-helium": levels("minimal", "low", "medium", "high", "xhigh"),
	"gemini-4-hydrogen": levels("low", "medium", "high", "xhigh"),
	"gemini-3.8-flash": levels("low", "medium", "high"),
	"gemini-3.6-flash": flash,
	"gemini-3.5-flash-lite": flash,
	"gemini-3.1-flash-lite": flash,
	"gemini-3-flash-preview": flash,
	"gemini-2.5-flash-lite": {mode: "budget", efforts: flash.efforts},
	"gemini-robotics-er-2-preview": flash,
	"gemma-4-31b-it": gemma,
	"gemma-4-26b-a4b-it": gemma,
};

function tokenLimit(value: unknown): number | undefined {
	const limit = finiteNumber(value);
	if (limit !== undefined && Number.isSafeInteger(limit) && limit > 0) return limit;
}

function modelParse(value: unknown): ProviderModelConfig | undefined {
	const model = record(value);
	if (typeof model?.name !== "string" || !model.name.startsWith("models/")) return;
	const id = model.name.slice("models/".length);
	if (!Object.hasOwn(freeTier, id)) return;
	const methods = model.supportedGenerationMethods;
	if (!Array.isArray(methods) || !methods.includes("generateContent")) return;
	const contextWindow = tokenLimit(model.inputTokenLimit);
	const maxTokens = tokenLimit(model.outputTokenLimit);
	if (!contextWindow || !maxTokens) return;
	const name = typeof model.displayName === "string" ? model.displayName.trim() : "";
	const reasoning = model.thinking !== false;
	return {
		id,
		name: `${name || id} (Free Tier assumed)`,
		input: ["text", "image"],
		reasoning,
		thinking: reasoning ? freeTier[id] : undefined,
		contextWindow,
		maxTokens,
		cost: {input: 0, output: 0, cacheRead: 0, cacheWrite: 0},
	};
}

export async function modelsFetch(
	key: string | undefined,
	fetchImpl = fetch,
	signal?: AbortSignal,
): Promise<ProviderModelConfig[]> {
	const apiKey = key?.trim();
	if (!apiKey) return [];
	const url = new URL(`${BASE_URL}/models`);
	url.searchParams.set("pageSize", "1000");
	const models = new Map<string, ProviderModelConfig>();
	const pages = new Set<string>();
	for (;;) {
		const page = record(await json(url.href, {
			headers: {"x-goog-api-key": apiKey},
			redirect: "error",
			signal,
		}, fetchImpl));
		if (!Array.isArray(page?.models)) throw new Error("Invalid Gemini ListModels response");
		for (const entry of page.models) {
			const model = modelParse(entry);
			if (model && !models.has(model.id)) models.set(model.id, model);
		}
		const token = page.nextPageToken;
		if (token === undefined || token === "") return [...models.values()];
		if (typeof token !== "string" || !token.trim() || pages.has(token)) {
			throw new Error("Invalid Gemini ListModels page token");
		}
		pages.add(token);
		url.searchParams.set("pageToken", token);
	}
}
