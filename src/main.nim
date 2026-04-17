# TamtoWon (C) 2026 ppelikan, GNU GPL v2 License
# TamtoWon - Duplicate File Finder

import owlkettle, owlkettle/adw
import views/app
import logic/[duplicate_finder, config]

proc main() =
  let cfg = loadConfig()

  var logic = newDuplicateFinder()
  logic.dirList = cfg.dirList
  logic.ignoreFilesBelow = toBytes(cfg.globalSettings.minFileSize)
  logic.ignoreFilesAbove = toBytes(cfg.globalSettings.maxFileSize, disabledAsMax = true)
  logic.skipPreciseComparison = cfg.globalSettings.skipPreciseComparison

  adw.brew(gui(TamtoWonApp(
    logic = logic,
    config = cfg,
    currentView = vFolderSelection
  )))

when isMainModule:
  main()
