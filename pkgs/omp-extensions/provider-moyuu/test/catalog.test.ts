import {describe, expect, it} from "bun:test";
import {catalogFetch} from "../src/catalog.ts";
import {costUsd} from "../src/pricing.ts";
import {gateway, glm, pricing, sonnet, status, usage} from "./fixtures.ts";

describe("Moyuu discovery", () => {
  it("sends the key only to model and usage endpoints, never to public pricing or status", async () => {
    const {requests, fetchImpl} = gateway();
    const {models} = await catalogFetch("sk-test", undefined, fetchImpl);
    expect(requests).toHaveLength(4);
    for (const request of requests) {
      const authenticated = ["/v1/models", "/api/usage/token/"].includes(new URL(request.url).pathname);
      expect(request.headers.get("Authorization")).toBe(authenticated ? "Bearer sk-test" : null);
    }
    expect(models.map(m => m.id)).toEqual([sonnet.model_name, glm.model_name]);
    expect(models[0]?.contextWindow).toBe(200_000);
    expect(models[0]?.input).toEqual(["text", "image"]);
    expect(models[1]?.contextWindow).toBe(1_048_576);
    expect(models[1]?.input).toEqual(["text"]);
  });

  it("intersects the token limit map with key-visible ids even with an explicit group", async () => {
    const {fetchImpl} = gateway({
      models: {data: [{id: glm.model_name}, {id: glm.model_name}, {id: sonnet.model_name}, {id: "unknown"}, {}]},
      usage: {data: {...usage, model_limits_enabled: true, model_limits: {
        [glm.model_name]: true, [sonnet.model_name]: false, hidden: true,
      }}},
      pricing: {...pricing, data: [glm, sonnet, {...glm, model_name: "hidden"}]},
    });
    const {models, group} = await catalogFetch("sk-test", undefined, fetchImpl);
    expect(group).toBe("go");
    expect(models.map(m => m.id)).toEqual([glm.model_name]);
    expect(models[0]?.cost.input).toBeCloseTo(2 * 4 * 0.2 / 7.3);
    expect((await catalogFetch("sk-test", "claude_max", fetchImpl)).models).toEqual([]);
  });

  it("neither treats an empty allowlist as unrestricted nor recovers from a malformed allowlist", async () => {
    const restricted = {...usage, model_limits_enabled: true};
    const empty = gateway({usage: {data: restricted}});
    expect((await catalogFetch("sk-test", undefined, empty.fetchImpl)).models).toEqual([]);
    const invalid = gateway({usage: {data: {...restricted, model_limits: []}}});
    await expect(catalogFetch("sk-test", undefined, invalid.fetchImpl)).rejects.toThrow("model limits");
  });

  it("only applies a forced group to models it enables and rejects unknown groups", async () => {
    const {fetchImpl} = gateway();
    const {models, group} = await catalogFetch("sk-test", "go_2", fetchImpl);
    expect(group).toBe("go_2");
    expect(models.map(m => m.id)).toEqual([glm.model_name]);
    expect(models[0]?.cost.input).toBeCloseTo(8 * 0.08 / 7.3);
    await expect(catalogFetch("sk-test", "constructor", fetchImpl)).rejects.toThrow("MOYUU_GROUP");
  });

  it("prices automatic routing in published order, not by the cheapest multiplier", async () => {
    const {models, group} = await catalogFetch("sk-test", undefined, gateway().fetchImpl);
    expect(group).toBe("auto");
    expect(models[1]?.cost.input).toBeCloseTo(8 * 0.2 / 7.3);
    const {fetchImpl} = gateway({pricing: {...pricing, auto_groups: ["go_2"]}});
    const automatic = await catalogFetch("sk-test", "auto", fetchImpl);
    expect(automatic.models.map(m => m.id)).toEqual([glm.model_name]);
    expect(automatic.models[0]?.cost.input).toBeCloseTo(8 * 0.08 / 7.3);
  });

  it("skips per-call, media, non-chat, unpriced and malformed rows instead of guessing", async () => {
    const data = [
      {...glm, model_name: "gpt-image-2", quota_type: 1},
      {...glm, model_name: "gemini-flash-image"},
      {...glm, model_name: "movie", quota_type: 1},
      {...glm, model_name: "other", supported_endpoint_types: ["gemini"]},
      {...glm, model_name: "unknown", enable_groups: ["missing"]},
      {...glm, model_name: "missing", quota_type: undefined},
      {...glm, model_name: "invalid", model_ratio: ""},
      {...glm, model_name: "bad-cache", cache_ratio: -1},
      {...glm, model_name: "overflow", completion_ratio: 1e308},
      {...glm, model_name: "no-price", completion_ratio: undefined},
      {...glm, model_name: "no-tier", billing_mode: "tiered_expr"},
      glm,
    ];
    const {fetchImpl} = gateway({models: {data: data.map(row => ({id: row.model_name}))}, pricing: {...pricing, data}});
    expect((await catalogFetch("sk-test", undefined, fetchImpl)).models.map(m => m.id)).toEqual([glm.model_name]);
  });

  it("rejects HTTP-200 errors even if they contain plausible data", async () => {
    for (const options of [
      {pricing: {...pricing, success: false}},
      {models: {error: {message: "not allowed"}, data: [{id: glm.model_name}]}},
      {usage: {code: false, data: usage}},
      {status: {success: false, data: status}},
    ]) {
      await expect(catalogFetch("sk-test", undefined, gateway(options).fetchImpl)).rejects.toThrow("rejected");
    }
  });
});

