import {describe, expect, it} from "bun:test";
import {inferenceMatch, sessionMint, zenFetch} from "../src/fetch.ts";

const chatUrl = "https://opencode.ai/zen/v1/chat/completions";
const freeBody = JSON.stringify({model: "big-pickle", messages: []});
const sessionPattern = /^ses_[0-9a-f]{12}[0-9A-Za-z]{14}$/;

function fetchRecord(respond: (call: number) => Response = () => new Response("{}")) {
  const calls: {input: unknown; init?: RequestInit}[] = [];
  const fetchImpl = (async (input: unknown, init?: RequestInit) => {
    calls.push({input, init});
    return respond(calls.length);
  }) as typeof fetch;
  return {calls, fetchImpl};
}

describe("session ids", () => {
  it("match the OpenCode client shape and differ per call", () => {
    expect(sessionMint()).toMatch(sessionPattern);
    expect(sessionMint()).not.toBe(sessionMint());
    expect(sessionMint(1_760_000_000_000, 1).slice(0, 16)).not.toBe(sessionMint(1_760_000_000_000, 2).slice(0, 16));
  });
});

describe("inference URLs", () => {
  it("cover the Zen and Console lanes only", () => {
    expect(inferenceMatch(chatUrl)).toBe(true);
    expect(inferenceMatch("https://opencode.ai/inference/anthropic/v1/messages")).toBe(true);
    expect(inferenceMatch("https://opencode.ai/zen/go/v1/chat/completions")).toBe(false);
    expect(inferenceMatch("https://opencode.ai/go/v1/chat/completions")).toBe(false);
    expect(inferenceMatch("https://example.com/zen/v1/chat/completions")).toBe(false);
    expect(inferenceMatch("not a url")).toBe(false);
  });
});

describe("zen fetch", () => {
  it("passes other hosts, paid models and the Go gateway through unchanged", async () => {
    const {calls, fetchImpl} = fetchRecord();
    const zen = zenFetch(fetchImpl, "2.3.2");
    const other = {method: "POST", body: freeBody};
    const paid = {method: "POST", body: JSON.stringify({model: "claude-opus-5", messages: []})};
    const go = {method: "POST", body: JSON.stringify({model: "ox-alpha-free", messages: []})};
    const malformed = {method: "POST", body: "{not json"};
    await zen("https://example.com/v1/chat", other);
    await zen(chatUrl, paid);
    await zen("https://opencode.ai/zen/go/v1/chat/completions", go);
    await zen(chatUrl, malformed);
    expect(calls.map(call => call.init)).toEqual([other, paid, go, malformed]);
    expect(calls[3]!.init).toBe(malformed);
  });

  it("sends free requests with the client identity and a rewritten body", async () => {
    const {calls, fetchImpl} = fetchRecord();
    await zenFetch(fetchImpl, "2.3.2")(chatUrl, {method: "POST", headers: {"content-length": "37"}, body: freeBody});
    const headers = new Headers(calls[0]!.init?.headers);
    expect(headers.get("user-agent")).toBe("opencode/2.3.2");
    expect(headers.get("x-opencode-client")).toBe("cli");
    expect(headers.get("x-opencode-project")).toBe("");
    expect(headers.has("content-length")).toBe(false);
    for (const name of ["x-opencode-session", "x-opencode-session-id", "x-session-affinity", "x-session-id"]) {
      expect(headers.get(name)).toMatch(sessionPattern);
    }
    expect(JSON.parse(calls[0]!.init!.body as string).stream).toBe(true);
  });

  it("keeps an existing OpenCode user agent", async () => {
    const {calls, fetchImpl} = fetchRecord();
    await zenFetch(fetchImpl, "2.3.2")(chatUrl, {method: "POST", headers: {"user-agent": "opencode/9.9.9"}, body: freeBody});
    expect(new Headers(calls[0]!.init?.headers).get("user-agent")).toBe("opencode/9.9.9");
  });

  it("rewrites a Request object and keeps its headers", async () => {
    const {calls, fetchImpl} = fetchRecord();
    await zenFetch(fetchImpl, "2.3.2")(new Request(chatUrl, {method: "POST", body: freeBody, headers: {"x-extra": "1"}}));
    const {input, init} = calls[0]!;
    expect(input).toBe(chatUrl);
    expect(init?.method).toBe("POST");
    const headers = new Headers(init?.headers);
    expect(headers.get("x-extra")).toBe("1");
    expect(headers.get("x-opencode-client")).toBe("cli");
  });

  it("retries a 403 once with a new session", async () => {
    const {calls, fetchImpl} = fetchRecord(() => new Response("{}", {status: 403}));
    const response = await zenFetch(fetchImpl, "2.3.2")(chatUrl, {method: "POST", body: freeBody});
    expect(response.status).toBe(403);
    const [first, second] = calls.map(call => new Headers(call.init?.headers).get("x-session-id"));
    expect(calls).toHaveLength(2);
    expect(second).not.toBe(first);
  });

  it("reports a 429 without retrying", async () => {
    const {calls, fetchImpl} = fetchRecord(() => new Response("{}", {status: 429}));
    let limits = 0;
    const response = await zenFetch(fetchImpl, "2.3.2", () => limits++)(chatUrl, {method: "POST", body: freeBody});
    expect(response.status).toBe(429);
    expect(calls).toHaveLength(1);
    expect(limits).toBe(1);
  });

  it("does not replay network errors", async () => {
    let calls = 0;
    const fetchImpl = (async () => {
      calls++;
      throw new TypeError("ECONNRESET");
    }) as unknown as typeof fetch;
    await expect(zenFetch(fetchImpl, "2.3.2")(chatUrl, {method: "POST", body: freeBody})).rejects.toThrow("ECONNRESET");
    expect(calls).toBe(1);
  });
});
