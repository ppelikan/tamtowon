# TamtoWon (C) 2026 ppelikan, GNU GPL v2 License
# Utility functions for TamtoWon

import std/[strutils, os, times, algorithm, sequtils, streams]
import checksums/md5
import types

export types

proc removeNestedPaths*(paths: seq[string]): seq[string] =
  var normalizedPaths = paths.mapIt(normalizedPath(it))
  normalizedPaths.sort(proc(a, b: string): int = cmp(a.len, b.len))
  result = @[]
  for path in normalizedPaths:
    var isSubPath = false
    for parent in result:
      if path.startsWith(parent) and (path.len == parent.len or path[parent.len] == DirSep):
        isSubPath = true
        break
    if not isSubPath:
      result.add(path)

proc getFileHash*(file: string): string =
  const bufferSize = 8192
  var s = newFileStream(file, fmRead)
  if s == nil:
    return ""
  try:
    var ctx: MD5Context
    md5Init(ctx)
    var buffer: array[bufferSize, uint8]
    while not s.atEnd:
      let bytesRead = s.readData(addr buffer[0], bufferSize)
      if bytesRead > 0:
        md5Update(ctx, buffer.toOpenArray(0, bytesRead - 1))
    var digest: MD5Digest
    md5Final(ctx, digest)
    result = $digest
  except CatchableError:
    result = ""
  finally:
    s.close()

proc getFileHashQuick*(file: string, size: int64): string =
  const chunkSize = 128
  if size < chunkSize*3:
    return ""
  var s = newFileStream(file, fmRead)
  if s == nil:
    return ""
  try:
    let middleOffset = size div 2
    s.setPosition(middleOffset.int)
    var chunk = newString(chunkSize)
    let bytesRead = s.readData(addr chunk[0], chunkSize)
    if bytesRead <= 0:
      return ""
    if bytesRead < chunkSize:
      chunk.setLen(bytesRead)
    result = getMD5(chunk)
  except CatchableError:
    result = ""
  finally:
    s.close()

proc formatDuration*(d: Duration): string =
  if d.inSeconds == 0:
    return "0 sec"

  let
    days = d.inDays
    hours = (d.inHours mod 24)
    minutes = (d.inMinutes mod 60)
    seconds = (d.inSeconds mod 60)

  var parts: seq[string] = @[]

  if days > 0:
    parts.add($days & " days")
  if hours > 0 or (days > 0 and (minutes > 0 or seconds > 0)):
    parts.add($hours & " hrs")
  if minutes > 0 or (hours > 0 and seconds > 0):
    parts.add($minutes & " min")
  if seconds > 0 or minutes > 0:
    parts.add($seconds & " sec")

  result = parts.join(" ")
