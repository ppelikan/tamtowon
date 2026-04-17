# TamtoWon (C) 2026 ppelikan, GNU GPL v2 License
# Marking criteria dialog UI for auto-marking duplicates

import std/times
import owlkettle
import ../logic/marking_criteria

export marking_criteria

viewable MarkingDialog:
  criteria: seq[MarkingCriterion] = @[]

proc makeCriterionWidget(dialog: MarkingDialogState, index: int): Widget =
  let criterion = dialog.criteria[index]
  result = gui:
    Box(orient = OrientX, spacing = 6, margin = 4):
      # Action dropdown - first and most important
      DropDown {.expand: false.}:
        items = @["Mark matching", "Mark non-matching", "Unmark matching (whitelist)"]
        selected = criterion.action.ord
        proc select(sel: int) =
          dialog.criteria[index].action = CriterionAction(sel)

      case criterion.kind
      of sctDate:
        DropDown {.expand: false.}:
          items = @["Creation date", "Modification date", "Last access date"]
          selected = criterion.dateProp.ord
          proc select(sel: int) =
            dialog.criteria[index].dateProp = DateProperty(sel)

        DropDown {.expand: false.}:
          items = @["is older than", "is newer than", "is oldest in group", "is newest in group"]
          selected = criterion.dateOp.ord
          proc select(sel: int) =
            dialog.criteria[index].dateOp = DateOperator(sel)

        if criterion.dateOp in {doOlderThan, doNewerThan}:
          Box(orient = OrientX, spacing = 4) {.expand: true.}:
            Entry(text = criterion.dateValue, placeholder = "yyyy-MM-dd") {.expand: true.}:
              proc changed(text: string) =
                dialog.criteria[index].dateValue = text

            MenuButton {.expand: false.}:
              icon = "x-office-calendar-symbolic"
              tooltip = "Select date from calendar"
              Popover:
                Calendar:
                  date = parseDateInput(criterion.dateValue).inZone(local())
                  proc select(date: DateTime) =
                    dialog.criteria[index].dateValue = date.inZone(local()).format("yyyy-MM-dd")
                    discard dialog.redraw()
        else:
          Label(text = "") {.expand: true.} # filler to equally align the trash button

      of sctText:
        DropDown {.expand: false.}:
          items = @["File name", "Full path", "Extension"]
          selected = criterion.textProp.ord
          proc select(sel: int) =
            dialog.criteria[index].textProp = TextProperty(sel)

        DropDown {.expand: false.}:
          items = @["contains", "doesn't contain", "is equal to", "is not equal to", "starts with", "ends with"]
          selected = criterion.textOp.ord
          proc select(sel: int) =
            dialog.criteria[index].textOp = TextOperator(sel)

        Entry(text = criterion.textValue, placeholder = "text to match") {.expand: true.}:
          proc changed(text: string) =
            dialog.criteria[index].textValue = text

      Button(icon = "user-trash-symbolic", style = [ButtonFlat, ButtonDestructive], tooltip = "Remove this criterion") {.expand: false.}:
        proc clicked() =
          dialog.criteria.delete(index)
          discard dialog.redraw()

method view(dialog: MarkingDialogState): Widget =
  result = gui:
    Dialog:
      title = "Auto-Mark Duplicates"
      defaultSize = (800, 400)

      DialogButton {.addButton.}:
        text = "Mark all that fit"
        style = [ButtonSuggested]
        res = DialogAccept

      DialogButton {.addButton.}:
        text = "Cancel"
        res = DialogCancel

      Box(orient = OrientY, spacing = 12, margin = 12):
        # Criteria list
        ScrolledWindow(margin = 6) {.expand: true.}:
          Box(orient = OrientY, spacing = 6):
            Label(text = "Click 'Add Criterion' to create marking rules.", xAlign = 0.5) {.expand: false, vAlign: AlignCenter.}
            for it in 0..<dialog.criteria.len:
              insert(makeCriterionWidget(dialog, it)) {.expand: false.}
              if it < dialog.criteria.len-1:
                Label(text = "and") {.expand: false.}

            # Add buttons
            Box(orient = OrientX, spacing = 6) {.expand: false, hAlign: AlignCenter.}:
              Button(text = "Add Date Criterion", icon = "appointment-new-symbolic", tooltip = "Add a date-based marking criterion") {.expand: false}:
                proc clicked() =
                  dialog.criteria.add(MarkingCriterion(
                    action: caMarkMatching,
                    kind: sctDate,
                    dateProp: dpCreation,
                    dateOp: doOldestInGroup,
                    dateValue: now().format("yyyy-MM-dd")
                  ))
                  discard dialog.redraw()
                if dialog.criteria.len == 0:
                  style = [ButtonSuggested]
                else:
                  style = [ButtonFlat]

              Button(text = "Add Text Criterion", icon = "insert-text-symbolic", tooltip = "Add a text-based marking criterion") {.expand: false}:
                proc clicked() =
                  dialog.criteria.add(MarkingCriterion(
                    action: caMarkMatching,
                    kind: sctText,
                    textProp: tpName,
                    textOp: toContains,
                    textValue: ""
                  ))
                  discard dialog.redraw()
                if dialog.criteria.len == 0:
                  style = [ButtonSuggested]
                else:
                  style = [ButtonFlat]

export MarkingDialog, MarkingDialogState
