# TamtoWon (C) 2026 ppelikan, GNU GPL v2 License
##
## Race-condition-free job runner — supports multiple independent runners
## in a single program, each with their own Progress and Request types.
##
## Race-condition-free contract:
##   - The *job thread* is the sole WRITER of ``{name}Progress``.
##     The main thread only reads it via ``{name}GetProgress()``.
##   - The *main thread* is the sole WRITER of ``{name}Requests``.
##     The job thread only reads flags via ``{name}CheckFlag()``.
##   - ``{name}TickProc`` and ``{name}JobProc`` are set once before
##     ``createThread`` and never modified again.
##
## Usage
## -----
##   declareJobRunner(myRunner, MyProgress, MyRequest)
##
## This injects the following API into your module (prefix = myRunner):
##
##   updateProgress(myRunner, field = val, other += delta)   ← macro
##   myRunnerCheckFlag(flag)  → bool
##   myRunnerSetFlag(flag)
##   myRunnerClearFlag(flag)
##   myRunnerResetFlags()
##   myRunnerResetProgress()
##   myRunnerGetProgress()    → MyProgress
##   myRunnerJobRun(jobProc, tickProc, intervalMs = 100)
##   myRunnerJobRunning()     → bool
##   myRunnerJobJoin()
##
## Compile with: nim c --threads:on -r yourfile.nim

import times, macros, std/monotimes

export times   # getMonoTime / inMilliseconds needed at updateProgress call sites

# ---------------------------------------------------------------------------
# updateProgress macro
#
# First argument: the runner name identifier (e.g. `compute`).
# Remaining arguments: field updates — either `field = value` or `field += delta`.
#
# The macro derives variable names by concatenating the runner name with
# fixed suffixes matching what declareJobRunner injects (Progress, LastTick, …).
# ---------------------------------------------------------------------------

macro updateProgress*(name: untyped, args: varargs[untyped]): untyped =
  let progressVar = ident(name.strVal & "Progress")
  let lastTickVar = ident(name.strVal & "LastTick")
  let tickMsVar   = ident(name.strVal & "TickMs")
  let tickProcVar = ident(name.strVal & "TickProc")

  result = newStmtList()

  for arg in args:
    case arg.kind
    of nnkExprEqExpr:
      # field = value  →  {name}Progress.field = value
      result.add newAssignment(
        newDotExpr(progressVar, arg[0]),
        arg[1])
    of nnkInfix:
      # field += delta  →  {name}Progress.field = {name}Progress.field + delta
      # Strip trailing '=' to get the base binary operator: "+=" → "+"
      let baseOp = ident(arg[0].strVal[0..^2])
      let field  = newDotExpr(progressVar, arg[1])
      result.add newAssignment(
        field,
        newTree(nnkInfix, baseOp, field, arg[2]))
    else:
      error("updateProgress: expected `field = value` or `field += delta`", arg)

  # Periodic tick: fire tickProc every tickMs milliseconds.
  result.add quote do:
    block:
      let jrNow = getMonoTime()
      if (jrNow - `lastTickVar`).inMilliseconds >= `tickMsVar`:
        `lastTickVar` = jrNow
        {.cast(gcsafe).}:
          if `tickProcVar` != nil: `tickProcVar`(`progressVar`)

# ---------------------------------------------------------------------------
# declareJobRunner template
#
# Generates a self-contained set of globals and procs for one runner,
# every identifier prefixed with `name` to avoid clashes with other runners.
# Call once per runner at module (top) level.
# ---------------------------------------------------------------------------

template declareJobRunner*(name: untyped,
                           ProgressType: typedesc,
                           RequestType:  typedesc) =
  ## Declare a self-contained job runner identified by ``name``.
  ##
  ## Example:
  ##   declareJobRunner(compute, ComputeProgress, ComputeRequest)
  ##
  ## Generates: computeCheckFlag, computeSetFlag, computeJobRun, …

  # {.inject.} prevents Nim template hygiene from mangling these names.
  # The updateProgress macro must construct and resolve them as plain strings.

  var `name Progress` {.global, inject.}: ProgressType   # job writes / main reads
  var `name Requests` {.global, inject.}: array[RequestType, bool]  # main writes / job reads
  var `name LastTick` {.global, inject.}: MonoTime        # zero = first call always ticks
  var `name TickMs`   {.global, inject.}: int64 = 100
  var `name TickProc` {.global, inject.}: proc(p: ProgressType) {.nimcall.}
  var `name JobProc`  {.global, inject.}: proc() {.nimcall.}
  var `name Thread`   {.global, inject.}: Thread[int]

  proc `name ThreadEntry`(dummy: int) {.thread.} =
    {.cast(gcsafe).}:
      if `name JobProc` != nil: `name JobProc`()
      if `name TickProc` != nil: `name TickProc`(`name Progress`) # last update after finish

  proc `name SetFlag`*(flag: RequestType) =
    ## Signal a request to the job thread (call from **main thread**).
    `name Requests`[flag] = true

  proc `name ClearFlag`*(flag: RequestType) =
    ## Withdraw a request flag (call from **main thread**).
    `name Requests`[flag] = false

  proc `name ResetFlags`() =
    ## Clear every request flag.
    for f in RequestType: `name Requests`[f] = false

  proc `name ResetProgress`() =
    ## Reset progress to its default/zero value.
    `name Progress` = default(ProgressType)

  proc `name CheckFlag`*(flag: RequestType): bool =
    ## Test a request flag (call from **job thread**).
    `name Requests`[flag]

  proc `name JobRun`*(job        : proc() {.nimcall.},
                      tickProc   : proc(p: ProgressType) {.nimcall.},
                      intervalMs : int64 = 100) =
    ## Launch ``job`` on a new background thread.
    `name JobProc`  = job
    `name TickProc` = tickProc
    `name TickMs`   = intervalMs
    `name LastTick` = getMonoTime()
    `name ResetFlags`()
    `name ResetProgress`()
    createThread(`name Thread`, `name ThreadEntry`, 0)

  proc `name JobRunning`*(): bool =
    ## ``true`` while the job thread is alive.
    `name Thread`.running

  proc `name JobJoin`*() =
    ## Block until the job thread finishes.
    if `name Thread`.running:
      joinThread(`name Thread`)
