# TamtoWon (C) 2026 ppelikan, GNU GPL v2 License
# Settings dialog for TamtoWon

import owlkettle, owlkettle/adw
import ../logic/config
import times, std/strformat

const
  Version* = staticExec("git describe --tags --always")

viewable SettingsDialog:
  settings: GlobalSettings
  advancedExpanded: bool = false

method view(dialog: SettingsDialogState): Widget =
  let (minVal, minUnit) = toValueUnit(dialog.settings.minFileSize)
  let (maxVal, maxUnit) = toValueUnit(dialog.settings.maxFileSize)

  result = gui:
    Dialog:
      title = "Settings"
      defaultSize = (500, 550)

      DialogButton {.addButton.}:
        text = "OK"
        style = [ButtonSuggested]
        res = DialogAccept

      DialogButton {.addButton.}:
        text = "Cancel"
        res = DialogCancel

      Box(orient = OrientY, spacing = 0, margin = 6):
        ScrolledWindow {.expand: true.}:

          Box(orient = OrientY, spacing = 12):
            PreferencesGroup:
              title = "Duplicate scanning"

              ActionRow:
                title = "Ignore files below"
                subtitle = "Skip comparing files smaller than this size"
                CheckButton() {.addSuffix.}:
                  state = dialog.settings.minFileSize.bytes > 0
                  proc changed(state: bool) =
                    dialog.settings.minFileSize.bytes = if state: 1 else: 0

              ActionRow:
                title = ""
                sensitive = dialog.settings.minFileSize.bytes > 0
                Box(orient = OrientX, spacing = 6) {.addSuffix.}:
                  SpinButton:
                    value = max(1.0, minVal)
                    min = 1.0
                    max = 999999999.0
                    stepIncrement = 1.0
                    digits = 0
                    proc valueChanged(value: float) =
                      let (_, u) = toValueUnit(dialog.settings.minFileSize)
                      dialog.settings.minFileSize.bytes = toBytes(value, u)
                  DropDown:
                    items = @["B", "KB", "MB", "GB"]
                    selected = minUnit.ord
                    proc select(index: int) =
                      let (v, _) = toValueUnit(dialog.settings.minFileSize)
                      dialog.settings.minFileSize.bytes = toBytes(v, SizeUnit(index))

              ActionRow:
                title = "Ignore files above"
                subtitle = "Skip comparing files larger than this size"
                CheckButton() {.addSuffix.}:
                  state = dialog.settings.maxFileSize.bytes > 0
                  proc changed(state: bool) =
                    dialog.settings.maxFileSize.bytes = if state: 1 else: 0

              ActionRow:
                title = ""
                sensitive = dialog.settings.maxFileSize.bytes > 0
                Box(orient = OrientX, spacing = 6) {.addSuffix.}:
                  SpinButton:
                    value = max(1.0, maxVal)
                    min = 1.0
                    max = 999999999.0
                    stepIncrement = 1.0
                    digits = 0
                    proc valueChanged(value: float) =
                      let (_, u) = toValueUnit(dialog.settings.maxFileSize)
                      dialog.settings.maxFileSize.bytes = toBytes(value, u)
                  DropDown:
                    items = @["B", "KB", "MB", "GB"]
                    selected = maxUnit.ord
                    proc select(index: int) =
                      let (v, _) = toValueUnit(dialog.settings.maxFileSize)
                      dialog.settings.maxFileSize.bytes = toBytes(v, SizeUnit(index))

            PreferencesGroup:
              title = "Preview"

              ActionRow:
                title = "Show previews"
                subtitle = "Load image and video previews in file list"
                CheckButton() {.addSuffix.}:
                  state = dialog.settings.previewEnabled
                  proc changed(state: bool) =
                    dialog.settings.previewEnabled = state

              ActionRow:
                title = "Autoplay"
                subtitle = "Automatically start playing sound and video previews"
                sensitive = dialog.settings.previewEnabled
                CheckButton() {.addSuffix.}:
                  state = dialog.settings.videoAutoplay
                  proc changed(state: bool) =
                    dialog.settings.videoAutoplay = state

              ActionRow:
                title = "Loop"
                subtitle = "Loop sound and video previews automatically"
                sensitive = dialog.settings.previewEnabled
                CheckButton() {.addSuffix.}:
                  state = dialog.settings.videoLoop
                  proc changed(state: bool) =
                    dialog.settings.videoLoop = state

            ExpanderRow:
              title = "Advanced"
              expanded = dialog.advancedExpanded
              enableExpansion = true
              proc expand(hasExpanded: bool) =
                dialog.advancedExpanded = hasExpanded

              ActionRow {.addRow.}:
                title = "Skip precise comparison"
                subtitle = "Danger! Might falsely classify unique files as duplicates"
                CheckButton() {.addSuffix.}:
                  state = dialog.settings.skipPreciseComparison
                  proc changed(state: bool) =
                    dialog.settings.skipPreciseComparison = state

            Button {.expand: false}:
              text = "About"
              proc clicked() =
                discard dialog.app.open: gui:
                  AboutWindow:
                    applicationName = AppNameNoTag
                    developerName = "Duplicate file finder for Linux." # yes i know, but it looks better this way
                    version = Version
                    applicationIcon = "edit-find-symbolic"
                    website = "https://github.com/ppelikan"
                    copyright = &"Copyright © 2025-{$now().year} Paweł Pelikan (ppelikan)"
                    licenseType = LicenseGPL_2_0
                    acknowledgements = @{
                      "Special thanks to": @[
                        "Can Lehmann - The Owlkettle Project https://github.com/can-lehmann/owlkettle",
                        "The Nim programming language https://nim-lang.org",
                      ]
                      }

export SettingsDialog, SettingsDialogState