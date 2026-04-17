# TamtoWon (C) 2026 ppelikan, GNU GPL v2 License
# Duplicate finding logic

import std/[os, tables, algorithm, strformat, strutils]
import types, utils, icon, jobrunner

export types, utils

type
  ScanRequest* = enum srAbort

# Declare the job runner for scanning
declareJobRunner(scan, ProgressData, ScanRequest)

proc newDuplicateFinder*(): DuplicateFinder =
  DuplicateFinder(
    dirList: @[],
    duplicateGroups: @[],
    allFiles: @[],
    ignoreFilesBelow: 0,
    ignoreFilesAbove: high(int64),
    skipPreciseComparison: false,
  )

proc reset(self: DuplicateFinder) =
  self.duplicateGroups = @[]
  self.allFiles = @[]

proc scanDirectory(self: DuplicateFinder, dir: string): seq[ScannedFile] =
  result = @[]

  for kind, path in walkDir(dir):
    if kind == pcDir:
      result.add(self.scanDirectory(path))
    elif kind == pcFile:
      let fileSize = getFileSize(path)
      if fileSize >= self.ignoreFilesBelow and fileSize <= self.ignoreFilesAbove:
        result.add(ScannedFile(path: path, size: fileSize))
        updateProgress(scan, indexedFiles += 1, indexedFileSizes += fileSize)
      updateProgress(scan, totalFiles += 1, totalFileSizes += fileSize, currentFile = path)

      if scanCheckFlag(srAbort):
        return @[]

  updateProgress(scan)

proc insertFileInfo(file: var DupFile) =
  let info = getFileInfo(file.path)
  file.dateCreated = info.creationTime
  file.dateModified = info.lastWriteTime
  file.dateAccessed = info.lastAccessTime

proc findDuplicateSizeFiles(self: DuplicateFinder) =
  var sizeCount = initCountTable[int64]()
  for file in self.allFiles:
    sizeCount.inc(file.size)

  var uniqueSizeFiles = initTable[int64, seq[string]]()
  for file in self.allFiles:
    if sizeCount[file.size] <= 1:
      continue
    if not uniqueSizeFiles.hasKey(file.size):
      uniqueSizeFiles[file.size] = @[]
    uniqueSizeFiles[file.size].add(file.path)

  for size, files in uniqueSizeFiles:
    if files.len <= 1:
      continue
    var dupGroup = DuplicateGroup(size: size)
    for path in files:
      dupGroup.files.add(DupFile(path: path))
      updateProgress(scan, duplicateFiles += 1, duplicateFileSizes += size)

    self.duplicateGroups.add(dupGroup)

    if scanCheckFlag(srAbort):
      return

  updateProgress(scan)

proc filterOutDuplicates(self: DuplicateFinder, hash: proc (file: string, size: int64): string {.gcsafe.}) =
  # Count total candidates so progress fraction stays in [0, 1]
  var total: int64 = 0
  for dupGroup in self.duplicateGroups:
    total += dupGroup.files.len.int64
  updateProgress(scan, totalCandidates = total, processedFiles = 0, processedFileSizes = 0)

  var hashGroups = initTable[string, seq[ScannedFile]]()
  for dupGroup in self.duplicateGroups:
    for file in dupGroup.files:
      let hashValue = hash(file.path, dupGroup.size)
      if hashValue != "":
        if not hashGroups.hasKey(hashValue):
          hashGroups[hashValue] = @[]
        hashGroups[hashValue].add(ScannedFile(path: file.path, size: dupGroup.size))
      updateProgress(scan, processedFiles += 1, processedFileSizes += dupGroup.size, currentFileSize = dupGroup.size, currentFile = file.path)

      if scanCheckFlag(srAbort):
        return

  updateProgress(scan)

  # Reset and rebuild duplicate groups from filtered hashes
  updateProgress(scan, duplicateFiles = 0, duplicateFileSizes = 0)
  self.duplicateGroups = @[]

  for hashValue, files in hashGroups:
    if files.len <= 1:
      continue
    var dupGroup = DuplicateGroup(size: files[0].size)
    for file in files:
      dupGroup.files.add(DupFile(path: file.path))
      updateProgress(scan, duplicateFiles += 1, duplicateFileSizes += file.size)
    self.duplicateGroups.add(dupGroup)

  updateProgress(scan)

