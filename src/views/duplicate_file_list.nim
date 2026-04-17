# TamtoWon (C) 2026 ppelikan, GNU GPL v2 License
# File list view for duplicate groups

import os, times, sets, strformat, strutils, sequtils
import owlkettle
import std/asyncfutures
import std/osproc
import ../logic/[duplicate_finder, types, icon, file_actions]
import marking_dialog, action_progress

export file_actions

viewable FileList:
  logic: DuplicateFinder
  groupSelected: HashSet[int]
  groupSelectedInt: int = 0
  fileSelected: int = 0
  pixbuf: Pixbuf
  loading: bool
  mediaStream: MediaStream
  mediaVolume: float = 0.5
  mediaTimeout: int
  previewEnabled: bool = true
  videoAutoplay: bool = false
  videoLoop: bool = false

viewable FileListButtons:
  logic: DuplicateFinder
  proc onActionCompleted(fp: FileActionProgress)

var previewThread: Thread[FileListState]

proc joinPreviewThread*() =
  if previewThread.running():
    joinThread(previewThread)

proc previewThreadProc(v: FileListState) {.thread.} =
  while v.mediaTimeout > 0:
    sleep(200)
    v.mediaTimeout -= 1
    if not v.mediaStream.isNil:
      if v.mediaStream.isSeekable or v.mediaStream.hasAudio or v.mediaStream.hasVideo:
        v.loading = false
        v.redrawFromThread()
        return
    if not v.pixbuf.isNil:
      return
  v.loading = false
  v.mediaStream = nil
  v.redrawFromThread()

proc loadMedia(v: FileListState, fileName: string) =
  try:
    v.mediaStream = newMediaStream(fileName)
    v.mediaStream.volume = v.mediaVolume
  except IoError:
    v.mediaStream = nil

proc loadImage(v: FileListState, fileName: string) =
  let future = loadPixbufAsync(fileName)
  proc callback(pixbuf: Future[Pixbuf]) =
    try:
      v.pixbuf = pixbuf.read()
    except IoError:
      v.pixbuf = nil
    if v.pixbuf.isNil:
      loadMedia(v, fileName)
    else:
      v.loading = false
      v.mediaStream = nil
    discard v.redraw()
  future.addCallback(callback)

proc loadAnyPreview(v: FileListState, fileName: string) =
  if not v.previewEnabled:
    return
  if not v.mediaStream.isNil:
    v.mediaVolume = v.mediaStream.volume
    v.mediaStream.playing = false
  v.loading = true
  v.pixbuf = nil
  v.mediaStream = nil
  v.mediaTimeout = 15
  if not previewThread.running:
    createThread(previewThread, previewThreadProc, v)
  v.loadImage(fileName)

proc buildGroupPaths(group: DuplicateGroup, markedOnly: bool): string =
  group.files.filterIt(not markedOnly or it.checked).mapIt(it.path).join("\n")

proc openPath(path: string) =
  discard startProcess("xdg-open", args = [path], options = {poUsePath})

proc confirmDeleteGroup(v: FileListState, groupIdx: int) =
  let group = v.logic.duplicateGroups[groupIdx]
  let marked = group.files.filterIt(it.checked)
  if marked.len == 0:
    discard v.app.open: gui:
      MessageDialog:
        title = "No files marked"
        message = "No files are marked in this group."
        DialogButton {.addButton.}: text = "OK"; res = DialogAccept
    return
  if marked.len == group.files.len:
    let (res, _) = v.app.open: gui:
      MessageDialog:
        title = "Warning: All files marked"
        message = "You are about to apply this action to every file in this group, including the original file. This means the original file will be treated the same as duplicate and all will be lost. Do you want to continue?"
        DialogButton {.addButton.}: text = "Delete"; style = [ButtonDestructive]; res = DialogAccept
        DialogButton {.addButton.}: text = "Cancel"; style = [ButtonSuggested]; res = DialogCancel
    if res.kind != DialogAccept: return
  else:
    let (res, _) = v.app.open: gui:
      MessageDialog:
        title = "Confirm deletion"
        message = "Delete " & $marked.len & " marked file(s) in this group?"
        DialogButton {.addButton.}: text = "Delete"; style = [ButtonDestructive]; res = DialogAccept
        DialogButton {.addButton.}: text = "Cancel"; style = [ButtonSuggested]; res = DialogCancel
    if res.kind != DialogAccept: return
  var log = ""
  var succeeded: seq[string] = @[]
  for file in marked:
    discard deleteFileWithLogging(file.path, log, succeeded)
  removeMarkedFromGroups(v.logic, succeeded)
  if v.groupSelectedInt >= v.logic.duplicateGroups.len:
    v.groupSelectedInt = 0
    v.groupSelected.clear()
  discard v.redraw()

