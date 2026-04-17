# TamtoWon (C) 2026 ppelikan, GNU GPL v2 License
# Scan timing tracker - tracks when the entire scan started and when the
# current stage started so elapsed/ETA values can be computed in the view
# without coupling UI code to std/times directly in app.nim.

import std/times

export times

type
  ScanTimer* = object
    startedAt*: DateTime
    stageStartedAt*: DateTime

proc newScanTimer*(): ScanTimer =
  let t = now()
  ScanTimer(startedAt: t, stageStartedAt: t)

proc totalElapsed*(t: ScanTimer): Duration =
  now() - t.startedAt

proc stageElapsed*(t: ScanTimer): Duration =
  now() - t.stageStartedAt

proc onStageChange*(t: var ScanTimer) =
  ## Call when the scan transitions to a new stage to reset stage timing.
  t.stageStartedAt = now()
