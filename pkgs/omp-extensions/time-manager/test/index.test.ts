import {expect, test} from "bun:test";
import type {ExtensionAPI} from "@oh-my-pi/pi-coding-agent";
import {createTimeManager} from "../src/index";

function session(hasUI = true) {
  let now = 0;
  let status: string | undefined;
  let tick: (() => void) | undefined;
  const ctx = {
    hasUI,
    ui: {
      setStatus(key: string, text: string | undefined) {
        expect(key).toBe("time-manager");
        status = text;
      },
    },
    setInterval(callback: () => void, delay: number) {
      expect(tick).toBeUndefined();
      expect(delay).toBe(1_000);
      tick = callback;
      return callback;
    },
    clearTimer(handle: unknown) {
      expect(handle).toBe(tick);
      tick = undefined;
    },
  };
  type Handler = (event: object, context: typeof ctx) => void;
  const handlers = new Map<string, Handler>();
  createTimeManager(() => now)({
    on(name: string, handler: Handler) {
      handlers.set(name, handler);
    },
  } as unknown as ExtensionAPI);
  return {
    emit(at: number, type: string, event: object = {}) {
      now = at;
      handlers.get(type)!({type, ...event}, ctx);
      return status;
    },
    tick(at: number) {
      now = at;
      tick!();
      return status;
    },
    running: () => tick !== undefined,
  };
}

test("one total spans tool use, steering, an idle pause and a resumed loop", () => {
  const {emit, tick, running} = session();
  emit(0, "before_agent_start", {reason: "prompt"});
  expect(emit(1_500, "agent_start")).toBe("Total 0:01");
  expect(emit(2_000, "before_provider_request")).toBe("Total 0:02 · Task 0:00");
  emit(3_000, "message_end", {message: {role: "user"}});
  expect(tick(4_000)).toBe("Total 0:04 · Task 0:02");
  emit(5_000, "message_end", {message: {role: "assistant", stopReason: "toolUse"}});
  emit(8_000, "turn_end");
  emit(9_000, "before_agent_start", {reason: "prompt"});
  emit(10_000, "agent_end", {willContinue: true, awaitingAsyncWork: true});
  expect(tick(3_662_000)).toBe("Total 1:01:02 · Task 0:03");
  emit(3_663_000, "agent_start");
  emit(3_664_000, "before_provider_request");
  emit(3_665_000, "before_provider_request");
  expect(emit(3_667_000, "turn_end")).toBe("Total 1:01:07 · Task 0:02");
  expect(emit(3_669_000, "agent_end")).toBe("Total 1:01:09 · Task 0:02");
  expect(running()).toBe(false);
  expect(emit(3_672_000, "agent_start")).toBe("Total 0:00");
});

test("aborts freeze both values immediately and a late agent_end cannot change them", () => {
  const {emit, running} = session();
  emit(0, "agent_start");
  emit(1_000, "before_provider_request");
  const status = emit(3_000, "message_end", {message: {role: "assistant", stopReason: "aborted"}});
  expect(status).toBe("Total 0:03 · Task 0:02");
  expect(running()).toBe(false);
  expect(emit(9_000, "agent_end")).toBe(status);
});

test("revival, side requests and uncommitted prompts do not start a timer", () => {
  const {emit, running} = session();
  emit(0, "before_agent_start", {reason: "revive"});
  expect(emit(1_000, "before_provider_request")).toBeUndefined();
  expect(running()).toBe(false);
  expect(emit(2_000, "agent_start")).toBe("Total 0:00");
  emit(3_000, "agent_end");
  expect(emit(4_000, "before_agent_start", {reason: "prompt"})).toBe("Total 0:01");
  expect(running()).toBe(false);
});

for (const event of ["session_switch", "session_clear", "session_shutdown"]) {
  test(`${event} clears the status and managed interval`, () => {
    const {emit, running} = session();
    emit(0, "agent_start");
    expect(emit(1_000, event)).toBeUndefined();
    expect(running()).toBe(false);
  });
}

test("headless sessions never schedule UI updates", () => {
  const {emit, running} = session(false);
  emit(0, "before_agent_start", {reason: "prompt"});
  emit(1_000, "agent_start");
  expect(emit(2_000, "before_provider_request")).toBeUndefined();
  expect(running()).toBe(false);
});
