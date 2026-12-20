import {expect, test} from "bun:test";
import {finiteNumber, json, login, record, request} from "../index";

const url = "https://provider.invalid/models";

test("request forwards options, keeps the caller signal intact and returns raw errors", async () => {
  const controller = new AbortController();
  const init = {method: "POST", body: "query", signal: controller.signal};
  const send = (async (input, options) => {
    expect(input).toBe(url);
    expect(options).toMatchObject({method: "POST", body: "query"});
    expect(options?.signal).toBeInstanceOf(AbortSignal);
    expect(options?.signal).not.toBe(controller.signal);
    return new Response("not accessible", {status: 403});
  }) as typeof fetch;
  const response = await request(url, init, send);
  expect(init.signal).toBe(controller.signal);
  expect(response.status).toBe(403);
  expect(await response.text()).toBe("not accessible");
});

const pending = ((_input, init) => {
  const {promise, reject} = Promise.withResolvers<Response>();
  const signal = init!.signal!;
  signal.throwIfAborted();
  signal.addEventListener("abort", () => reject(signal.reason), {once: true});
  return promise;
}) as typeof fetch;

test("an explicit timeout applies even with a caller signal and does not abort the caller", async () => {
  const {signal} = new AbortController();
  await expect(json(url, {signal}, pending, 5)).rejects.toMatchObject({name: "TimeoutError"});
  expect(signal.aborted).toBe(false);
});

test("caller cancellation reaches an in-flight request and prevents another dispatch", async () => {
  const controller = new AbortController();
  const init = {signal: controller.signal};
  const response = request(url, init, pending);
  const reason = new Error("cancelled");
  controller.abort(reason);
  await expect(response).rejects.toBe(reason);
  const unexpected = (async () => { throw new Error("already cancelled"); }) as typeof fetch;
  await expect(request(url, init, unexpected)).rejects.toBe(reason);
});

test("json decodes successful responses and rejects bad JSON and non-2xx without exposing content", async () => {
  const send = (async () => Response.json({data: [1]})) as typeof fetch;
  expect(await json(url, undefined, send)).toEqual({data: [1]});
  const invalid = (async () => new Response("not JSON")) as typeof fetch;
  await expect(json(url, {}, invalid)).rejects.toThrow(SyntaxError);
  const denied = (async () => Response.json({detail: "private"}, {status: 401})) as typeof fetch;
  await expect(json(`${url}?key=private`, {}, denied)).rejects.toThrow(/^HTTP 401$/);
});

const callbacks = {
  onAuth() { throw new Error("API key login does not use a browser"); },
  onPrompt: async () => " key ",
};

test("login masks the prompt and validates the trimmed key with OMP's fetch and signal", async () => {
  const {signal} = new AbortController();
  const progress: string[] = [];
  const signIn = login("Example", "example-...", async (key, send, active) => {
    expect(key).toBe("key");
    expect(send).toBe(pending);
    expect(active).toBe(signal);
    progress.push("validated");
  });
  const key = await signIn({
    ...callbacks,
    fetch: pending,
    signal,
    async onPrompt(prompt) {
      expect(prompt).toEqual({message: "Paste your Example API key", placeholder: "example-...", secret: true});
      return " \tkey\n";
    },
    onProgress: message => progress.push(message),
  });
  expect(progress).toEqual(["Validating Example API key...", "validated"]);
  expect(key).toBe("key");
});

test("login rejects blank input before validation and propagates validation errors", async () => {
  const signIn = login("Example", "key", async () => { throw new Error("denied"); });
  await expect(signIn({...callbacks, onPrompt: async () => " \t"})).rejects.toThrow("API key is required");
  await expect(signIn(callbacks)).rejects.toThrow("denied");
});

test("cancellation before or during the prompt prevents validation", async () => {
  const controller = new AbortController();
  const signIn = login("Example", "key", async () => { throw new Error("unexpected validation"); });
  const cancelled = {...callbacks, signal: controller.signal};
  const reason = new Error("cancelled");
  await expect(signIn({...cancelled, onPrompt: async () => {
    controller.abort(reason);
    return "key";
  }})).rejects.toBe(reason);
  await expect(signIn({...cancelled, onPrompt: async () => { throw new Error("unexpected prompt"); }})).rejects.toBe(reason);
});

test("a validator completing after cancellation cannot authorize storage", async () => {
  const controller = new AbortController();
  const reason = new Error("cancelled");
  const signIn = login("Example", "key", async () => controller.abort(reason));
  await expect(signIn({...callbacks, signal: controller.signal})).rejects.toBe(reason);
});

test("record accepts JSON objects but not arrays, null or scalars", () => {
  const data = {value: 2};
  expect(record(data)).toBe(data);
  for (const value of [null, undefined, [], 12, false, "{}"]) expect(record(value)).toBeUndefined();
});

test("finiteNumber preserves zero and parses nonblank finite numeric strings only", () => {
  expect(finiteNumber(0)).toBe(0);
  expect(finiteNumber(-1.5)).toBe(-1.5);
  expect(finiteNumber(" 0 ")).toBe(0);
  expect(finiteNumber("\t1.2e2")).toBe(120);
  for (const value of [null, undefined, [], {}, false, "", " \t", "1 cent", "1e999", NaN, Infinity, -Infinity]) {
    expect(finiteNumber(value)).toBeUndefined();
  }
});
