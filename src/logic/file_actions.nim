# TamtoWon (C) 2026 ppelikan, GNU GPL v2 License
# File action logic (delete/move marked files across all duplicate groups)

import std/[os, sequtils, strformat, sets, strutils, times]
import types, jobrunner

export types

# -----------------------------------------------------------------------------
# Shared helpers for file operations (used by both sync and async code)
# -----------------------------------------------------------------------------

type
  FileOpResult* = enum
    foSuccess, foSkipped, foFailed

proc deleteFileWithLogging*(path: string, log: var string, succeeded: var seq[string]): FileOpResult =
  ## Delete single file, appending to log. Works in both release and debug modes.
  when defined(release):
    try:
      removeFile(path)
      log.add("Deleted: " & path & "\n")
      succeeded.add(path)
      result = foSuccess
    except OSError as e:
      log.add("Failed to delete: " & path & " (" & e.msg & ")\n")
      result = foFailed
  else:
    echo "DEBUG: Would delete: " & path
    log.add("(debug) Would delete: " & path & "\n")
    succeeded.add(path)
    result = foSuccess

proc moveFileWithLogging*(src, dest: string, log: var string, succeeded: var seq[string],
                          isInsideScanDir: bool, updated: var seq[(string, string)]): FileOpResult =
  ## Move single file, appending to log. Works in both release and debug modes.
  when defined(release):
    try:
      moveFile(src, dest)
      log.add(fmt"Moved: {src} -> {dest}" & "\n")
      if isInsideScanDir:
        updated.add((src, dest))
      else:
        succeeded.add(src)
      result = foSuccess
    except OSError as e:
      log.add("Failed to move: " & src & " (" & e.msg & ")\n")
      result = foFailed
  else:
    echo "DEBUG: Would move: " & src & " -> " & dest
    log.add(fmt"(debug) Would move: {src} -> {dest}" & "\n")
    if isInsideScanDir:
      updated.add((src, dest))
    else:
      succeeded.add(src)
    result = foSuccess

type
  FileActionKind* = enum
    fakDelete
    fakMove

  FileActionRequest* = enum
    farAbort

  FileActionProgress* = object
    kind*: FileActionKind
    total*: int
    processed*: int
    currentFile*: string
    done*: bool
    actionLog*: string
    succeededFiles*: seq[string]
    ## For move: pairs (oldPath, newPath) for files moved INTO a scanned dir
    updatedFiles*: seq[(string, string)]

# Declare the job runner for file actions
declareJobRunner(fileAction, FileActionProgress, FileActionRequest)

proc hasGroupWithAllFilesMarked*(logic: DuplicateFinder): bool =
  ## Returns true if any duplicate group has ALL its files marked for action.
  for group in logic.duplicateGroups:
    let markedCount = group.files.countIt(it.checked)
    if markedCount > 0 and markedCount == group.files.len:
      return true
  return false

proc getMarkedFiles*(logic: DuplicateFinder): seq[string] =
  result = @[]
  for group in logic.duplicateGroups:
    for file in group.files:
      if file.checked:
        result.add(file.path)

proc removeMarkedFromGroups*(logic: DuplicateFinder, removedFiles: seq[string]) =
  ## Remove files from duplicate groups; remove groups that end up with <=1 file.
  let removedSet = removedFiles.toHashSet()
  var newGroups: seq[DuplicateGroup] = @[]
  for group in logic.duplicateGroups:
    var newFiles: seq[DupFile] = @[]
    for file in group.files:
      if file.path notin removedSet:
        newFiles.add(file)
    if newFiles.len > 1:
      var newGroup = group
      newGroup.files = newFiles
      newGroups.add(newGroup)
  logic.duplicateGroups = newGroups

proc applyMoveUpdates*(logic: DuplicateFinder, updates: seq[(string, string)]) =
  ## Update file paths in duplicate groups for files moved into a scanned directory.
  for (oldPath, newPath) in updates:
    for gi in 0..<logic.duplicateGroups.len:
      for fi in 0..<logic.duplicateGroups[gi].files.len:
        if logic.duplicateGroups[gi].files[fi].path == oldPath:
          logic.duplicateGroups[gi].files[fi].path = newPath

# ---------------------------------------------------------------------------
# Job-level globals (set before launching the background thread)
# ---------------------------------------------------------------------------

var faLogic    {.global.}: DuplicateFinder
var faKind     {.global.}: FileActionKind
var faTargetDir{.global.}: string
var faDirList  {.global.}: seq[string]

proc fileActionWorker() {.nimcall.} =
  let logic = faLogic
  if logic.isNil: return

  let markedFiles = getMarkedFiles(logic)
  let total = markedFiles.len
  updateProgress(fileAction,
    kind = faKind,
    total = total,
    processed = 0,
    done = false,
    actionLog = "",
    succeededFiles = @[],
    updatedFiles = @[])

  var log = ""
  var succeeded: seq[string] = @[]
  var updated: seq[(string, string)] = @[]

  case faKind
  of fakDelete:
    for i, filePath in markedFiles:
      if fileActionCheckFlag(farAbort): break
      updateProgress(fileAction, currentFile = filePath, processed = i)
      discard deleteFileWithLogging(filePath, log, succeeded)

  of fakMove:
    let targetDir = faTargetDir
    let dirList = faDirList
    for i, filePath in markedFiles:
      if fileActionCheckFlag(farAbort): break
      updateProgress(fileAction, currentFile = filePath, processed = i)

      let fileName = filePath.extractFilename()
      let destPath = targetDir / fileName

      # Check whether the target directory is inside one of the scanned dirs
      let normalTarget = normalizedPath(targetDir)
      var isInsideScanDir = false
      for scanDir in dirList:
        let normalScan = normalizedPath(scanDir)
        if normalTarget.startsWith(normalScan) and
           (normalTarget.len == normalScan.len or
            normalTarget[normalScan.len] == DirSep):
          isInsideScanDir = true
          break

      discard moveFileWithLogging(filePath, destPath, log, succeeded, isInsideScanDir, updated)

  updateProgress(fileAction,
    processed = total,
    done = true,
    actionLog = log,
    succeededFiles = succeeded,
    updatedFiles = updated)

# ---------------------------------------------------------------------------
# Public start procs
# ---------------------------------------------------------------------------

proc startDeleteAction*(logic: DuplicateFinder,
                        tickProc: proc(p: FileActionProgress) {.nimcall.}) =
  faLogic = logic
  faKind = fakDelete
  fileActionResetProgress()
  fileActionResetFlags()
  fileActionJobRun(fileActionWorker, tickProc)

proc formatActionReport*(p: FileActionProgress): string =
  let actionName = case p.kind
    of fakDelete: "deletion"
    of fakMove:   "move"
  fmt"""

--- File {actionName} report ---
Files processed: {p.processed}
Files succeeded: {p.succeededFiles.len}
"""

proc startMoveAction*(logic: DuplicateFinder,
                      targetDir: string,
                      dirList: seq[string],
                      tickProc: proc(p: FileActionProgress) {.nimcall.}) =
  faLogic = logic
  faKind = fakMove
  faTargetDir = targetDir
  faDirList = dirList
  fileActionResetProgress()
  fileActionResetFlags()
  fileActionJobRun(fileActionWorker, tickProc)
