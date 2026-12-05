# omp-provider-gemini-free

Google Gemini free-tier models as an Oh My Pi provider.

Models run on Google's native generativelanguage API via omp's built-in
`google-generative-ai` client (`@google/genai` SDK). Auth uses a free
[Google AI Studio](https://aistudio.google.com/apikey) API key — no billing
attached. Costs are display-only zeros; free-tier quota is per project
(RPD resets midnight Pacific, no published RPM/RPD numbers).

Curated free-tier model ids live in `src/catalog.ts` (from
https://ai.google.dev/gemini-api/docs/pricing, verified 2026-11-22). The
provider filters the live `GET /v1beta/models` list down to those ids;
unknown ids are skipped until curated. Free-tier 429s carry a
`-FreeTier` quota id.

## Usage

1. Get a key at https://aistudio.google.com/apikey.
2. `omp` → provider `gemini-free` → login (paste key), or export
   `GEMINI_API_KEY`.

Environment overrides: `GEMINI_API_KEY`, `GEMINI_BASE_URL` (default
`https://generativelanguage.googleapis.com`).

Paid-only ids (`gemini-4-*`, pro previews, image/omni models) are
deliberately not registered.