proc getStatusIcon(group: DuplicateGroup): string =
  let totalFiles = group.files.len
  var checkedCount = 0
  for file in group.files:
    if file.checked:
      checkedCount += 1
  if checkedCount == 0:
    result = "edit-copy-symbolic"  # No files marked - needs editing
  elif checkedCount == totalFiles:
    result = "dialog-warning-symbolic"  # All files marked - warning
  elif checkedCount == totalFiles - 1:
    result = "emblem-ok-symbolic"  # All but one marked - ok
  else:
    result = "dialog-information-symbolic"  # Some marked - info

proc makeDuplicateGroupWidget(v: FileListState, group: DuplicateGroup, index: int): Widget =
  result = gui:
    ContextMenu:
      Box(orient = OrientX, spacing = 2, margin = 4):
        Label(text = fmt"{index+1:<4} ", xAlign=0.0) {.expand: false, hAlign: AlignStart, vAlign: AlignCenter.}
        Icon {.hAlign: AlignCenter,vAlign: AlignCenter, expand: false.}:
          name = group.icon
          pixelSize = 64
        Box(orient = OrientY, spacing = 6, margin = 8) {.expand: false.}:
          Label(text = $group.files.len & "x", xAlign=0.0) {.expand: false, hAlign: AlignStart.}
          Label(text = $formatSize(group.size, includeSpace=true), xAlign=0.0) {.expand: false, hAlign: AlignStart.}
        Label {.expand: true.}
        Icon {.hAlign: AlignCenter, vAlign: AlignCenter, expand: false.}:
          name = getStatusIcon(group)
          pixelSize = 24
      PopoverMenu {.addMenu.}:
        hasArrow = false
        Box(orient = OrientY):
          ModelButton:
            text = "Copy marked duplicate paths in this group"
            proc clicked() =
              v.app.writeClipboard(buildGroupPaths(group, markedOnly = true))
          ModelButton:
            text = "Copy all duplicate paths in this group"
            proc clicked() =
              v.app.writeClipboard(buildGroupPaths(group, markedOnly = false))
          Separator()
          ModelButton:
            text = "Delete marked duplicates in this group..."
            proc clicked() =
              v.confirmDeleteGroup(index)

proc makeFileEntryWidget(v: FileListState, file: DupFile, index: int): Widget =
  result = gui:
    ContextMenu:
      Box(orient = OrientX, spacing = 12, margin = 6):
        CheckButton {.expand: false.}:
          state = file.checked
          proc changed(checked: bool) =
            v.logic.duplicateGroups[v.groupSelectedInt].files[index].checked = checked
            discard v.redraw()
        Box(orient = OrientY, spacing = 6, margin = 2) {.expand: true.}:
          Label(text = $file.path, xAlign=0.0, wrap=true) {.expand: true.}
          Box(orient = OrientX, spacing = 12, margin = 2):
            Label(text = "Created: " & file.dateCreated.format("yyyy-MM-dd HH:mm:ss"), xAlign=0.0) {.expand: false.}
            Label(text = "Modified: " & file.dateModified.format("yyyy-MM-dd HH:mm:ss"), xAlign=0.0) {.expand: false.}
      PopoverMenu {.addMenu.}:
        hasArrow = false
        Box(orient = OrientY):
          ModelButton:
            text = "Add this file to whitelist"
            proc clicked() =
              let criterion = MarkingCriterion(
                action: caUnmarkMatching,
                kind: sctText,
                textProp: tpPath,
                textOp: toEquals,
                textValue: file.path
              )
              v.logic.dialogCriteria.add(criterion)
          ModelButton:
            text = "Add this directory to whitelist"
            proc clicked() =
              let criterion = MarkingCriterion(
                action: caUnmarkMatching,
                kind: sctText,
                textProp: tpPath,
                textOp: toStartsWith,
                textValue: file.path.parentDir() & "/"
              )
              v.logic.dialogCriteria.add(criterion)
          Separator()
          ModelButton:
            text = "Copy file path"
            proc clicked() =
              v.app.writeClipboard(file.path)
          ModelButton:
            text = "Open file"
            proc clicked() =
              openPath(file.path)
          ModelButton:
            text = "Open location"
            proc clicked() =
              openPath(file.path.parentDir())


