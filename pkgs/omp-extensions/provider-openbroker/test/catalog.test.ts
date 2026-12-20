import {describe, expect, it} from "bun:test";
import {
  BROKER_MODELS_URL,
  CHAIN_MODELS_URL,
  fetchBrokerModels,
  mergeBrokerModels,
  OPENBROKER_BASE_URL,
} from "../src/catalog.ts";

const miniMax = "MiniMaxAI/MiniMax-M2.7";
const deepSeek = "deepseek-ai/DeepSeek-V4-Flash-0731";
const glm = "zai-org/GLM-5.3-Flash";
const kimi = "moonshotai/Kimi-K2.6";
const broker = (...ids: string[]) => ({data: ids.map(id => ({id, object: "model", owned_by: "openbroker"}))});
const chain = (id: string, ...args: string[]) => ({id, context_window: "0", model_args: args});
const served = [
  chain(miniMax, "--enable-auto-tool-choice", "--max-model-len", "180000", "--kv-cache-dtype", "fp8",
    "--tool-call-parser", "minimax_m2", "--reasoning-parser", "minimax_m2_append_think"),
  chain(deepSeek, "--max-model-len=400000", "--enable-auto-tool-choice", "--tool-call-parser=deepseek_v4",
    "--reasoning-parser=deepseek_v4"),
  chain(glm, "--max-model-len", "400000", "--enable-auto-tool-choice", "--tool-call-parser", "glm47",
    "--reasoning-parser", "glm45"),
  chain(kimi, "--max-model-len", "240000", "--enable-auto-tool-choice", "--tool-call-parser", "kimi_k2",
    "--reasoning-parser", "kimi_k2"),
];
const unexpected = (warning: string) => { throw new Error(warning); };

describe("OpenBroker catalog", () => {
  it("only advertises the live broker ids, with the serving lengths and cache-safe API selection", () => {
    const models = mergeBrokerModels(broker(miniMax, deepSeek, glm), served, unexpected);
    expect(models.map(m => [m.id, m.contextWindow, m.api, m.reasoning])).toEqual([
      [miniMax, 180_000, "openbroker-minimax", false],
      [deepSeek, 400_000, "openai-completions", true],
      [glm, 400_000, "openai-completions", true],
    ]);
    for (const model of models) {
      expect(model).toMatchObject({
        input: ["text"],
        supportsTools: true,
        maxTokens: 16_384,
        omitMaxOutputTokens: true,
        cost: {input: 0, output: 0, cacheRead: 0, cacheWrite: 0},
      });
      expect(model.name).toContain("output limit unknown");
    }
  });

  it("uses explicit gateway completion limits but never context_length or a model-card limit", () => {
    const models = mergeBrokerModels({data: [
      {id: miniMax, context_length: 4096, max_completion_tokens: 4096, top_provider: {max_completion_tokens: "4096"}},
      {id: glm, name: "GLM", top_provider: {max_completion_tokens: 32768}},
      {id: "small", context_length: 8000, max_output_length: 6000},
    ]}, [...served, chain("small", "--max-model-len", "1024")], unexpected);
    expect(models[0]).toMatchObject({contextWindow: 180_000, maxTokens: 4096, omitMaxOutputTokens: false});
    expect(models[1]).toMatchObject({name: "GLM", contextWindow: 400_000, maxTokens: 32768, omitMaxOutputTokens: false});
    expect(models[2]).toMatchObject({contextWindow: 1024, maxTokens: 1024, omitMaxOutputTokens: true});
  });

  it("excludes malformed or non-text entries and never advertises images on the text-only gateway", () => {
    const models = mergeBrokerModels({data: [
      {id: miniMax, input_modalities: ["text", "image"], output_modalities: ["text"]},
      {id: glm, input_modalities: "text"},
      {id: deepSeek, architecture: {output_modalities: ["image"]}},
      {id: kimi, input_modalities: ["image"]},
      {id: " "}, {id: 1}, null,
    ]}, served, unexpected);
    expect(models.map(model => [model.id, model.input])).toEqual([[miniMax, ["text"]]]);
  });

  it("isolates unverified models with actionable diagnostics instead of losing the healthy catalog", () => {
    const warnings: string[] = [];
    const models = mergeBrokerModels(broker(miniMax, "missing", "bad", "future", glm, glm, "dup"), [
      ...served,
      chain("bad", "--max-model-len", "1.5"),
      chain("future", "--max-model-len=1000", "--reasoning-parser", "other"),
      chain("dup", "--max-model-len=1000"), chain("dup", "--max-model-len=2000"),
    ], warning => warnings.push(warning));
    expect(models.map(model => model.id)).toEqual([miniMax]);
    expect(warnings).toHaveLength(1);
    expect(warnings[0]).toContain("missing: missing serving metadata");
    expect(warnings[0]).toContain("bad: invalid --max-model-len");
    expect(warnings[0]).toContain("future: unknown reasoning parser: other");
    expect(warnings[0]).toContain(`${glm}: duplicate model id`);
    expect(warnings[0]).toContain("dup: duplicate model id");
  });

  it("rejects an unusable catalog, unsafe limits and ambiguous parser flags", () => {
    for (const body of [null, [], {}, {data: null}, {data: {}}, {data: []}]) {
      expect(() => mergeBrokerModels(body, [], unexpected)).toThrow("OpenBroker");
    }
    expect(() => mergeBrokerModels(broker("a"), [], unexpected)).toThrow("missing serving metadata");
    for (const args of [
      [], ["--max-model-len", "--other"], ["--max-model-len=1", "--max-model-len=2"],
      ["--max-model-len", "0"], ["--max-model-len", "1e4"], ["--max-model-len=9007199254740992"],
      ["--max-model-len=1000", "--reasoning-parser"], ["--max-model-len=1000", "--tool-call-parser="],
      ["--max-model-len", null, "2000"], "--max-model-len 1000",
    ]) {
      expect(() => mergeBrokerModels(broker("a"), [{id: "a", model_args: args}], unexpected)).toThrow("invalid");
    }
    for (const max_completion_tokens of [0, -1, 1.5, "", null, "NaN", "0x50"]) {
      expect(() => mergeBrokerModels({data: [{id: glm, max_completion_tokens}]}, served, unexpected))
        .toThrow("invalid max_completion_tokens");
    }
    expect(() => mergeBrokerModels({data: [
      {id: glm, max_completion_tokens: 4096, top_provider: {max_completion_tokens: 8192}},
    ]}, served, unexpected)).toThrow("conflicting max_completion_tokens");
  });

  it("requires auto tool choice and a known parser; a parserless text model remains usable", () => {
    const models = mergeBrokerModels(broker("plain", "disabled", "unknown"), [
      chain("plain", "--max-model-len=1000"),
      chain("disabled", "--max-model-len=1000", "--tool-call-parser=glm47"),
      chain("unknown", "--max-model-len=1000", "--enable-auto-tool-choice", "--tool-call-parser=future"),
    ], unexpected);
    expect(models).toHaveLength(3);
    for (const model of models) {
      expect(model.supportsTools).toBe(false);
      expect(model.reasoning).toBe(false);
      expect(model.thinking).toBeUndefined();
      expect(model.compat).toMatchObject({supportsToolChoice: false, supportsNamedToolChoice: false});
    }
  });
});

