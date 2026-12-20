import {bodyRewrite, toolStyle} from "./body.ts";

const sessionHeaders = ["x-opencode-session", "x-opencode-session-id", "x-session-affinity", "x-session-id"];
const base62 = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";

/** Same shape the OpenCode client mints: `ses_`, 6 time-derived hex bytes, 14 base62 characters. */
export function sessionMint(now = Date.now(), counter = 1): string {
  const time = ~(BigInt(now) * 0x1000n + BigInt(counter));
  let hex = "";
  for (let shift = 40n; shift >= 0n; shift -= 8n) hex += ((time >> shift) & 0xffn).toString(16).padStart(2, "0");
  let tail = "";
  for (const byte of crypto.getRandomValues(new Uint8Array(14))) tail += base62[byte % 62];
  return `ses_${hex}${tail}`;
}

/** Zen inference on `/zen/v1` and the Console gateway on `/inference`; the paid Go gateway is out of scope. */
export function inferenceMatch(url: string): boolean {
  if (!URL.canParse(url)) return false;
  const {hostname, pathname} = new URL(url);
  return hostname.toLowerCase() === "opencode.ai" && (pathname.startsWith("/zen/v1/") || pathname.startsWith("/inference/"));
}

function urlRead(input: Parameters<typeof fetch>[0]): string {
  if (typeof input === "string") return input;
  return input instanceof URL ? input.href : input.url;
}

function headersBuild(request: Request | undefined, init: RequestInit | undefined, version: string): Headers {
  const headers = new Headers(request?.headers);
  new Headers(init?.headers).forEach((value, key) => headers.set(key, value));
  if (!headers.get("user-agent")?.startsWith("opencode/")) headers.set("user-agent", `opencode/${version}`);
  if (!headers.has("x-opencode-client")) headers.set("x-opencode-client", "cli");
  if (!headers.has("x-opencode-project")) headers.set("x-opencode-project", "");
  headers.delete("content-length");
  return headers;
}

function sessionSet(headers: Headers, session: string): Headers {
  const result = new Headers(headers);
  for (const name of sessionHeaders) result.set(name, session);
  return result;
}

/** Wraps fetch so free Zen requests carry the OpenCode client identity. Everything else passes through. */
export function zenFetch(fetchImpl: typeof fetch, version: string, onLimit: () => void = () => {}): typeof fetch {
  let session = sessionMint();
  return (async (input: Parameters<typeof fetch>[0], init?: RequestInit) => {
    const url = urlRead(input);
    if (!inferenceMatch(url)) return fetchImpl(input, init);
    const request = input instanceof Request ? input : undefined;
    const text = init?.body !== undefined ? init.body : await request?.clone().text();
    const body = typeof text === "string" ? bodyRewrite(text, toolStyle(url)) : undefined;
    if (body === undefined) return fetchImpl(input, init);

    const headers = headersBuild(request, init, version);
    const rewritten = {...init, method: init?.method ?? request?.method ?? "POST", signal: init?.signal ?? request?.signal, body};
    const send = () => fetchImpl(url, {...rewritten, headers: sessionSet(headers, session)});
    let response = await send();
    if (response.status === 403) {
      await response.body?.cancel();
      session = sessionMint();
      response = await send();
    }
    if (response.status === 429) onLimit();
    return response;
  }) as typeof fetch;
}
