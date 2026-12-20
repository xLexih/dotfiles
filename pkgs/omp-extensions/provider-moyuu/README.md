# OMP Moyuu provider

Use `/login moyuu` with a [Moyuu token](https://docs.moyuu.cc/guide/create-key),
or set `MOYUU_API_KEY` before starting OMP 19. A saved login takes precedence.
The provider uses [OpenAI chat completions](https://docs.moyuu.cc/api-reference)
at `https://moyuu.cc/v1`. Login checks the response from `GET /api/usage/token/`,
including quota and expiry. It does not make a billable chat request.

## Usage

- `/usage` includes Moyuu in [OMP's native usage report](https://github.com/can1357/oh-my-pi/blob/v19.0.0/docs/extensions.md#L186-L236).
  OMP supplies the request credential and caches reports per credential.
- `/moyuu-usage` fetches fresh details for the session's current key: granted,
  used and remaining quota, percentage used, expiry and enabled model limits.
  Unlimited keys show spend without a fabricated limit. The pricing group and
  model count appear only after successful discovery for this key in this instance.

Both report the [token's quota](https://github.com/QuantumNous/new-api/blob/bd900c868ca578dbb1316288233fa86cacea929d/controller/token.go#L231-L295),
not the account wallet. CNY and USD figures estimate the public top-up value;
personal discounts and bonuses are not included.

## Model access

Discovery intersects the authenticated `/v1/models` list with any enabled token
allowlist and the [public catalog](https://moyuu.cc/api/pricing). Only token-billed
OpenAI chat models with usable prices qualify. Public data cannot grant access.
Image and video generation routes are excluded. Context and output budgets and
image input support are family estimates, not gateway guarantees.

Set `MOYUU_GROUP` to the exact [group chosen for your token](https://docs.moyuu.cc/tokens-and-groups)
to narrow discovery and select its multiplier. It does not change the token's
route. Without an override, the provider estimates the group from the visible
models. If several groups cover all of them, it uses the highest listed ratio.
If none does, or you set `MOYUU_GROUP=auto`, it uses the first matching group
in the published [automatic routing order](https://github.com/QuantumNous/new-api/blob/bd900c868ca578dbb1316288233fa86cacea929d/service/channel_select.go#L123-L155).
Custom routing and failover can change the billed group.

OMP caches the model catalog **by provider** for up to 24 hours. Run
`omp models refresh` after changing environment keys, groups or token limits.
Live discovery returns no models and logs a warning on request or pricing
failure instead of reusing a potentially different key's catalog.

## Prices

The [status endpoint](https://moyuu.cc/api/status) supplies `quota_per_unit`,
[top-up price](https://github.com/QuantumNous/new-api/blob/bd900c868ca578dbb1316288233fa86cacea929d/controller/topup.go#L174-L202)
in CNY and `usd_exchange_rate` in CNY per USD. No fixed exchange rate is used.

- For [ratio billing](https://github.com/QuantumNous/new-api/blob/bd900c868ca578dbb1316288233fa86cacea929d/service/text_quota.go#L293-L370),
  input per million tokens is `1,000,000 × model_ratio / quota_per_unit` quota
  units. Output, reads and writes use their own ratios against input.
- [Tier prices](https://github.com/QuantumNous/new-api/blob/bd900c868ca578dbb1316288233fa86cacea929d/pkg/billingexpr/settle.go#L12-L19)
  are already per million tokens. OMP shows the standard tier, not peak-hour
  or long-context surcharges. Missing cache-write prices use input, not the
  discounted read price. Explicit zero prices stay zero.
- Both use `group_ratio × price / usd_exchange_rate` to convert to USD.
  Missing or malformed conversion data stops discovery and usage conversion.
