import type {ExtensionFactory} from "@oh-my-pi/pi-coding-agent";
import {zenFetch} from "./fetch.ts";

// The gateway checks only the client version: 1.17 or later, or 2.x.
const clientVersion = "2.3.2";

const zenFreeExtension: ExtensionFactory = pi => {
  const version = process.env.OPENCODE_UA_VERSION?.trim() || clientVersion;
  let warned = false;
  globalThis.fetch = zenFetch(globalThis.fetch, version, () => {
    if (warned) return;
    warned = true;
    pi.logger.warn("OpenCode Zen free quota exhausted for this IP address. Requests fail with 429 until it resets.");
  });
};

export default zenFreeExtension;
