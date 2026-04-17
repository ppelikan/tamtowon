# TamtoWon (C) 2026 ppelikan, GNU GPL v2 License
# Marking criteria logic for auto-marking duplicates

import std/[times, strutils, os]
import types

export types.CriterionAction, types.DateProperty, types.TextProperty
export types.DateOperator, types.TextOperator, types.MarkingCriterionType, types.MarkingCriterion

proc getFileDate*(file: DupFile, prop: DateProperty): Time =
  case prop
  of dpCreation: return file.dateCreated
  of dpModification: return file.dateModified
  of dpAccess: return file.dateAccessed

proc parseDateInput*(input: string): Time =
  # Try common date formats
  let formats = ["yyyy-MM-dd", "yyyy-MM-dd HH:mm", "yyyy-MM-dd HH:mm:ss", "dd.MM.yyyy", "dd/MM/yyyy"]
  for fmt in formats:
    try:
      return parse(input, fmt).toTime
    except:
      continue
  # Return epoch if parsing fails
  return initTime(0, 0)

proc matchesCriterion*(file: DupFile, group: DuplicateGroup, criterion: MarkingCriterion): bool =
  case criterion.kind
  of sctDate:
    let fileDate = getFileDate(file, criterion.dateProp)
    case criterion.dateOp
    of doOlderThan:
      if criterion.dateValue.len > 0:
        let targetDate = parseDateInput(criterion.dateValue)
        return fileDate < targetDate
      return false
    of doNewerThan:
      if criterion.dateValue.len > 0:
        let targetDate = parseDateInput(criterion.dateValue)
        return fileDate > targetDate
      return false
    of doOldestInGroup:
      var minDate = getFileDate(group.files[0], criterion.dateProp)
      for f in group.files:
        let d = getFileDate(f, criterion.dateProp)
        if d < minDate:
          minDate = d
      return fileDate == minDate
    of doNewestInGroup:
      var maxDate = getFileDate(group.files[0], criterion.dateProp)
      for f in group.files:
        let d = getFileDate(f, criterion.dateProp)
        if d > maxDate:
          maxDate = d
      return fileDate == maxDate
  of sctText:
    let textToCheck = case criterion.textProp
      of tpName: extractFilename(file.path)
      of tpPath: file.path
      of tpExtension: splitFile(file.path).ext.toLowerAscii
    case criterion.textOp
    of toContains:
      return textToCheck.contains(criterion.textValue)
    of toNotContains:
      return not textToCheck.contains(criterion.textValue)
    of toEquals:
      return textToCheck == criterion.textValue
    of toNotEquals:
      return textToCheck != criterion.textValue
    of toStartsWith:
      return textToCheck.startsWith(criterion.textValue)
    of toEndsWith:
      return textToCheck.endsWith(criterion.textValue)

proc applyAutoMarking*(logic: DuplicateFinder, criteria: seq[MarkingCriterion]) =
  # Collect whitelist criteria (unmark matching) separately
  var whitelistCriteria: seq[MarkingCriterion] = @[]
  var markCriteria: seq[MarkingCriterion] = @[]

  for criterion in criteria:
    case criterion.action
    of caUnmarkMatching:
      whitelistCriteria.add(criterion)
    of caMarkMatching, caMarkNonMatching:
      markCriteria.add(criterion)

  # Phase 1: Apply mark criteria per group
  for group in logic.duplicateGroups.mitems:
    for file in group.files.mitems:
      var shouldMark = false
      var hasMarkCriterion = false

      for criterion in markCriteria:
        let matches = matchesCriterion(file, group, criterion)
        let criterionMarks = case criterion.action
          of caMarkMatching: matches
          of caMarkNonMatching: not matches
          of caUnmarkMatching: false  # Not processed here

        if not hasMarkCriterion:
          hasMarkCriterion = true
          shouldMark = criterionMarks
        else:
          # Multiple criteria = AND logic (all must agree to mark)
          shouldMark = shouldMark and criterionMarks

      if hasMarkCriterion:
        file.checked = shouldMark

  # Phase 2: Apply whitelist criteria (unmark matching files)
  for group in logic.duplicateGroups.mitems:
    for file in group.files.mitems:
      for criterion in whitelistCriteria:
        if matchesCriterion(file, group, criterion):
          file.checked = false
          break  # One whitelist match is enough to unmark

proc resetAllMarks*(logic: DuplicateFinder) =
  for group in logic.duplicateGroups.mitems:
    for file in group.files.mitems:
      file.checked = false

export getFileDate, parseDateInput, matchesCriterion, applyAutoMarking, resetAllMarks
