# TamtoWon (C) 2026 ppelikan, GNU GPL v2 License
# Core type definitions for TamtoWon

import std/[times, monotimes]

type
  ScanStage* = enum
    eUninitialized
    eIndexing
    eRecalculating
    eComparingFiles1
    eComparingFiles2
    eCompleted

  CriterionAction* = enum
    caMarkMatching = "Mark matching"
    caMarkNonMatching = "Mark non-matching"
    caUnmarkMatching = "Unmark matching (whitelist)"

  DateProperty* = enum
    dpCreation = "Creation date"
    dpModification = "Modification date"
    dpAccess = "Last access date"

  TextProperty* = enum
    tpName = "File name"
    tpPath = "Full path"
    tpExtension = "Extension"

  DateOperator* = enum
    doOlderThan = "is older than"
    doNewerThan = "is newer than"
    doOldestInGroup = "is oldest in group"
    doNewestInGroup = "is newest in group"

  TextOperator* = enum
    toContains = "contains"
    toNotContains = "doesn't contain"
    toEquals = "is equal to"
    toNotEquals = "is not equal to"
    toStartsWith = "starts with"
    toEndsWith = "ends with"

  MarkingCriterionType* = enum
    sctDate = "Date criterion"
    sctText = "Text criterion"

  MarkingCriterion* = object
    action*: CriterionAction
    case kind*: MarkingCriterionType
    of sctDate:
      dateProp*: DateProperty
      dateOp*: DateOperator
      dateValue*: string
    of sctText:
      textProp*: TextProperty
      textOp*: TextOperator
      textValue*: string

  ScannedFile* = object
    path*: string
    size*: int64

  DupFile* = object
    path*: string
    dateCreated*: Time
    dateModified*: Time
    dateAccessed*: Time
    checked*: bool = false

  DuplicateGroup* = object
    files*: seq[DupFile]
    size*: int64
    icon*: string

  ProgressData* = object
    stage*: ScanStage
    indexedFiles*: int64
    indexedFileSizes*: int64
    totalFiles*: int64
    totalFileSizes*: int64
    totalCandidates*: int64     ## total files to hash at the start of each comparison stage
    duplicateFiles*: int64
    duplicateFileSizes*: int64
    processedFiles*: int64
    processedFileSizes*: int64
    currentFileSize*: int64
    currentFile*: string
    lastPublishTime*: MonoTime

  DuplicateFinder* = ref object
    dirList*: seq[string]
    duplicateGroups*: seq[DuplicateGroup]
    allFiles*: seq[ScannedFile]
    ignoreFilesBelow*: int64
    ignoreFilesAbove*: int64
    skipPreciseComparison*: bool
    dialogCriteria*: seq[MarkingCriterion]
