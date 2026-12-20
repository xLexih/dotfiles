export const usage = {
  object: "token_usage",
  name: "Default Token",
  total_granted: 5_000_000,
  total_used: 1_250_000,
  total_available: 3_750_000,
  unlimited_quota: false,
  expires_at: 0,
  model_limits_enabled: false,
  model_limits: {},
};
export const status = {quota_per_unit: 500_000, price: 1, usd_exchange_rate: 7.3};
export const sonnet = {
  model_name: "claude-sonnet-4-6",
  quota_type: 0,
  model_ratio: 1.5,
  completion_ratio: 5,
  cache_ratio: 0.1,
  create_cache_ratio: 1.25,
  enable_groups: ["claude_max"],
  supported_endpoint_types: ["anthropic", "openai"],
};
export const glm = {
  model_name: "glm-5.3",
  quota_type: 0,
  model_ratio: 4,
  completion_ratio: 3.5,
  cache_ratio: 0.25,
  enable_groups: ["go", "go_2"],
  supported_endpoint_types: ["openai"],
};
export const pricing = {
  success: true,
  group_ratio: {go: 0.2, go_2: 0.08, claude_max: 1.11},
  auto_groups: ["go", "go_2", "claude_max"],
  data: [sonnet, glm],
};

export function gateway(options: {
  pricing?: unknown;
  status?: unknown;
  models?: unknown;
  usage?: unknown;
  intercept?: (request: Request) => Response | Promise<Response> | undefined;
} = {}) {
  const requests: Request[] = [];
  const fetchImpl = (async (url: RequestInfo | URL, init?: RequestInit) => {
    const request = new Request(url, init);
    requests.push(request);
    const response = options.intercept?.(request);
    if (response) return response;
    switch (request.url) {
      case "https://moyuu.cc/v1/models":
        return Response.json(options.models ?? {data: [{id: glm.model_name}, {id: sonnet.model_name}]});
      case "https://moyuu.cc/api/usage/token/":
        return Response.json(options.usage ?? {code: true, data: usage});
      case "https://moyuu.cc/api/status":
        return Response.json(options.status ?? {success: true, data: status});
      case "https://moyuu.cc/api/pricing":
        return Response.json(options.pricing ?? pricing);
      default:
        throw new Error(`Unexpected request: ${request.url}`);
    }
  }) as typeof fetch;
  return {fetchImpl, requests};
}