proc openMarkingDialog(v: FileListButtonsState): auto =
  return v.app.open: gui:
    MarkingDialog(
      criteria = v.logic.dialogCriteria
    )

# ---------------------------------------------------------------------------
# Dialog helpers
# ---------------------------------------------------------------------------

proc showNoFilesMarkedDialog(f: FileListButtonsState) =
  discard f.app.open: gui:
    MessageDialog:
      title = "No files marked"
      message = "No files are marked. Please mark files first."
      DialogButton {.addButton.}:
        text = "OK"
        res = DialogAccept

proc showConfirmDialog(f: FileListButtonsState, title, message: string, destructive: bool = false): bool =
  let (res, _) = f.app.open: gui:
    MessageDialog:
      title = title
      message = message
      if destructive:
        DialogButton {.addButton.}:
          text = "Continue"
          style = [ButtonDestructive]
          res = DialogAccept
      else:
        DialogButton {.addButton.}:
          text = "OK"
          res = DialogAccept
      DialogButton {.addButton.}:
        text = "Cancel"
        style = [ButtonSuggested]
        res = DialogCancel
  result = res.kind == DialogAccept

# ---------------------------------------------------------------------------
# Helpers for action menu handlers
# ---------------------------------------------------------------------------

proc markedCount(logic: DuplicateFinder): int =
  result = getMarkedFiles(logic).len

proc buildMarkedFileList(logic: DuplicateFinder): string =
  result = getMarkedFiles(logic).join("\n")

proc confirmAllFilesMarked(f: FileListButtonsState): bool =
  if not hasGroupWithAllFilesMarked(f.logic):
    return true
  result = showConfirmDialog(f, "Warning: All files marked", "There are groups with ALL files marked! You are about to apply this action to every file in these groups, including the original files. This means the original file will be treated the same as duplicate and all might be lost. Do you want to continue?", destructive = true)

# ---------------------------------------------------------------------------
# FileListButtons view
# ---------------------------------------------------------------------------

method view(f: FileListButtonsState): Widget =
  result = gui:
    Box(orient = OrientX, spacing = 6):
      Button(text = "Auto-Mark...", icon = "edit-select-all-symbolic", tooltip = "Auto-mark files based on criteria") {.expand: false.}:
        proc clicked() =
          let (res, state) = openMarkingDialog(f)
          f.logic.dialogCriteria = MarkingDialogState(state).criteria
          if res.kind == DialogAccept:
            applyAutoMarking(f.logic, f.logic.dialogCriteria)
            discard f.redraw()

      Button(text = "Reset Marks", icon = "edit-clear-all-symbolic", tooltip = "Clear all file marks") {.expand: false.}:
        proc clicked() =
          resetAllMarks(f.logic)
          discard f.redraw()

      MenuButton(icon = "edit-find-replace-symbolic") {.expand: false.}:
        tooltip = "Actions on marked files in all groups"

        PopoverMenu:
          Box {.name: "main".}:
            orient = OrientY
            margin = 4
            spacing = 3

            ModelButton:
              text = "Copy marked file list to clipboard"
              proc clicked() =
                if f.logic.markedCount() == 0:
                  showNoFilesMarkedDialog(f); return
                if not confirmAllFilesMarked(f): return
                f.app.writeClipboard(buildMarkedFileList(f.logic))

            ModelButton:
              text = "Save marked file list to text file..."
              proc clicked() =
                if f.logic.markedCount() == 0:
                  showNoFilesMarkedDialog(f); return
                if not confirmAllFilesMarked(f): return
                let (res, state) = f.app.open: gui:
                  FileChooserDialog:
                    title = "Save file list"
                    action = FileChooserSave
                    DialogButton {.addButton.}: text = "Cancel"; res = DialogCancel
                    DialogButton {.addButton.}: text = "Save"; style = [ButtonSuggested]; res = DialogAccept
                if res.kind == DialogAccept:
                  let paths = FileChooserDialogState(state).filenames
                  if paths.len > 0:
                    try:
                      writeFile(paths[0], buildMarkedFileList(f.logic))
                    except IOError as e:
                      discard showConfirmDialog(f, "Error", "Failed to save file: " & e.msg)

            Separator()

            ModelButton:
              text = "Move marked files to directory..."
              proc clicked() =
                if f.logic.markedCount() == 0:
                  showNoFilesMarkedDialog(f); return
                if not confirmAllFilesMarked(f): return
                let (res, state) = f.app.open: gui:
                  FileChooserDialog:
                    title = "Choose target directory"
                    action = FileChooserSelectFolder
                    DialogButton {.addButton.}: text = "Cancel"; res = DialogCancel
                    DialogButton {.addButton.}: text = "Select"; style = [ButtonSuggested]; res = DialogAccept
                if res.kind != DialogAccept: return
                let paths = FileChooserDialogState(state).filenames
                if paths.len == 0: return
                startMoveAction(f.logic, paths[0], f.logic.dirList, onFileActionTick)
                let (actionRes, actionState) = f.app.open: gui: FileActionProgressDialog()
                if not f.onActionCompleted.isNil:
                  f.onActionCompleted.callback(
                    if actionRes.kind == DialogAccept: FileActionProgressDialogState(actionState).progress
                    else: FileActionProgress(done: true))

            ModelButton:
              text = "Delete marked files..."
              proc clicked() =
                if f.logic.markedCount() == 0:
                  showNoFilesMarkedDialog(f); return
                if not confirmAllFilesMarked(f): return
                if not showConfirmDialog(f, "Confirm deletion",
                    "Do you really want to delete the marked duplicate files in all groups?",
                    destructive = true): return
                startDeleteAction(f.logic, onFileActionTick)
                let (res, state) = f.app.open: gui: FileActionProgressDialog()
                if not f.onActionCompleted.isNil:
                  f.onActionCompleted.callback(
                    if res.kind == DialogAccept: FileActionProgressDialogState(state).progress
                    else: FileActionProgress(done: true))

