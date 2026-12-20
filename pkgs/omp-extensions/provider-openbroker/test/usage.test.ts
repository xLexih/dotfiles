import {describe, expect, it} from "bun:test";
import type {UsageFetchParams} from "@oh-my-pi/pi-ai";
import {brokerKey, brokerLogin, brokerUsage} from "../src/usage.ts";

const balance = {
  status: "active",
  balance_ngonka: "96730000000",
  reserved_ngonka: 0,
  min_reserve_ngonka: 10_000_000_000,
  available_ngonka: "86730000000",
};
const usage = {totals: {requests: 128, errors: 4, tokens: 58_211, cost_ngonka: 941_200_000}};
const price = {params: {devshard_escrow_params: {token_price: "10"}}};
const params: UsageFetchParams = {
  provider: "openbroker",
  credential: {type: "api_key", apiKey: "obk-test"},
  baseUrl: "https://other.example",
};
const onAuth = () => { throw new Error("unexpected OAuth flow"); };

describe("OpenBroker login", () => {
  it("accepts a broker key, not a dashboard token or an unresolved env reference", () => {
    for (const key of [undefined, "", "obk-", "obk-abc def", "obs-test", "obt-test", "OPENBROKER_API_KEY", "sk-test"]) {
      expect(() => brokerKey(key)).toThrow("obk-");
    }
    expect(brokerKey(" obk-test\n")).toBe("obk-test");
  });

  it("validates only the prompted key at the documented balance endpoint", async () => {
    const requests: Request[] = [];
    const key = await brokerLogin({
      onAuth,
      async onPrompt(prompt) {
        expect(prompt).toMatchObject({placeholder: "obk-...", secret: true});
        return " obk-login\n";
      },
      async fetch(input, init) {
        requests.push(new Request(input, init));
        return Response.json(balance);
      },
    });
    expect(key).toBe("obk-login");
    expect(requests).toHaveLength(1);
    expect(requests[0]?.url).toBe("https://api.openbroker.gonka.gg/v1/balance");
    expect(requests[0]?.headers.get("authorization")).toBe("Bearer obk-login");
    expect(requests[0]?.redirect).toBe("error");
  });

  it("rejects revoked keys and false-positive success pages", async () => {
    for (const [response, message] of [
      [new Response("sensitive body", {status: 401}), "HTTP 401"],
      [Response.json({error: "invalid"}), "Invalid OpenBroker balance"],
    ] as const) {
      await expect(brokerLogin({onAuth, onPrompt: async () => "obk-test", fetch: async () => response}))
        .rejects.toThrow(message);
    }
  });

  it("propagates cancellation during validation", async () => {
    const controller = new AbortController();
    await expect(brokerLogin({
      onAuth,
      signal: controller.signal,
      onPrompt: async () => "obk-test",
      async fetch(_input, init) {
        controller.abort(new Error("cancelled"));
        expect(init?.signal?.aborted).toBe(true);
        init?.signal?.throwIfAborted();
        throw new Error("missing signal");
      },
    })).rejects.toThrow("cancelled");
  });
});

