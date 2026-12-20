import {afterEach, describe, expect, it} from "bun:test";
import type {ExtensionAPI} from "@oh-my-pi/pi-coding-agent";
import zenFreeExtension from "../src/index.ts";

const original = globalThis.fetch;

afterEach(() => {
  globalThis.fetch = original;
  delete process.env.OPENCODE_UA_VERSION;
});

describe("OpenCode Zen free extension", () => {
  it("patches fetch with the configured client version and warns once on 429", async () => {
    const agents: (string | null)[] = [];
    const warnings: string[] = [];
    globalThis.fetch = (async (_input: unknown, init?: RequestInit) => {
      agents.push(new Headers(init?.headers).get("user-agent"));
      return new Response("{}", {status: 429});
    }) as typeof fetch;
    process.env.OPENCODE_UA_VERSION = " 2.9.0 ";
    zenFreeExtension({logger: {warn: (message: string) => warnings.push(message)}} as unknown as ExtensionAPI);

    const body = JSON.stringify({model: "big-pickle", messages: []});
    await fetch("https://opencode.ai/zen/v1/chat/completions", {method: "POST", body});
    await fetch("https://opencode.ai/zen/v1/chat/completions", {method: "POST", body});
    expect(agents).toEqual(["opencode/2.9.0", "opencode/2.9.0"]);
    expect(warnings).toHaveLength(1);
  });
});
