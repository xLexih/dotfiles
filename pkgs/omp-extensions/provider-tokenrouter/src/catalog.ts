import type {Model, ModelCost} from "@oh-my-pi/pi-ai";
import type {ProviderModelConfig} from "@oh-my-pi/pi-coding-agent";
import {finiteNumber, json, record} from "../../shared/index";
import {costBuild} from "./pricing.ts";

export const BASE_URL = "https://api.tokenrouter.com/v1";
const PRICING_URL = "https://tokenrouter-backend-api.tokenrouter.com/backend-api/api/pricing?sort_type=1";

type Route = {
	id: string;
	api: "openai-completions" | "openai-responses";
	access: Record<string, unknown>;
	cost: ModelCost;
};

function accessParse(body: unknown) {
	const response = record(body);
	if (!Array.isArray(response?.data) || response.error || response.success === false || response.has_more) {
		throw new Error("Invalid TokenRouter model list");
	}
	const access = new Map<string, Record<string, unknown>>();
	for (const entry of response.data) {
		const row = record(entry);
		if (typeof row?.id !== "string" || !row.id.trim() || row.id !== row.id.trim()) {
			throw new Error("Invalid TokenRouter model ID");
		}
		if (!access.has(row.id)) access.set(row.id, row);
	}
	return access;
}

function apiSelect(advertised: unknown, allowed: unknown): Route["api"] | undefined {
	if (!Array.isArray(advertised) || (allowed !== undefined && !Array.isArray(allowed))) return;
	for (const type of ["openai", "openai-response"]) {
		if (advertised.includes(type) && (!allowed || allowed.includes(type))) {
			return type === "openai" ? "openai-completions" : "openai-responses";
		}
	}
}

export async function routesFetch(key?: string, fetchImpl: typeof fetch = fetch, signal?: AbortSignal): Promise<Route[]> {
	const token = key?.trim();
	if (!token) return [];
	const options = {signal, redirect: "error", credentials: "omit"} as const;
	const access = accessParse(await json(`${BASE_URL}/models`, {
		...options,
		headers: {Authorization: `Bearer ${token}`},
	}, fetchImpl));
	if (!access.size) return [];

	const pricing = record(await json(PRICING_URL, options, fetchImpl));
	const ratio = finiteNumber(record(pricing?.group_ratio)?.default);
	const tiers = record(pricing?.tiered_pricing);
	if (pricing?.success !== true || pricing.error || !Array.isArray(pricing.data) ||
		(pricing.tiered_pricing !== undefined && !tiers) || ratio === undefined || ratio <= 0) {
		throw new Error("Invalid TokenRouter pricing catalog");
	}
	const routes: Route[] = [];
	for (const item of pricing.data) {
		const row = record(item);
		if (typeof row?.model_name !== "string" || !row.model_name.trim()) {
			throw new Error("Invalid TokenRouter pricing row");
		}
		const id = row.model_name;
		const entry = access.get(id);
		if (!entry || row.tags !== "Text" || finiteNumber(row.quota_type) !== 0) continue;
		const api = apiSelect(row.supported_endpoint_types, entry.supported_endpoint_types);
		if (!api || !Array.isArray(row.enable_groups) || !row.enable_groups.includes("default")) continue;
		const tier = tiers && Object.hasOwn(tiers, id) ? tiers[id] : undefined;
		routes.push({id, api, access: entry, cost: costBuild(row, ratio, tier)});
		access.delete(id);
	}
	return routes;
}

function limitParse(value: unknown): number | undefined {
	const limit = finiteNumber(value);
	if (limit !== undefined && Number.isSafeInteger(limit) && limit > 0) return limit;
}

type Reference = Pick<Model, "contextWindow" | "maxTokens" | "input" | "reasoning" | "supportsTools">;

export function modelBuild({id, api, access, cost}: Route, reference?: Reference) {
	// OMP 19's custom-model defaults apply when neither source specifies limits.
	const contextWindow = limitParse(access.context_length) ?? reference?.contextWindow ?? 128_000;
	const outputLimit = limitParse(access.max_output_tokens) ?? reference?.maxTokens ?? 16_384;
	const modalities = access.input_modalities ?? reference?.input;
	const reasoning = access.reasoning ?? access.supports_reasoning;
	return {
		id,
		name: typeof access.name === "string" && access.name.trim() ? access.name.trim() : id,
		api,
		cost,
		contextWindow,
		maxTokens: Math.min(contextWindow, outputLimit),
		input: Array.isArray(modalities) && modalities.includes("image") ? ["text", "image"] : ["text"],
		reasoning: typeof reasoning === "boolean" ? reasoning : reference?.reasoning,
		supportsTools: typeof access.supports_tools === "boolean" ? access.supports_tools : reference?.supportsTools,
		preferWebsockets: false,
		compat: api === "openai-completions" ? {
			supportsStore: false,
			supportsDeveloperRole: false,
			supportsUsageInStreaming: true,
			supportsStrictMode: false,
			maxTokensField: "max_tokens",
		} : {supportsStore: false, supportsConfigurationUpdate: false, supportsSteering: false},
	} satisfies ProviderModelConfig & {supportsTools?: boolean};
}
