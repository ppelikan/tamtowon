# TamtoWon (C) 2026 ppelikan, GNU GPL v2 License
#
# Scan progress dialog
#
# Opens as a modal Dialog.  Closes itself:
#   - DialogAccept when scan completes  (summaryText is set)
#   - DialogCancel when user aborts
# Caller reads ScanProgressState(state).summaryText after app.open returns.

import owlkettle
import std/[strformat, strutils]
import ../logic/[duplicate_finder, utils, types, timing]

# ---------------------------------------------------------------------------
# Sub-views
# ---------------------------------------------------------------------------

viewable IndexingProgress:
  scanProgress: ProgressData
  elapsedTime: Duration

method view(v: IndexingProgressState): Widget =
  let p = v.scanProgress
  result = gui:
    Box(orient = OrientY, spacing = 12, margin = 12):
      Label(text = "Indexing all files...", xAlign = 0.5) {.expand: false.}
      Spinner(spinning = true) {.expand: false.}
      Label(text = "Current file: " & p.currentFile, ellipsize = EllipsizeMiddle, xAlign = 0.0) {.expand: false.}
      Label(text = fmt"Files eligible for comparison: {p.indexedFiles} ( {p.indexedFileSizes.formatSize()} )", xAlign = 0.0) {.expand: false.}
      Label(text = fmt"All files found: {p.totalFiles} ( {p.totalFileSizes.formatSize()} )", xAlign = 0.0) {.expand: false.}
      Label(text = fmt"Time elapsed: {v.elapsedTime.formatDuration()}", xAlign = 0.0) {.expand: false.}

viewable RecalculatingProgress:
  discard

method view(v: RecalculatingProgressState): Widget =
  result = gui:
    Box(orient = OrientY, spacing = 12, margin = 12):
      Label(text = "Recalculating...", xAlign = 0.5) {.expand: false.}
      Spinner(spinning = true) {.expand: false.}

viewable ComparingProgress:
  title: string
  scanProgress: ProgressData
  elapsedTime: Duration
  estimatedTimeLeft: Duration

method view(v: ComparingProgressState): Widget =
  let p = v.scanProgress
  let progressFraction =
    if p.totalCandidates > 0: clamp(p.processedFiles.float / p.totalCandidates.float, 0.0, 1.0)
    else: 0.0

  result = gui:
    Box(orient = OrientY, spacing = 12, margin = 12):
      Label(text = v.title, xAlign = 0.5) {.expand: false.}
      ProgressBar(fraction = progressFraction) {.expand: false.}
      Label(text = fmt"{progressFraction * 100.0:.1f}%", xAlign = 0.5) {.expand: false.}
      Label(text = "Current file: " & p.currentFile, ellipsize = EllipsizeMiddle, xAlign = 0.0) {.expand: false.}
      Label(text = fmt"Current file size: {p.currentFileSize.formatSize()}", xAlign = 0.0) {.expand: false.}
      Label(text = fmt"Compared candidates: {p.processedFiles} / {p.totalCandidates}", xAlign = 0.0) {.expand: false.}
      Label(text = fmt"Confirmed duplicates so far: {p.duplicateFiles} ( {p.duplicateFileSizes.formatSize()} )", xAlign = 0.0) {.expand: false.}
      Label(text = fmt"Files eligible for comparison: {p.indexedFiles} ( {p.indexedFileSizes.formatSize()} )", xAlign = 0.0) {.expand: false.}
      Label(text = fmt"All files found: {p.totalFiles} ( {p.totalFileSizes.formatSize()} )", xAlign = 0.0) {.expand: false.}
      Label(text = fmt"Time elapsed: {v.elapsedTime.formatDuration()}", xAlign = 0.0) {.expand: false.}
      Label(text = fmt"ETA: {v.estimatedTimeLeft.formatDuration()}", xAlign = 0.0) {.expand: false.}

# ---------------------------------------------------------------------------
# ScanProgress viewable
# ---------------------------------------------------------------------------

viewable ScanProgress:
  logic: DuplicateFinder
  scanProgress: ProgressData   ## internal; written by onScanTick
  summaryText: string          ## set on completion; read by caller after dialog closes
  responded: bool              ## guard: only call v.respond() once

# ---------------------------------------------------------------------------
# Module-level scan job state
# ---------------------------------------------------------------------------

var scanProgressRef*: ScanProgressState = nil
var scanTimer: ScanTimer
var scanLogic: DuplicateFinder

proc onScanTick(p: ProgressData) {.nimcall.} =
  ## Tick callback - runs on the job thread; updates state and requests a redraw.
  if scanProgressRef.isNil: return
  if p.stage != scanProgressRef.scanProgress.stage:
    scanTimer.onStageChange()
  scanProgressRef.scanProgress = p
  if p.stage == eCompleted:
    scanProgressRef.summaryText =
      scanProgressRef.logic.formatSummary(p, scanTimer.totalElapsed())
  scanProgressRef.app.redrawFromThread()

proc prepareScan*(logic: DuplicateFinder) =
  ## Reset and start the scan job.  Call before opening the ScanProgress dialog.
  scanLogic = logic
  scanTimer = newScanTimer()
  scanJobRun(proc() {.nimcall.} =
    scanLogic.findDuplicates()
  , onScanTick)

proc abortAndClearScan*() =
  ## Abort an in-progress scan (if any) and clear module-level references.
  if scanJobRunning():
    scanSetFlag(srAbort)
    scanJobJoin()
  scanProgressRef = nil

# ---------------------------------------------------------------------------
# ScanProgress view method
# ---------------------------------------------------------------------------

method view(v: ScanProgressState): Widget =
  if v.responded:
    return gui: Box(orient = OrientY)

  scanProgressRef = v

  let p = v.scanProgress

  # Scan finished - close dialog with Accept so caller can read summaryText.
  if p.stage != eUninitialized and not scanJobRunning():
    scanJobJoin()
    scanProgressRef = nil
    v.responded = true
    v.respond(DialogResponse(kind: DialogAccept))
    return gui: Box(orient = OrientY)

  let elapsed = scanTimer.stageElapsed()
  let eta =
    if p.stage in {eComparingFiles1, eComparingFiles2} and
       p.processedFiles > 0 and p.totalCandidates > p.processedFiles:
      let secsPerFile = elapsed.inSeconds.float / p.processedFiles.float
      let remaining = p.totalCandidates - p.processedFiles
      initDuration(seconds = (secsPerFile * remaining.float).int64)
    else:
      DurationZero

  result = gui:
    Dialog:
      title = "Scanning for duplicates..."
      defaultSize = (600, 360)

      Box(orient = OrientY, spacing = 6, margin = 12):
        case p.stage
        of eIndexing:
          IndexingProgress:
            scanProgress = p
            elapsedTime = elapsed
        of eRecalculating:
          RecalculatingProgress()
        of eComparingFiles1:
          ComparingProgress:
            title = "Comparing files - stage 1/2"
            scanProgress = p
            elapsedTime = elapsed
            estimatedTimeLeft = eta
        of eComparingFiles2:
          ComparingProgress:
            title = "Comparing files - stage 2/2"
            scanProgress = p
            elapsedTime = elapsed
            estimatedTimeLeft = eta
        else:
          RecalculatingProgress()
        Box(orient = OrientY) {.expand: true.}
        Button(text = "Abort", style = [ButtonDestructive], tooltip = "Cancel the scan") {.expand: false.}:
          proc clicked() =
            if not v.responded:
              v.responded = true
              abortAndClearScan()
              v.respond(DialogResponse(kind: DialogCancel))

export ScanProgress, ScanProgressState
