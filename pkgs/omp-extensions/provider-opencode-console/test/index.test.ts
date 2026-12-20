import {describe, expect, it} from "bun:test";
import type {ExtensionAPI, ProviderConfig} from "@oh-my-pi/pi-coding-agent";
import consoleProvider from "../src/index.ts";
import {catalogFetch} from "../src/catalog.ts";
import {priceRead} from "../src/pricing.ts";

const text = {input: {price: 2, cache: {read: 0.1, write: 2.5}}, output: {price: 10}};
const paid = {
  id: "claude-sonnet-5-5",
  name: "Claude Sonnet 5.5",
  type: "chat",
  limit: {context: 1_000_000, output: 128_000},
  modalities: {input: ["text", "image/png"], output: ["text"]},
  capabilities: {tools: {supported: true}, reasoning: {supported: true}},
  cost: {text},
};

function providerGet(): ProviderConfig {
  let provider: ProviderConfig | undefined;
  consoleProvider({
    registerProvider(id, config) {
      expect(id).toBe("opencode-console");
      provider = config;
    },
  } as ExtensionAPI);
  if (!provider) throw new Error("Provider not registered");
  return provider;
}

function responseSend(data: unknown, status = 200): typeof fetch {
  return (async () => Response.json(data, {status})) as typeof fetch;
}

describe("OpenCode Console opt-in", () => {
  it("registers only a paid, keyed gateway and leaves fetch untouched", async () => {
    const original = globalThis.fetch;
    const provider = providerGet();
    expect(globalThis.fetch).toBe(original);
    expect(provider.oauth?.name).toBe("OpenCode Console (pay-as-you-go)");
    expect(provider.api).toBe("openai-completions");
    expect(provider.baseUrl).toBe("https://opencode.ai/inference/openai/v1");
    expect(provider.authHeader).toBe(true);
    expect(provider.apiKey).toBeUndefined();
    expect(provider.models).toBeUndefined();
    expect(await provider.fetchDynamicModels!(undefined)).toEqual([]);
    expect(await provider.fetchDynamicModels!("   ")).toEqual([]);
  });

  it("validates a masked key with only an authenticated model-list request", async () => {
    let calls = 0;
    const key = await providerGet().oauth!.login({
      onAuth: () => { throw new Error("Unexpected browser auth"); },
      onPrompt: async prompt => {
        expect(prompt.secret).toBe(true);
        expect(prompt.message).toContain("pay-as-you-go");
        return "  test-key  ";
      },
      fetch: async (url, init) => {
        calls++;
        expect(url).toBe("https://opencode.ai/inference/v1/models");
        expect(init?.method ?? "GET").toBe("GET");
        expect(init?.body).toBeUndefined();
        expect(init?.headers).toEqual({Authorization: "Bearer test-key"});
        expect(init?.redirect).toBe("error");
        expect(init?.signal).toBeInstanceOf(AbortSignal);
        return Response.json({data: [paid]});
      },
    });
    expect(key).toBe("test-key");
    expect(calls).toBe(1);
  });

  it("does not persist a forbidden key or a key without eligible models", async () => {
    const login = providerGet().oauth!.login;
    const callbacks = {onAuth: () => {}, onPrompt: async () => "test-key"};
    await expect(login({...callbacks, fetch: responseSend({}, 403)})).rejects.toThrow("HTTP 403");
    await expect(login({...callbacks, fetch: responseSend({data: []})})).rejects.toThrow("No eligible paid");
  });

  it("honors cancellation before the key is sent", async () => {
    const controller = new AbortController();
    await expect(providerGet().oauth!.login({
      signal: controller.signal,
      onAuth: () => {},
      onPrompt: async () => {
        controller.abort(new Error("cancelled"));
        return "key";
      },
      fetch: async () => { throw new Error("Unexpected request"); },
    })).rejects.toThrow("cancelled");
  });
});

describe("workspace catalog", () => {
  it("does not turn public, free, non-chat or incomplete rows into available models", async () => {
    const data = [
      null,
      {id: "no-metadata", object: "model"},
      {...paid, id: "big-pickle"},
      {...paid, id: "restricted-free"},
      {...paid, id: "new-free-tier", cost: {text: {input: {price: 0}, output: {price: 0}}}},
      {...paid, id: "decision", type: "decision"},
      {...paid, id: "missing-price", cost: {}},
      {...paid, id: "bad-price", cost: {text: {...text, input: {price: -1}}}},
      {...paid, id: "missing-limit", limit: {context: 42}},
      {...paid, id: "unsupported-tools", capabilities: {tools: {supported: false}, reasoning: {supported: true}}},
      paid,
      paid,
    ];
    const {models} = await catalogFetch("test", responseSend({data}));
    expect(models).toEqual([{
      id: paid.id,
      name: "Claude Sonnet 5.5 (paid)",
      reasoning: true,
      input: ["text", "image"],
      cost: {input: 2, output: 10, cacheRead: 0.1, cacheWrite: 2.5},
      contextWindow: 1_000_000,
      maxTokens: 128_000,
    }]);
  });

  it.each([401, 403])("returns an authoritative empty catalog on HTTP %i, without replay", async status => {
    let calls = 0;
    const result = await catalogFetch("test", (async () => {
      calls++;
      return Response.json({data: [paid]}, {status});
    }) as typeof fetch);
    expect(result.models).toEqual([]);
    expect(result.denied).toContain(`HTTP ${status}`);
    expect(calls).toBe(1);
  });

  it("surfaces rate limits and malformed responses", async () => {
    await expect(catalogFetch("test", responseSend({}, 429))).rejects.toThrow("HTTP 429");
    await expect(catalogFetch("test", responseSend({data: {}}))).rejects.toThrow("Invalid OpenCode Console");
  });
});

describe("standard USD per million tokens", () => {
  it("carries the short write price and long-context threshold without flattening rates", () => {
    const when = {context: {gt: 272000}};
    const input = {
      price: 8, cache: {read: 0.4, write: {"30m": 10, "12h": 20}},
      overrides: [{when, price: 16, cache: {read: 0.8, write: {"30m": 20, "12h": 40}}}],
    };
    const output = {price: 40, overrides: [{when, price: 60}]};
    expect(priceRead({text: {input, output}}, "2026-12-20")).toEqual({
      input: 8, output: 40, cacheRead: 0.4, cacheWrite: 10,
      longContext: {inputThreshold: 272000, input: 16, output: 60, cacheRead: 0.8, cacheWrite: 20},
    });
    expect(priceRead({text: {input, output: {price: 40}}}, "2026-12-20")).toBeUndefined();
  });

  it("applies date changes, not batch or service-tier multipliers", () => {
    const cost = {
      text: {input: {price: "0.75"}, output: {price: "3.75"}},
      multipliers: [
        {when: {batch: {equals: true}}, factor: {text: 0.5}},
        {when: {service_tier: {equals: "priority"}}, factor: {text: 3}},
        {when: {date: {gte: "2027-01-01"}}, factor: 2},
      ],
    };
    expect(priceRead(cost, "2026-12-31")?.input).toBe(0.75);
    expect(priceRead(cost, "2027-01-01")).toEqual({input: 1.5, output: 7.5, cacheRead: 0, cacheWrite: 0});
  });
});
