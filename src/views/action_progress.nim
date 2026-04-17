# TamtoWon (C) 2026 ppelikan, GNU GPL v2 License
#
# File action progress dialog (shown while delete/move is in progress)
# Opens as a modal Dialog.  Closes itself:
#   - DialogAccept when job finishes  (fileActionProgress field holds result)
#   - DialogCancel when user aborts
# Caller reads FileActionProgressDialogState(state).fileActionProgress after open returns.

import owlkettle
import std/strformat
import ../logic/file_actions

export file_actions

viewable FileActionProgressDialog:
  progress: FileActionProgress   ## internal; written by onFileActionTick
  responded: bool                ## guard: only call v.respond() once

var fileActionProgressRef*: FileActionProgressDialogState = nil

proc onFileActionTick*(p: FileActionProgress) {.nimcall.} =
  ## Tick callback - runs on the job thread; updates state and requests a redraw.
  if fileActionProgressRef.isNil: return
  fileActionProgressRef.progress = p
  fileActionProgressRef.app.redrawFromThread()

method view(v: FileActionProgressDialogState): Widget =
  if v.responded:
    return gui: Box(orient = OrientY)

  fileActionProgressRef = v

  let p = v.progress

  # Job finished - close dialog with Accept.
  if p.done and not fileActionJobRunning():
    fileActionJobJoin()
    fileActionProgressRef = nil
    v.responded = true
    v.respond(DialogResponse(kind: DialogAccept))
    return gui: Box(orient = OrientY)

  let progressFraction =
    if p.total > 0: clamp(p.processed.float / p.total.float, 0.0, 1.0)
    else: 0.0

  let title = case p.kind
    of fakDelete: "Deleting marked files..."
    of fakMove:   "Moving marked files..."

  result = gui:
    Dialog:
      title = title
      defaultSize = (560, 280)

      Box(orient = OrientY, spacing = 12, margin = 24):
        Label(text = title, xAlign = 0.5) {.expand: false.}
        ProgressBar(fraction = progressFraction) {.expand: false.}
        Label(text = fmt"{progressFraction * 100.0:.1f}%", xAlign = 0.5) {.expand: false.}
        Label(text = "Current file: " & p.currentFile,
              ellipsize = EllipsizeMiddle, xAlign = 0.0) {.expand: false.}
        Label(text = fmt"Processed: {p.processed} / {p.total}",
              xAlign = 0.0) {.expand: false.}
        Box(orient = OrientY) {.expand: true.}
        Button(text = "Abort", style = [ButtonDestructive], tooltip = "Cancel the file operation") {.expand: false.}:
          proc clicked() =
            if not v.responded:
              v.responded = true
              fileActionSetFlag(farAbort)
              fileActionJobJoin()
              fileActionProgressRef = nil
              v.respond(DialogResponse(kind: DialogCancel))

export FileActionProgressDialog, FileActionProgressDialogState
