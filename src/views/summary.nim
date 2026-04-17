# TamtoWon (C) 2026 ppelikan, GNU GPL v2 License
# Summary view

import owlkettle

viewable SummaryView:
  summaryText: string
  buffer: TextBuffer

  hooks:
    build:
      state.buffer = newTextBuffer()
      state.buffer.text = state.summaryText

  hooks summaryText:
    property:
      state.buffer.text = state.summaryText

method view(v: SummaryViewState): Widget =
  result = gui:
    Box(orient = OrientY, spacing = 12, margin = 12):
      ScrolledWindow:
        TextView(editable = false, buffer = v.buffer)

export SummaryView