describe("Public discovery", () => {
  it("starts both reads together, never sends credentials and follows encoded chain pagination", async () => {
    expect(OPENBROKER_BASE_URL).toBe("https://api.openbroker.gonka.gg/v1");
    expect(BROKER_MODELS_URL).toBe("https://api.openbroker.gonka.gg/v1/models");
    expect(CHAIN_MODELS_URL).toBe("https://rpc.gonka.gg/chain-api/productscience/inference/inference/models_all");
    const urls: string[] = [];
    const fetchImpl = (async (url: string, init: RequestInit) => {
      urls.push(url);
      expect(init.signal).toBeInstanceOf(AbortSignal);
      expect(new Headers(init.headers).has("Authorization")).toBe(false);
      if (url === BROKER_MODELS_URL) {
        await Promise.resolve();
        expect(urls).toContain(CHAIN_MODELS_URL);
        return Response.json(broker(glm));
      }
      if (url === CHAIN_MODELS_URL) return Response.json({model: [served[0]], pagination: {next_key: "a+/="}});
      expect(url).toBe(`${CHAIN_MODELS_URL}?pagination.key=a%2B%2F%3D`);
      return Response.json({model: [served[2]], pagination: {next_key: null}});
    }) as typeof fetch;
    const models = await fetchBrokerModels(fetchImpl, unexpected);
    expect(urls).toHaveLength(3);
    expect(models[0]).toMatchObject({id: glm, contextWindow: 400_000});
  });

  it("rejects network, status, decoding, malformed catalog and stalled pagination failures", async () => {
    for (const source of [BROKER_MODELS_URL, CHAIN_MODELS_URL]) {
      const discover = (bad: () => Response) => fetchBrokerModels((async (url: string) => {
        if (url === source) return bad();
        return Response.json(url === BROKER_MODELS_URL ? broker(glm) : {model: served});
      }) as typeof fetch, unexpected);
      await expect(discover(() => Response.json({}, {status: 503}))).rejects.toThrow("503");
      await expect(discover(() => new Response("not json"))).rejects.toThrow();
      await expect(discover(() => Response.json({}))).rejects.toThrow("Invalid");
      await expect(discover(() => { throw new Error("network unavailable"); })).rejects.toThrow("network unavailable");
    }
    const loop = (async (url: string) => Response.json(url === BROKER_MODELS_URL ? broker(glm)
      : {model: [], pagination: {next_key: "repeat"}})) as typeof fetch;
    await expect(fetchBrokerModels(loop, unexpected)).rejects.toThrow("pagination");
  });
});
