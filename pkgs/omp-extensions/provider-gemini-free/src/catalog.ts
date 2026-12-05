import type {Model} from "@oh-my-pi/pi-ai";

/**
 * Google Gemini API (AI Studio) free-tier model catalog.
 *
 * Free of charge on the standard tier as of 2026-11-27 per
 * https://ai.google.dev/gemini-api/docs/pricing. ListModels carries no
 * tier/pricing field, so the free set is curated here; 429s with a
 * `-FreeTier` quota id confirm eligibility at runtime.
 *
 * All calls go through omp's built-in `google-generative-ai` API
 * (`@google/genai` SDK, `POST {baseUrl}/v1beta/models/{model}:streamGenerateContent?alt=sse`,
 * key as `x-goog-api-key`) — no custom client.
 */

export interface GeminiFreeModelDescriptor {
	id: string;
	name: string;
	contextWindow: number;
	maxTokens: number;
	/** Free tier — costs are display-only zeros. */
	cost: {input: number; output: number; cacheRead: number; cacheWrite: number};
	reasoning: boolean;
	input: ("text" | "image")[];
	highContextWarnTokens: number;
	highContextHint: "preferred" | "acceptable" | "avoid";
}

const ZERO_COST = {input: 0, output: 0, cacheRead: 0, cacheWrite: 0};

export const GEMINI_FREE_MODELS: readonly GeminiFreeModelDescriptor[] = [
	// Gemini 4 Hydrogen: GA 2026-11-12, free tier 5 RPM / 20 RPD per
	// https://ai.google.dev/gemini-api/docs/rate-limits (via AI Studio).
	// Takes text, image, video, audio and PDF input; implicit caching only.
	{id: "gemini-4-hydrogen", name: "Gemini 4 Hydrogen (free)", contextWindow: 1_048_576, maxTokens: 65_536, cost: ZERO_COST, reasoning: true, input: ["text", "image"], highContextWarnTokens: 200_000, highContextHint: "acceptable"},
	// Current flash generation; grounding search is not available on the free tier.
	{id: "gemini-3.8-flash", name: "Gemini 3.8 Flash (free)", contextWindow: 1_048_576, maxTokens: 65_536, cost: ZERO_COST, reasoning: true, input: ["text", "image"], highContextWarnTokens: 200_000, highContextHint: "acceptable"},
	{id: "gemini-3.6-flash", name: "Gemini 3.6 Flash (free)", contextWindow: 1_048_576, maxTokens: 65_536, cost: ZERO_COST, reasoning: true, input: ["text", "image"], highContextWarnTokens: 200_000, highContextHint: "acceptable"},
	// Flash-Lite variants: context caching not available on the free tier.
	{id: "gemini-3.5-flash-lite", name: "Gemini 3.5 Flash Lite (free)", contextWindow: 1_048_576, maxTokens: 65_536, cost: ZERO_COST, reasoning: true, input: ["text", "image"], highContextWarnTokens: 200_000, highContextHint: "acceptable"},
	{id: "gemini-3.1-flash-lite", name: "Gemini 3.1 Flash Lite (free)", contextWindow: 1_048_576, maxTokens: 65_536, cost: ZERO_COST, reasoning: true, input: ["text", "image"], highContextWarnTokens: 200_000, highContextHint: "acceptable"},
	// Open-weight Gemma 4 models are free-tier only (no paid column).
	{id: "gemma-4-31b-it", name: "Gemma 4 31B (free)", contextWindow: 131_072, maxTokens: 8_192, cost: ZERO_COST, reasoning: false, input: ["text"], highContextWarnTokens: 100_000, highContextHint: "acceptable"},
];

const DESCRIPTORS_BY_ID = new Map(GEMINI_FREE_MODELS.map(d => [d.id, d]));

/** Return the descriptor for a curated free id, or `undefined`. */
export function getGeminiFreeDescriptor(id: string): GeminiFreeModelDescriptor | undefined {
	return DESCRIPTORS_BY_ID.get(id);
}

/** Build a typed `Model<"google-generative-ai">` entry for OMP's registry. */
export function buildGeminiFreeModel(descriptor: GeminiFreeModelDescriptor, baseUrl: string): Model<"google-generative-ai"> {
	return {
		id: descriptor.id,
		name: descriptor.name,
		provider: "gemini-free",
		baseUrl,
		api: "google-generative-ai",
		reasoning: descriptor.reasoning,
		input: descriptor.input,
		cost: descriptor.cost,
		contextWindow: descriptor.contextWindow,
		maxTokens: descriptor.maxTokens,
		highContextWarnTokens: descriptor.highContextWarnTokens,
		highContextHint: descriptor.highContextHint,
	} as Model<"google-generative-ai">;
}

/** Static curated list — registration-time catalog before discovery runs. */
export function staticGeminiFreeModels(baseUrl: string): Model<"google-generative-ai">[] {
	return GEMINI_FREE_MODELS.map(d => buildGeminiFreeModel(d, baseUrl));
}

/**
 * Filter the live ListModels payload down to curated free ids. Unknown ids
 * are skipped — they are paid-only or capability models until the pricing
 * page says otherwise.
 */
export function parseGeminiFreeModels(body: unknown, baseUrl: string): Model<"google-generative-ai">[] {
	if (!body || typeof body !== "object") return [];
	const models = (body as Record<string, unknown>).models;
	if (!Array.isArray(models)) return [];
	const seen = new Set<string>();
	const out: Model<"google-generative-ai">[] = [];
	for (const entry of models) {
		if (!entry || typeof entry !== "object") continue;
		const raw = (entry as Record<string, unknown>).name;
		if (typeof raw !== "string") continue;
		const id = raw.startsWith("models/") ? raw.slice("models/".length) : raw;
		if (seen.has(id) || !DESCRIPTORS_BY_ID.has(id)) continue;
		const descriptor = DESCRIPTORS_BY_ID.get(id)!;
		// Only callable generation models, not tuning/embedding variants.
		const methods = (entry as Record<string, unknown>).supportedGenerationMethods;
		if (Array.isArray(methods) && !methods.includes("generateContent")) continue;
		seen.add(id);
		out.push(buildGeminiFreeModel(descriptor, baseUrl));
	}
	return out;
}
