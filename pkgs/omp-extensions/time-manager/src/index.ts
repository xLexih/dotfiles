import type {ExtensionContext, ExtensionFactory} from "@oh-my-pi/pi-coding-agent";

const STATUS_KEY = "time-manager";

type Run = {
  startedAt: number;
  callStartedAt?: number;
  lastTask?: string;
  timer: Timer;
};

function duration(milliseconds: number): string {
  const seconds = Math.floor(milliseconds / 1_000);
  const hours = Math.floor(seconds / 3_600);
  const minutes = Math.floor(seconds / 60) % 60;
  const prefix = hours ? `${hours}:${String(minutes).padStart(2, "0")}` : minutes;
  return `${prefix}:${String(seconds % 60).padStart(2, "0")}`;
}

export function createTimeManager(now: () => number = () => performance.now()): ExtensionFactory {
  return pi => {
    let preparedAt: number | undefined;
    let run: Run | undefined;

    function render(ctx: ExtensionContext, at: number) {
      if (!run) return;
      const task = run.callStartedAt === undefined ? run.lastTask : duration(at - run.callStartedAt);
      const total = `Total ${duration(at - run.startedAt)}`;
      ctx.ui.setStatus(STATUS_KEY, task ? `${total} · Task ${task}` : total);
    }

    function callFinish(ctx: ExtensionContext) {
      if (run?.callStartedAt === undefined) return;
      const at = now();
      run.lastTask = duration(at - run.callStartedAt);
      run.callStartedAt = undefined;
      render(ctx, at);
    }

    function stop(ctx: ExtensionContext) {
      if (run) ctx.clearTimer(run.timer);
      run = undefined;
      preparedAt = undefined;
    }

    function finish(ctx: ExtensionContext) {
      render(ctx, now());
      stop(ctx);
    }

    function reset(_event: unknown, ctx: ExtensionContext) {
      stop(ctx);
      ctx.ui.setStatus(STATUS_KEY, undefined);
    }

    pi.on("before_agent_start", (event, ctx) => {
      if (ctx.hasUI && !run && event.reason === "prompt") preparedAt = now();
    });
    pi.on("agent_start", (_event, ctx) => {
      if (!ctx.hasUI || run) return;
      const at = now();
      run = {
        startedAt: preparedAt ?? at,
        timer: ctx.setInterval(() => render(ctx, now()), 1_000),
      };
      render(ctx, at);
    });
    pi.on("before_provider_request", (_event, ctx) => {
      if (!run) return;
      run.callStartedAt = now();
      render(ctx, run.callStartedAt);
    });
    pi.on("message_end", ({message}, ctx) => {
      if (message.role !== "assistant") return;
      if (message.stopReason === "aborted") finish(ctx);
      else callFinish(ctx);
    });
    pi.on("turn_end", (_event, ctx) => callFinish(ctx));
    pi.on("agent_end", ({willContinue}, ctx) => {
      if (!willContinue) finish(ctx);
    });
    pi.on("session_clear", reset);
    pi.on("session_switch", reset);
    pi.on("session_shutdown", reset);
  };
}

export default createTimeManager();
