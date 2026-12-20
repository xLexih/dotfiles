# OMP time manager

This extension shows elapsed model-call and original-prompt durations in OMP's
status bar:

```text
Total 1:22 · Task 0:12
```

`Total` counts from prompt preparation through the end of the run, including tools,
retries, and pauses for background work. `Task` counts the latest provider request
until the assistant message or turn ends. Cancelling an assistant response freezes
both values. Completed times stay visible until the next run or session reset.

OMP 19 can stop streaming between loops. Only a final `agent_end` without
[`willContinue`](https://github.com/can1357/oh-my-pi/blob/v19.0.0/packages/coding-agent/src/extensibility/shared-events.ts#L219-L235)
ends the total timer normally. The extension uses a [managed timer](https://github.com/can1357/oh-my-pi/blob/v19.0.0/docs/extensions.md#background-work-ctxsetinterval--ctxsettimeout)
only while a run is active in the UI.
