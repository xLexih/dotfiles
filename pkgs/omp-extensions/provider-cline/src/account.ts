import type {UsageProvider} from "@oh-my-pi/pi-ai";
import {finiteNumber, json, login, record} from "../../shared/index";

export const provider = "cline-api";
export const baseUrl = "https://api.cline.bot/api/v1";

async function accountGet(path: string, key: string, fetchImpl: typeof fetch, signal?: AbortSignal) {
  const response = record(await json(`${baseUrl}/${path}`, {
    headers: {Authorization: `Bearer ${key}`},
    redirect: "error",
    signal,
  }, fetchImpl));
  const data = response?.success === true ? record(response.data) : response;
  if (!data || (response?.success !== undefined && response.success !== true)) {
    throw new Error("Invalid Cline account response");
  }
  return data;
}

function accountId(value: unknown): string {
  if (typeof value !== "string" || !value.trim() || value === "." || value === "..") {
    throw new Error("Missing or invalid Cline account ID");
  }
  return value;
}

async function accountRead(key: string, fetchImpl: typeof fetch, signal?: AbortSignal) {
  const profile = await accountGet("users/me", key, fetchImpl, signal);
  const userId = accountId(profile.id);
  const activeId = profile.active_account_id == null ? userId : accountId(profile.active_account_id);
  let orgId = activeId === userId ? undefined : activeId;
  if (profile.organizations != null) {
    if (!Array.isArray(profile.organizations)) throw new Error("Invalid Cline organizations");
    for (const item of profile.organizations) {
      const org = record(item);
      if (typeof org?.active !== "boolean") throw new Error("Invalid Cline organization");
      if (!org.active) continue;
      const id = accountId(org.organizationId);
      if ((orgId && id !== orgId) || profile.active_account_id === userId) {
        throw new Error("Conflicting active Cline accounts");
      }
      orgId = id;
    }
  }
  return {userId, orgId};
}

export const oauth = {
  name: "Cline API (paid)",
  login: login("Cline", "app.cline.bot → Settings → API Keys", async (key, fetchImpl, signal) => {
    await accountRead(key, fetchImpl, signal);
  }),
};

export const usage: UsageProvider = {
  id: provider,
  validatesCredentials: true,
  retainLastGoodOnFailure: false,
  supports: ({credential}) => credential.type === "api_key" && Boolean(credential.apiKey?.trim()),
  async fetchUsage({credential, signal}, ctx) {
    const key = credential.apiKey?.trim();
    if (credential.type !== "api_key" || !key) return null;
    const fetchImpl = ctx.fetch as typeof fetch;
    const {userId, orgId} = await accountRead(key, fetchImpl, signal);
    const owner = orgId ?? userId;
    const path = `${orgId ? "organizations" : "users"}/${encodeURIComponent(owner)}/balance`;
    const data = await accountGet(path, key, fetchImpl, signal);
    const reportedId = orgId ? data.organizationId : data.userId;
    const remaining = finiteNumber(data.balance);
    if (remaining === undefined || (reportedId !== undefined && reportedId !== owner)) {
      throw new Error("Invalid Cline balance response");
    }
    return {
      provider,
      fetchedAt: Date.now(),
      limits: [{
        id: "balance",
        label: orgId ? "Organization credits" : "Personal credits",
        scope: {provider, accountId: userId, orgId},
        amount: {unit: "credits", remaining},
        status: remaining <= 0 ? "exhausted" : "ok",
      }],
    };
  },
};
