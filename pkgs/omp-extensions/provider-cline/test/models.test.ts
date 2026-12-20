import {describe, expect, it} from "bun:test";
import {modelsFetch} from "../src/models";

const chat = {
  id: "org/chat",
  name: "Chat",
  context_length: 128_000,
  top_provider: {context_length: 64_000, max_completion_tokens: 8192},
  supported_parameters: ["tools", "tool_choice", "max_tokens", "reasoning", "reasoning_effort"],
  architecture: {input_modalities: ["text", "image"], output_modalities: ["text"]},
  pricing: {prompt: "0.0000025", completion: "0.00001", input_cache_read: "0.00000125", input_cache_write: 0},
};

function catalogRead(catalog: unknown, promotions: unknown = {free: []}) {
  return modelsFetch((async (url, init) => {
    expect(init?.headers).toBeUndefined();
    expect(init?.signal).toBeInstanceOf(AbortSignal);
    if (url === "https://api.cline.bot/api/v1/ai/cline/models") return Response.json(catalog);
    expect(url).toBe("https://api.cline.bot/api/v1/ai/cline/recommended-models");
    return Response.json(promotions);
  }) as typeof fetch);
}

describe("Cline public catalog", () => {
  it("maps live capabilities and per-token prices to OMP rates without leaking credentials", async () => {
    const models = await catalogRead({data: [chat, chat]});
    expect(models).toHaveLength(1);
    expect(models[0]).toMatchObject({
      id: "org/chat",
      name: "Chat",
      input: ["text", "image"],
      reasoning: true,
      contextWindow: 64_000,
      maxTokens: 8192,
      cost: {input: 2.5, output: 10, cacheRead: 1.25, cacheWrite: 0},
      compat: {
        supportsDeveloperRole: false, supportsStore: false, supportsUsageInStreaming: false,
        supportsReasoningEffort: true, supportsToolChoice: true, maxTokensField: "max_tokens",
      },
    });
  });

  it("keeps ordinary input rates when no separate cache price is published", async () => {
    const [model] = await catalogRead([{
      ...chat,
      pricing: {prompt: "1e-6", completion: 0.000003},
      supported_parameters: ["tools", "max_completion_tokens"],
      architecture: {input_modalities: ["text"], output_modalities: ["text"]},
    }]);
    expect(model).toMatchObject({
      cost: {input: 1, output: 3, cacheRead: 1, cacheWrite: 1},
      input: ["text"], reasoning: false,
      compat: {supportsReasoningEffort: false, supportsToolChoice: false, maxTokensField: "max_completion_tokens"},
    });
  });

  it("excludes promotions even with positive prices, free IDs, non-API routes and utility models", async () => {
    const ids = [
      "org/promo", "org/model:free", "cline-free/chat", "org/chat-free", "openrouter/free", "org/chat:batch",
      "cline-pass/a", "cline-cloud/a", "@preset/secret", "org/guard", "org/content-safety", "org/moderation",
      "bad", "org/model --flag", "org/evil;command",
    ];
    const data = [chat, ...ids.map(id => ({...chat, id}))];
    const models = await catalogRead({data}, {data: {free: [{id: "org/promo"}], recommended: [{id: "org/absent"}]}});
    expect(models.map(model => model.id)).toEqual([chat.id]);
  });

  it("does not invent capabilities, prices, limits or availability", async () => {
    const invalid = [
      {supported_parameters: ["max_tokens"]}, {supported_parameters: ["tools"]},
      {architecture: null}, {architecture: {input_modalities: ["text"], output_modalities: ["image"]}},
      {top_provider: null}, {top_provider: {max_completion_tokens: 0}}, {context_length: -1},
      {expiration_date: "2020-01-01"}, {pricing: null}, {pricing: {prompt: "1e-5"}},
      ...[0, -1, "", "NaN", "Infinity", "1e307"].map(prompt => ({pricing: {...chat.pricing, prompt}})),
    ];
    const data = invalid.map((fields, i) => ({...chat, ...fields, id: `org/chat-${i}`}));
    expect(await catalogRead({data})).toEqual([]);
    expect(await catalogRead({data: []})).toEqual([]);
  });

  it("does not silently accept a missing promotion list, invalid catalog or failed refresh", async () => {
    await expect(catalogRead({data: [chat]}, {})).rejects.toThrow("Invalid Cline catalog");
    await expect(catalogRead({}, {free: []})).rejects.toThrow("Invalid Cline catalog");
    await expect(catalogRead([chat], {free: [{}]})).rejects.toThrow("Invalid Cline free-model list");
    await expect(modelsFetch((async () => new Response(null, {status: 503})) as typeof fetch)).rejects.toThrow("HTTP 503");
  });
});