proc loadIcons(self: DuplicateFinder) =
  for it, group in self.duplicateGroups:
    self.duplicateGroups[it].icon = getFileIcon(group.files[0].path)
    updateProgress(scan)
    if scanCheckFlag(srAbort):
      return

proc findDuplicates*(self: DuplicateFinder) =
  self.reset()

  updateProgress(scan, stage = eIndexing)
  self.dirList = removeNestedPaths(self.dirList)
  for dir in self.dirList:
    self.allFiles.add(self.scanDirectory(dir))
  if scanCheckFlag(srAbort):
    return

  updateProgress(scan, stage = eRecalculating, indexedFiles = self.allFiles.len.int64)
  self.findDuplicateSizeFiles()
  if scanCheckFlag(srAbort):
    return
  if self.duplicateGroups.len == 0:
    updateProgress(scan, stage = eCompleted)
    return

  updateProgress(scan, stage = eComparingFiles1)
  self.filterOutDuplicates(getFileHashQuick)
  if scanCheckFlag(srAbort):
    return
  if self.duplicateGroups.len == 0:
    updateProgress(scan, stage = eCompleted)
    return

  if not self.skipPreciseComparison:
    updateProgress(scan, stage = eComparingFiles2)
    self.filterOutDuplicates(proc (f: string, s: int64): string = getFileHash(f))
    if scanCheckFlag(srAbort):
      return

  updateProgress(scan, stage = eRecalculating)
  for group in self.duplicateGroups.mitems:
    for file in group.files.mitems:
      insertFileInfo(file)
      updateProgress(scan)
      if scanCheckFlag(srAbort):
        return

  self.duplicateGroups.sort(proc(a, b: DuplicateGroup): int =
    cmp(b.size * b.files.len.int64, a.size * a.files.len.int64)
  )
  updateProgress(scan)
  if scanCheckFlag(srAbort):
    return

  self.loadIcons()
  updateProgress(scan, stage = eCompleted)

proc formatSummary*(logic: DuplicateFinder, p: ProgressData, duration: Duration): string =
  var
    possibleSpaceToFree: int64 = 0
    possibleAmountToRemove: int64 = 0
  for group in logic.duplicateGroups:
    if group.files.len > 1:
      possibleSpaceToFree += (group.files.len.int64 - 1) * group.size
      possibleAmountToRemove += group.files.len.int64 - 1

  let belowEnabled = logic.ignoreFilesBelow > 0
  let aboveEnabled = logic.ignoreFilesAbove < high(int64)
  var sizeFilterStr: string
  if belowEnabled:
    sizeFilterStr &= fmt"{logic.ignoreFilesBelow.formatSize()} < "
  if belowEnabled or aboveEnabled:
    sizeFilterStr &= "file size"
  else:
    sizeFilterStr = "no filtering enabled"
  if aboveEnabled:
    sizeFilterStr &= fmt" < {logic.ignoreFilesAbove.formatSize()}"

  fmt"""Scanning complete, you can browse found duplicates by switching to the `Duplicate files` tab.

Scanned locations:
  {logic.dirList.join("\n  ")}

Files that can be safely removed (leaving only one from each group of duplicates):
  {possibleAmountToRemove} ( {possibleSpaceToFree.formatSize()} )

Duplicate files found:
  {p.duplicateFiles} ( {p.duplicateFileSizes.formatSize()} )

All files eligible for comparison: ( {sizeFilterStr} ):
  {p.indexedFiles} ( {p.indexedFileSizes.formatSize()} )

All files found:
  {p.totalFiles} ( {p.totalFileSizes.formatSize()} )

Time spent on scanning:
  {duration.formatDuration()}
"""
