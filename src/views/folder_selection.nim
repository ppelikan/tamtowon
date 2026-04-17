# TamtoWon (C) 2026 ppelikan, GNU GPL v2 License
# Folder selection view

import owlkettle
import ../logic/duplicate_finder

viewable FolderSelection:
  logic: DuplicateFinder
  recentPath: string
  proc onStart()

method view(v: FolderSelectionState): Widget =
  result = gui:
    Box(orient = OrientY, spacing = 12, margin = 12):
      Label(text = "Select folders to scan for duplicates", xAlign = 0.5) {.expand: false.}
      ScrolledWindow(margin = 12) {.expand: true.}:
        Box(orient = OrientY, spacing = 6):
          for it, path in v.logic.dirList:
            Box(orient = OrientX, spacing = 6) {.expand: false.}:
              Entry(text = v.logic.dirList[it]):
                proc changed(txt: string) =
                  v.logic.dirList[it] = txt
              Button(icon = "folder-open-symbolic", style = [ButtonFlat], tooltip = "Browse for folder") {.expand: false.}:
                proc clicked() =
                  let (res, state) = v.app.open: gui:
                    FileChooserDialog(title = "Select folder", action = FileChooserSelectFolder, selectMultiple = false, initialPath = v.logic.dirList[it]):
                      DialogButton(text = "Cancel", res = DialogCancel) {.addButton.}
                      DialogButton(text = "Open", res = DialogAccept, style = [ButtonSuggested]) {.addButton.}
                  if res.kind == DialogAccept:
                    let filenames = FileChooserDialogState(state).filenames
                    if filenames.len > 0:
                      v.logic.dirList[it] = filenames[0]
              Button(icon = "user-trash-symbolic", style = [ButtonFlat, ButtonDestructive], tooltip = "Remove this folder from the list") {.expand: false.}:
                proc clicked() =
                  v.logic.dirList.delete(it)
          Button(icon = "list-add-symbolic", tooltip = "Add new folders to scan") {.expand: false.}:
            if v.logic.dirList.len == 0:
              style = [ButtonSuggested]
            else:
              style = [ButtonFlat]
            proc clicked() =
              let (res, state) = v.app.open: gui:
                FileChooserDialog(title = "Select folders", action = FileChooserSelectFolder, selectMultiple = true, initialPath = v.recentPath):
                  DialogButton(text = "Cancel", res = DialogCancel) {.addButton.}
                  DialogButton(text = "Add", res = DialogAccept, style = [ButtonSuggested]) {.addButton.}
              if res.kind == DialogAccept:
                let filenames = FileChooserDialogState(state).filenames
                for f in filenames:
                  if f != "" and f notin v.logic.dirList:
                    v.logic.dirList.add(f)

      Button(text = "Start scanning", style = [ButtonSuggested], tooltip = "Begin scanning selected folders for duplicates") {.expand: false.}:
        sensitive = v.logic.dirList.len > 0
        proc clicked() =
          if not v.onStart.isNil:
            v.onStart.callback()

export FolderSelection