describe("OpenBroker native OMP usage", () => {
  it("reports the active key's account and public live rate, not USD, a limit, or a guessed percentage", async () => {
    const requests: Request[] = [];
    const report = await brokerUsage.fetchUsage(params, {
      async fetch(input, init) {
        const request = new Request(input, init);
        requests.push(request);
        if (request.url.endsWith("/balance")) return Response.json(balance);
        if (request.url.endsWith("/params")) return Response.json(price);
        return Response.json(usage);
      },
    });
    expect(brokerUsage.usesRequestKey).toBe(true);
    expect(brokerUsage.validatesCredentials).toBe(true);
    expect(requests.map(request => [request.url, request.headers.get("authorization")])).toEqual([
      ["https://api.openbroker.gonka.gg/v1/balance", "Bearer obk-test"],
      ["https://api.openbroker.gonka.gg/v1/usage?page_size=1", "Bearer obk-test"],
      ["https://rpc.gonka.gg/chain-api/productscience/inference/inference/params", null],
    ]);
    expect(requests.slice(0, 2).every(request => request.redirect === "error")).toBe(true);
    expect(report?.limits[0]?.amount).toEqual({unit: "credits", remaining: 86.73, used: 0.9412});
    expect(report?.limits[0]?.status).toBe("ok");
    const notes = report?.limits[0]?.notes?.join(" ");
    expect(notes).toContain("available 86.73 GNK · ledger 96.73 GNK");
    expect(notes).toContain("Reserved 0 GNK · minimum reserve 10 GNK");
    expect(notes).toContain("128 requests · 4 errors · 58211 tokens · 0.9412 GNK");
    expect(report?.notes?.join(" ")).toContain("0.01 GNK per 1M tokens per attempt");
    expect(report?.notes?.join(" ")).toContain("USD price unknown");
    expect(JSON.stringify(report)).not.toContain("obk-test");
  });

  it("does not probe an absent, unrelated, or OAuth credential", async () => {
    const fetch = async () => { throw new Error("unexpected request"); };
    for (const request of [
      {...params, provider: "other"},
      {...params, credential: {type: "api_key" as const}},
      {...params, credential: {type: "oauth" as const, accessToken: "obs-browser"}},
    ]) {
      expect(brokerUsage.supports?.(request)).toBe(false);
      expect(await brokerUsage.fetchUsage(request, {fetch})).toBeNull();
    }
  });

  it("reports inactive and exhausted accounts, preserving zero and sub-cent precision", async () => {
    for (const account of [{...balance, status: "pending"}, {...balance, available_ngonka: 0}]) {
      const report = await brokerUsage.fetchUsage(params, {async fetch(input) {
        if (String(input).endsWith("/balance")) return Response.json(account);
        return Response.json({totals: {requests: 0, errors: 0, tokens: 0, cost_ngonka: "1"}});
      }});
      expect(report?.limits[0]?.status).toBe("exhausted");
      expect(report?.limits[0]?.notes?.join(" ")).toContain("0 requests · 0 errors · 0 tokens · 0.000000001 GNK");
    }
  });

  it("keeps the balance but exposes missing totals and rates instead of manufacturing zeroes", async () => {
    for (const bad of [
      () => Response.json({error: "offline"}, {status: 503}),
      () => Response.json({totals: {cost_ngonka: "", tokens: -1}, params: {devshard_escrow_params: {token_price: "NaN"}}}),
    ]) {
      const report = await brokerUsage.fetchUsage(params, {async fetch(input) {
        return String(input).endsWith("/balance") ? Response.json(balance) : bad();
      }});
      expect(report?.limits[0]?.amount.remaining).toBe(86.73);
      expect(report?.limits[0]?.amount.used).toBeUndefined();
      expect(report?.limits[0]?.notes?.join(" ")).toContain("unknown tokens · unknown");
      expect(report?.notes?.join(" ")).toContain("rate: unknown");
    }
  });

  it("never claims a valid balance on authentication, invalid data or abort failures", async () => {
    expect(brokerUsage.retainLastGoodOnFailure).toBe(false);
    await expect(brokerUsage.fetchUsage(params, {fetch: async () => new Response("", {status: 401})}))
      .rejects.toThrow("401");
    for (const available_ngonka of [undefined, null, "", " ", -10, "0xff", 1.2, "9007199254740992"]) {
      await expect(brokerUsage.fetchUsage(params, {fetch: async () => Response.json({...balance, available_ngonka})}))
        .rejects.toThrow("Invalid OpenBroker balance");
    }
    const signal = AbortSignal.abort(new Error("cancelled"));
    await expect(brokerUsage.fetchUsage({...params, signal}, {fetch: async () => Response.json(balance)}))
      .rejects.toThrow("cancelled");
  });
});
