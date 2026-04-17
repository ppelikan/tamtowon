# TamtoWon (C) 2026 ppelikan, GNU GPL v2 License
# Main application view

import owlkettle
import ../logic/[duplicate_finder, config]
import folder_selection, scan_progress, summary, duplicate_file_list, settings_dialog,
       action_progress

type
  AppView* = enum
    vFolderSelection
    vSummary
    vDuplicateList

viewable TamtoWonApp:
  logic: DuplicateFinder
  config: AppConfig
  summaryText: string
  currentView: AppView
  isClosing: bool

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

proc applySettings(v: TamtoWonAppState) =
  v.logic.ignoreFilesBelow = toBytes(v.config.globalSettings.minFileSize)
  v.logic.ignoreFilesAbove = toBytes(v.config.globalSettings.maxFileSize, disabledAsMax = true)
  v.logic.skipPreciseComparison = v.config.globalSettings.skipPreciseComparison

proc handleStart(v: TamtoWonAppState) =
  prepareScan(v.logic)
  let (res, state) = v.app.open: gui:
    ScanProgress(logic = v.logic)
  if res.kind == DialogAccept:
    v.summaryText = state.ScanProgressState().summaryText
    v.currentView = vSummary
  else:
    v.currentView = vFolderSelection

proc handleRestart(v: TamtoWonAppState) =
  abortAndClearScan()

  let (res, _) = v.app.open: gui:
    MessageDialog:
      title = AppName
      message = "Do you want to abandon all progress?"
      DialogButton {.addButton.}:
        text = "Yes"
        res = DialogAccept
      DialogButton {.addButton.}:
        text = "No"
        style = [ButtonSuggested]
        res = DialogCancel
  if res.kind == DialogAccept:
    let backup = v.logic.dirList
    v.logic = newDuplicateFinder()
    v.logic.dirList = backup
    applySettings(v)
    v.currentView = vFolderSelection
    v.summaryText = ""
  # else: user said No - stay on current view

# ---------------------------------------------------------------------------
# Main view
# ---------------------------------------------------------------------------

method view(app: TamtoWonAppState): Widget =
  if app.isClosing:
    return gui:
      Box(orient = OrientY)

  proc openSettings() =
    let (res, state) = app.app.open: gui:
      SettingsDialog(settings = app.config.globalSettings)
    if res.kind == DialogAccept:
      app.config.globalSettings = SettingsDialogState(state).settings
      applySettings(app)

  result = gui:
    Window(title = AppName, defaultSize = (1100, 700), iconName = "edit-find-symbolic"):
      Box(orient = OrientY):
        Box(orient = OrientX, spacing = 6) {.expand: false.}:
          margin = 12
          ToggleButton(text = "Start") {.expand: false.}:
            tooltip = "Go to start page"
            state = app.currentView == vFolderSelection
            proc changed(newstate: bool) =
              if newstate and app.currentView != vFolderSelection:
                handleRestart(app)

          ToggleButton(text = "Summary") {.expand: false.}:
            tooltip = "View scan summary"
            state = app.currentView == vSummary
            sensitive = app.summaryText.len > 0
            proc changed(newstate: bool) =
              if newstate: app.currentView = vSummary

          ToggleButton(text = "Duplicate files") {.expand: false.}:
            tooltip = "View list of duplicate files"
            state = app.currentView == vDuplicateList
            sensitive = app.currentView != vFolderSelection
            proc changed(newState: bool) =
              if newState: app.currentView = vDuplicateList

          Label {.expand: true.}

          case app.currentView
          of vFolderSelection:
            discard
          of vDuplicateList:
            FileListButtons() {.expand: false.}:
              logic = app.logic
              proc onActionCompleted(fp: FileActionProgress) =
                removeMarkedFromGroups(app.logic, fp.succeededFiles)
                applyMoveUpdates(app.logic, fp.updatedFiles)
                app.summaryText = app.summaryText & formatActionReport(fp)
            Separator() {.expand: false.}
          of vSummary:
            discard
          Button {.expand: false.}:
            icon = "preferences-system-symbolic"
            tooltip = "Settings"
            proc clicked() = openSettings()

        Separator() {.expand: false.}

        case app.currentView
        of vFolderSelection:
          FolderSelection:
            logic = app.logic
            recentPath = app.config.recentPath
            proc onStart() =
              handleStart(app)
        of vSummary:
          SummaryView:
            summaryText = app.summaryText
        of vDuplicateList:
          FileList:
            logic = app.logic
            previewEnabled = app.config.globalSettings.previewEnabled
            videoAutoplay = app.config.globalSettings.videoAutoplay
            videoLoop = app.config.globalSettings.videoLoop

      proc close() =
        app.isClosing = true
        duplicate_file_list.joinPreviewThread()
        abortAndClearScan()
        if fileActionJobRunning():
          fileActionSetFlag(farAbort)
          fileActionJobJoin()
        fileActionProgressRef = nil
        app.config.dirList = app.logic.dirList
        saveConfig(app.config)

export TamtoWonApp, AppView
