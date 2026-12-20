import {describe, expect, it} from "bun:test";
import {oauth, usage} from "../src/account";

const profileUrl = "https://api.cline.bot/api/v1/users/me";
const params = {provider: "cline-api", credential: {type: "api_key" as const, apiKey: "test-key"}};

function accountApi(profile: unknown, balance?: unknown) {
  const urls: string[] = [];
  const fetchImpl = (async (input, init) => {
    urls.push(String(input));
    expect(init?.method ?? "GET").toBe("GET");
    expect(init?.headers).toEqual({Authorization: "Bearer test-key"});
    expect(init?.redirect).toBe("error");
    expect(init?.signal).toBeInstanceOf(AbortSignal);
    const response = input === profileUrl ? profile : balance;
    return response instanceof Response ? response : Response.json(response);
  }) as typeof fetch;
  return {urls, fetch: fetchImpl};
}

function keyLogin(api: {fetch: typeof fetch}, signal?: AbortSignal) {
  return oauth.login({
    fetch: api.fetch,
    onPrompt: async prompt => {
      expect(prompt.secret).toBe(true);
      return "  test-key  ";
    },
    onAuth: () => { throw new Error("Browser login must not run"); },
    signal,
  });
}

describe("Cline account access", () => {
  it("validates login with a profile read and stores only the key", async () => {
    const api = accountApi({id: "user-1"});
    expect(await keyLogin(api)).toBe("test-key");
    expect(api.urls).toEqual([profileUrl]);
  });

  it("rejects denied and malformed logins without exposing error bodies", async () => {
    const denied = accountApi(new Response("test-key", {status: 403}));
    await expect(keyLogin(denied)).rejects.toThrow(/^HTTP 403$/);
    await expect(keyLogin(accountApi({success: false, error: "test-key"}))).rejects.toThrow("Invalid Cline account");
    await expect(keyLogin(accountApi({success: true, data: {}}))).rejects.toThrow("invalid Cline account ID");
  });

  it("respects cancellation and rejects OAuth credentials without contacting Cline", async () => {
    const api = accountApi({id: "abc"});
    const signal = AbortSignal.abort(new Error("cancelled"));
    await expect(keyLogin(api, signal)).rejects.toThrow("cancelled");
    await expect(usage.fetchUsage({...params, signal}, api)).rejects.toThrow("cancelled");
    const legacy = {...params, credential: {type: "oauth" as const, accessToken: "old"}};
    expect(usage.supports!(legacy)).toBeFalse();
    expect(await usage.fetchUsage(legacy, api)).toBeNull();
    expect(api.urls).toEqual([]);
  });

  it("reports remaining personal credits without inventing a quota or returning profile details", async () => {
    const api = accountApi({success: true, data: {id: "user/1", email: "private", organizations: []}}, {
      success: true, data: {balance: "2.75", userId: "user/1"},
    });
    const report = await usage.fetchUsage(params, api);
    expect(api.urls).toEqual([profileUrl, "https://api.cline.bot/api/v1/users/user%2F1/balance"]);
    expect(report?.provider).toBe("cline-api");
    expect(report?.limits[0]?.amount).toEqual({unit: "credits", remaining: 2.75});
    expect(report?.limits[0]?.status).toBe("ok");
    expect(JSON.stringify(report)).not.toContain("private");
  });

  it("uses the active organization and distinguishes zero credit from missing data", async () => {
    for (const profile of [
      {id: "me", active_account_id: "org_1"},
      {id: "me", organizations: [{active: false, organizationId: "other"}, {active: true, organizationId: "org_1"}]},
    ]) {
      const api = accountApi(profile, {balance: 0, organizationId: "org_1"});
      const report = await usage.fetchUsage(params, api);
      expect(api.urls[1]).toBe("https://api.cline.bot/api/v1/organizations/org_1/balance");
      expect(report?.limits[0]).toMatchObject({
        scope: {accountId: "me", orgId: "org_1"}, amount: {remaining: 0}, status: "exhausted",
      });
    }
    for (const data of [{balance: " "}, {balance: null}, {balance: 5, userId: "other"}]) {
      await expect(usage.fetchUsage(params, accountApi({id: "me"}, data))).rejects.toThrow("Invalid Cline balance");
    }
    await expect(usage.fetchUsage(params, accountApi({id: "me"}, new Response(null, {status: 401}))))
      .rejects.toThrow("HTTP 401");
  });
});
