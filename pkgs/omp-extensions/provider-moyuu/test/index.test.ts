import {describe, expect, it} from "bun:test";
import type {ExtensionAPI, ExtensionCommandContext, ProviderConfig, RegisteredCommand} from "@oh-my-pi/pi-coding-agent";
import moyuuProvider from "../src/index.ts";
import {gateway, glm, sonnet, usage} from "./fixtures.ts";

function register(fetchImpl = gateway().fetchImpl, env: NodeJS.ProcessEnv = {}) {
  let config!: ProviderConfig;
  const commands = new Map<string, RegisteredCommand["handler"]>();
  const warnings: string[] = [];
  const pi = {
    registerProvider(id: string, provider: ProviderConfig) {
      expect(id).toBe("moyuu");
      config = provider;
    },
    registerCommand(name: string, command: RegisteredCommand) {
      commands.set(name, command.handler);
    },
    logger: {warn: (message: string) => warnings.push(message)},
  } as unknown as ExtensionAPI;
  moyuuProvider(pi, fetchImpl, env);
  const notices: string[] = [];
  return {
    config, commands, warnings, notices,
    discover: config.fetchDynamicModels!,
    login(key: string, signal?: AbortSignal) {
      return config.oauth!.login({
        onPrompt: async prompt => {
          expect(prompt.secret).toBe(true);
          return key;
        },
        onAuth: () => { throw new Error("Unexpected browser login"); },
        fetch: fetchImpl, signal,
      });
    },
    report(apiKey?: string, requestFetch = fetchImpl, signal?: AbortSignal) {
      return config.usage!.fetchUsage({provider: "moyuu", credential: {type: "api_key", apiKey}, signal}, {fetch: requestFetch});
    },
    detail(key?: string) {
      return commands.get("moyuu-usage")!("", {
        modelRegistry: {getApiKeyForProvider: async (id: string, session: string) => {
          expect([id, session]).toEqual(["moyuu", "current"]);
          return key;
        }},
        sessionManager: {getSessionId: () => "current"},
        ui: {notify: (text: string) => notices.push(text)},
      } as unknown as ExtensionCommandContext);
    },
  };
}

describe("Moyuu registration and authentication", () => {
  it("keeps OMP's /usage and registers a separate detailed command", () => {
    const {config, commands} = register();
    expect(config.baseUrl).toBe("https://moyuu.cc/v1");
    expect(config.api).toBe("openai-completions");
    expect(config.authHeader).toBe(true);
    expect(config.usage?.id).toBe("moyuu");
    expect(config.usage?.usesRequestKey).toBe(true);
    expect(config.usage?.retainLastGoodOnFailure).toBe(false);
    expect([...commands.keys()]).toEqual(["moyuu-usage"]);
  });

  it("supplies the environment fallback and honors the configured pricing group", async () => {
    const {fetchImpl, requests} = gateway();
    const provider = register(fetchImpl, {MOYUU_API_KEY: " sk-env ", MOYUU_GROUP: " go "});
    expect(provider.config.apiKey).toBe("sk-env");
    expect((await provider.discover("sk-login")).map(m => m.id)).toEqual([glm.model_name]);
    expect(requests[0]?.headers.get("Authorization")).toBe("Bearer sk-login");
  });

  it("validates a trimmed key via a single usage request", async () => {
    const {fetchImpl, requests} = gateway();
    expect(await register(fetchImpl).login(" sk-valid ")).toBe("sk-valid");
    expect(requests).toHaveLength(1);
    expect(requests[0]?.url).toBe("https://moyuu.cc/api/usage/token/");
    expect(requests[0]?.headers.get("Authorization")).toBe("Bearer sk-valid");
  });

  it("rejects wrong shapes, errors within HTTP 200, expired tokens and exhausted quotas", async () => {
    for (const body of [
      {data: {}}, {success: false, data: usage}, {code: false, data: usage}, {data: {...usage, object: "credit_summary"}},
      {data: {...usage, total_used: " "}}, {data: {...usage, expires_at: 1}}, {data: {...usage, total_available: 0}},
    ]) {
      await expect(register(gateway({usage: body}).fetchImpl).login("sk-test")).rejects.toThrow("Moyuu");
    }
    const denied = gateway({intercept: () => new Response(null, {status: 401})});
    await expect(register(denied.fetchImpl).login("sk-bad")).rejects.toThrow("401");
  });

  it("propagates cancellation and prevents a late login from replacing the newer key", async () => {
    const deferred = Promise.withResolvers<Response>();
    const {fetchImpl, requests} = gateway({intercept: req => {
      if (req.headers.get("authorization") === "Bearer sk-old") return deferred.promise;
    }});
    const provider = register(fetchImpl);
    await expect(provider.login("sk-new", AbortSignal.abort())).rejects.toThrow();
    expect(requests).toHaveLength(0);
    const first = provider.login("sk-old");
    await expect(provider.login("sk-new")).resolves.toBe("sk-new");
    deferred.resolve(Response.json({data: usage}));
    await expect(first).rejects.toThrow("superseded");
  });
});

