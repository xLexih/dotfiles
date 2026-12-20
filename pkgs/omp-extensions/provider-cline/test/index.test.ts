import {afterEach, describe, expect, it} from "bun:test";
import type {ExtensionAPI, ProviderConfig} from "@oh-my-pi/pi-coding-agent";
import clineProvider from "../src/index";

const env = {CLINE_ENABLE_PAID: process.env.CLINE_ENABLE_PAID, CLINE_API_KEY: process.env.CLINE_API_KEY};

afterEach(() => {
  for (const [key, value] of Object.entries(env)) {
    if (value === undefined) delete process.env[key];
    else process.env[key] = value;
  }
});

function register(optIn: string, apiKey = "") {
  process.env.CLINE_ENABLE_PAID = optIn;
  process.env.CLINE_API_KEY = apiKey;
  const providers = new Map<string, ProviderConfig>();
  const commands = new Map<string, Parameters<ExtensionAPI["registerCommand"]>[1]>();
  const pi: Pick<ExtensionAPI, "registerProvider" | "registerCommand"> = {
    registerProvider(id, config) { providers.set(id, config); },
    registerCommand(name, command) { commands.set(name, command); },
  };
  clineProvider(pi as ExtensionAPI);
  const command = commands.get("cline-api")!;
  const notices: string[] = [];
  const refreshed: unknown[][] = [];
  const registry = {
    hasConcreteAuth: () => true,
    getProviderModels: () => [{id: "org/chat"}],
    getProviderDiscoveryState: (): {stale: boolean; error?: string} => ({stale: false}),
    refreshDiscoverableProviders: async (...args: unknown[]) => { refreshed.push(args); },
  };
  const ctx = {modelRegistry: registry, ui: {notify: (msg: string) => notices.push(msg)}};
  const run = async (args: string) => {
    await command.handler(args, ctx as never);
    return notices.at(-1);
  };
  return {providers, run, refreshed, registry};
}

describe("Cline API registration", () => {
  it("does not migrate old credentials or select a paid model without explicit opt-in", async () => {
    const {providers, run} = register("", "existing-key");
    expect(providers.size).toBe(0);
    expect(await run("update")).toContain("CLINE_ENABLE_PAID=1");
    expect(register("true").providers.size).toBe(0);
  });

  it("registers an isolated cache and login, with no static models or headers", async () => {
    const {providers} = register("1");
    expect([...providers.keys()]).toEqual(["cline-api"]);
    const config = providers.get("cline-api")!;
    expect(config.api).toBe("openai-completions");
    expect(config.baseUrl).toBe("https://api.cline.bot/api/v1");
    expect(config.apiKey).toBeUndefined();
    expect(config.headers).toBeUndefined();
    expect(config.authHeader).toBeUndefined();
    expect(config.models).toBeUndefined();
    expect(config.usage?.id).toBe("cline-api");
    expect(config.oauth?.login).toBeFunction();
    expect(config.oauth?.refreshToken).toBeUndefined();
    expect(await config.fetchDynamicModels!(undefined)).toEqual([]);
    expect(await config.fetchDynamicModels!("   ")).toEqual([]);
  });

  it("references the environment variable only when populated", () => {
    expect(register("1", "  ").providers.get("cline-api")!.apiKey).toBeUndefined();
    const config = register("1", "test-secret").providers.get("cline-api")!;
    expect(config.apiKey).toBe("CLINE_API_KEY");
    expect(JSON.stringify(config)).not.toContain("test-secret");
  });

  it("reads the live registry and refreshes only this provider, without dispatching a prompt", async () => {
    const {run, registry, refreshed} = register("1");
    expect(await run("models")).toEqual("cline-api/org/chat");
    expect(await run("test")).toContain("Billable request: omp -p --model cline-api/org/chat");
    expect(refreshed).toEqual([]);
    registry.getProviderModels = () => [];
    expect(await run("update")).toContain("0 model(s)");
    expect(refreshed).toEqual([[["cline-api"], "online"]]);
    expect(await run("test")).not.toContain("omp -p");
    registry.getProviderDiscoveryState = () => ({stale: true, error: "HTTP 503"});
    expect(await run("update")).toContain("HTTP 503");
    registry.hasConcreteAuth = () => false;
    expect(await run("models")).toContain("/login cline-api");
  });
});
