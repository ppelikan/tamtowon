# TamtoWon (C) 2026 ppelikan, GNU GPL v2 License

import strutils
import owlkettle/bindings/gtk

{.passl: gorge("pkg-config --libs gtk4").}

type
  GFileInfo = distinct pointer
  GCancellable = distinct pointer

proc isNil(obj: GFileInfo): bool {.borrow.}

{.push importc, cdecl.}
proc g_file_query_info(file: GFile, attributes: cstring, flags: int, cancellable: GCancellable, error: ptr GError): GFileInfo
proc g_file_info_get_icon(info: GFileInfo): GIcon
proc g_icon_to_string(icon: GIcon): cstring
{.pop.}

proc getFileIcon*(filePath: string, iconSize: int32 = 64): string =
  let file = g_file_new_for_path(filePath.cstring)
  if file.isNil:
    return ""

  var error: GError = nil
  let info = g_file_query_info(file, "standard::icon", 0, GCancellable(nil), addr error)

  defer:
    if not file.isNil: g_object_unref(pointer(file))
    if not info.isNil: g_object_unref(pointer(info))

  if not error.isNil:
    return ""

  if info.isNil:
    return ""

  let icon = g_file_info_get_icon(info)
  if icon.isNil:
    return ""

  let iconString = g_icon_to_string(icon)
  if iconString.isNil:
    return ""

  var iconNames = ($iconString).split(" ")
  if iconNames.len > 2:
    return iconNames[2]
  else:
    if iconNames.len == 2:
      return iconNames[1]
    else:
      if iconNames.len == 1:
        return iconNames[0]