describe("usage and discovery snapshots", () => {
  it("uses OMP's request credential, signal and fetch, and reports CNY and USD without storing the key", async () => {
    const provider = register();
    await provider.discover(" sk-current ");
    const {fetchImpl, requests} = gateway({usage: {data: {...usage, total_used: "1250000", model_limits_enabled: true,
      model_limits: {[glm.model_name]: true, [sonnet.model_name]: false}}}});
    const controller = new AbortController();
    const report = await provider.report("sk-current", fetchImpl, controller.signal);
    controller.abort();
    expect(requests).toHaveLength(2);
    expect(requests.every(request => request.signal.aborted)).toBe(true);
    expect(requests[0]?.headers.get("Authorization")).toBe("Bearer sk-current");
    expect(requests[1]?.headers.has("Authorization")).toBe(false);
    expect(JSON.stringify(report)).not.toContain("sk-current");
    const limit = report!.limits[0]!;
    expect(limit.amount.unit).toBe("usd");
    expect(limit.amount.used).toBeCloseTo(2.5 / 7.3);
    expect(limit.amount.limit).toBeCloseTo(10 / 7.3);
    expect(limit.amount.remaining).toBeCloseTo(7.5 / 7.3);
    expect(limit.amount.usedFraction).toBe(0.25);
    expect(limit.notes?.join(" ")).not.toContain("Models available");
    expect(limit.notes).toContain("Model limits: glm-5.3");
    expect(limit.notes).toContain("Granted: ¥10.00 ($1.37) · Used: ¥2.50 ($0.34) (25%) · Available: ¥7.50 ($1.03)");
    expect(limit.notes).toContain("Expires: never");
    expect(await provider.report()).toBeNull();
  });

  it("reports unlimited and expired tokens without inventing a limit or a reset", async () => {
    const {fetchImpl} = gateway({usage: {data: {...usage, unlimited_quota: true, total_granted: 0,
      total_available: 0, expires_at: 1_600_000_000}}});
    const provider = register(fetchImpl);
    const limit = (await provider.report("sk-old"))!.limits[0]!;
    expect(limit.status).toBe("exhausted");
    expect(limit.amount.limit).toBeUndefined();
    expect(limit.amount.remainingFraction).toBeUndefined();
    expect(limit.notes).toContain("Expires: 2020-09-13");
    expect(limit.notes?.join(" ")).toContain("Quota: unlimited");
    expect(await provider.discover("sk-old")).toEqual([]);
  });

  it("rejects stale completion and keeps summaries per provider instance and credential", async () => {
    const deferred = Promise.withResolvers<Response>();
    const {fetchImpl} = gateway({intercept: req => {
      if (!req.url.endsWith("/models")) return;
      if (req.headers.get("Authorization") === "Bearer sk-first") return deferred.promise;
      return Response.json({data: [{id: glm.model_name}]});
    }});
    const provider = register(fetchImpl);
    const old = provider.discover("sk-first");
    expect((await provider.discover("sk-second")).map(m => m.id)).toEqual([glm.model_name]);
    deferred.resolve(Response.json({data: [{id: sonnet.model_name}]}));
    expect(await old).toEqual([]);
    const other = register();
    await other.discover("sk-second");
    await other.detail("sk-second");
    await provider.detail("sk-second");
    expect(other.notices[0]).toContain("Models available: 2");
    expect(provider.notices[0]).toContain("Pricing group: go\nModels available: 1");
    expect((await provider.report("sk-first"))!.limits[0]?.notes?.join(" ")).not.toContain("Pricing group");
  });

  it("invalidates metadata on login, logout and rejected discovery; missing keys never fetch", async () => {
    const {fetchImpl, requests} = gateway({intercept: req => {
      if (req.headers.get("authorization") === "Bearer sk-bad") return new Response(null, {status: 403});
    }});
    const provider = register(fetchImpl);
    await provider.detail();
    expect(await provider.discover(" ")).toEqual([]);
    expect(requests).toHaveLength(0);
    expect(provider.notices[0]).toContain("/login moyuu");
    await provider.discover("sk-first");
    await provider.login("sk-second");
    await provider.detail("sk-second");
    expect(provider.notices[1]).not.toContain("Models available");
    await provider.discover("sk-second");
    expect(await provider.discover("sk-bad")).toEqual([]);
    expect(provider.warnings).toEqual(["Moyuu discovery failed"]);
    await provider.detail("sk-second");
    expect(provider.notices[2]).not.toContain("Models available");
    await provider.discover("sk-first");
    await provider.discover(undefined);
    await provider.detail("sk-first");
    expect(provider.notices[3]).not.toContain("Pricing group");
  });

  it("does not publish a late detailed report for another key", async () => {
    const started = Promise.withResolvers<void>();
    const deferred = Promise.withResolvers<Response>();
    const {fetchImpl} = gateway({intercept: req => {
      if (req.headers.get("authorization") === "Bearer sk-first") {
        started.resolve();
        return deferred.promise;
      }
    }});
    const provider = register(fetchImpl);
    const report = provider.detail("sk-first");
    await started.promise;
    await provider.discover("sk-second");
    deferred.resolve(Response.json({data: usage}));
    await report;
    expect(provider.notices).toEqual([]);
  });
});