method view(f: FileListState): Widget =
  if f.logic.duplicateGroups.len == 0:
    return gui:
      Box(orient = OrientY):
        Label(text = "No duplicates found", xAlign = 0.5, yAlign = 0.5) {.expand: true, vAlign: AlignCenter.}

  # reset selection if index out of bounds after groups modified
  if f.groupSelectedInt >= f.logic.duplicateGroups.len:
    f.groupSelectedInt = 0
    f.groupSelected.clear()

  result = gui:
    Box(orient = OrientY):
      Paned:
        initialPosition = 250
        Box(orient = OrientY):
          Label(text="Groups of duplicates") {.expand: false.}
          ScrolledWindow(margin = 1):
            ListBox:
              selectionMode = SelectionSingle
              proc select(group: HashSet[int]) =
                f.groupSelected = group
                for gr in group:
                  f.groupSelectedInt = gr
                loadAnyPreview(f, f.logic.duplicateGroups[f.groupSelectedInt].files[0].path)
              for it, g in f.logic.duplicateGroups:
                insert(makeDuplicateGroupWidget(f, g, it))

        Paned(orient = OrientY, initialPosition = 300):
          Box(orient = OrientY):
            Label(text="Mark duplicate files to delete") {.expand: false.}
            ScrolledWindow(margin = 1):
              ListBox:
                selectionMode = SelectionSingle
                style = [ListBoxNavigationSidebar]
                for it, fi in f.logic.duplicateGroups[f.groupSelectedInt].files:
                  insert(makeFileEntryWidget(f, fi, it))
          Box(orient = OrientY):
            if f.previewEnabled:
              if f.pixbuf.isNil:
                if f.loading:
                  Spinner(spinning=true) {.expand: true, vAlign: AlignCenter.}
                else:
                  if not f.mediaStream.isNil():
                    Video {.expand: true, vAlign: AlignCenter.}:
                      mediaStream = f.mediaStream
                      autoplay = f.videoAutoplay
                      loop = f.videoLoop
                      sensitive = true
                      sizeRequest = (200, 200)
                  else:
                    Label(text = "No preview", xAlign=0.5, yAlign=0.5) {.expand: true, vAlign: AlignCenter.}
              else:
                Picture {.expand: true, vAlign: AlignCenter.}:
                  pixbuf = f.pixbuf
                  contentFit = ContentContain
                  sensitive = true
                  sizeRequest = (200, 200)

export FileList, FileListButtons