describe("USD per million tokens", () => {
  it("uses live quota size, unit price and exchange rate, including numeric strings", async () => {
    const {fetchImpl} = gateway({
      status: {data: {quota_per_unit: "250000", price: "2", usd_exchange_rate: "8"}},
      pricing: {...pricing, group_ratio: {claude_max: "1.11"}, data: [{...sonnet, model_ratio: "1.5"}]},
    });
    const {models} = await catalogFetch("sk-test", undefined, fetchImpl);
    const cost = models[0]!.cost;
    expect(cost.input).toBeCloseTo(4 * 1.5 * 1.11 * 2 / 8);
    expect(cost.output).toBeCloseTo(cost.input * 5);
    expect(cost.cacheRead).toBeCloseTo(cost.input * 0.1);
    expect(cost.cacheWrite).toBeCloseTo(cost.input * 1.25);
  });

  it("does not substitute defaults or register CNY as USD on bad status", async () => {
    for (const data of [{}, {...status, price: 0}, {...status, usd_exchange_rate: "NaN"}, {...status, quota_per_unit: -1}]) {
      await expect(catalogFetch("sk-test", undefined, gateway({status: {data}}).fetchImpl)).rejects.toThrow("quota");
    }
  });

  const units = {quotaPerUnit: 250_000, cnyPerUnit: 2, usdPerUnit: 0.25};
  it("uses only the standard tier and charges input for writes absent a creation coefficient", () => {
    const billing_expr = 'len <= 200000 ? tier("standard", p * 2 + c * 6 + cr * 0.5) : tier("long_context", p * 4 + c * 12)';
    expect(costUsd({billing_expr}, 0.5, units)).toEqual({input: 0.25, output: 0.75, cacheRead: 0.0625, cacheWrite: 0.25});
    expect(costUsd(glm, 0.5, units)?.cacheWrite).toBe(2);
  });

  it("preserves explicit zero writes and rejects unsupported or malformed tiers", () => {
    const expr = 'tier("standard", p * 2 + c * 10 + cc * 0 + cc1h * 3)';
    expect(costUsd({billing_expr: expr}, 1, units)?.cacheWrite).toBe(0);
    for (const billing_expr of ['tier("peak", p * 1 + c * 2)', 'tier("standard", p * 1..0 + c * 2)',
      'tier("standard", p * 1 + c * 2 + cr * -1)', 'tier("standard", p * 1 + p * 3 + c * 2)']) {
      expect(costUsd({...glm, billing_expr}, 1, units)).toBeUndefined();
    }
  });
});
