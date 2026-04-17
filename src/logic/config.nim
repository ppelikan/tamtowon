# TamtoWon (C) 2026 ppelikan, GNU GPL v2 License
# Configuration management

import std/[os, json, sequtils, math]

type
  SizeUnit* = enum
    suBytes = "B"
    suKilobytes = "KB"
    suMegabytes = "MB"
    suGigabytes = "GB"

  FileSizeSetting* = object
    ## File size threshold. bytes=0 means disabled.
    bytes*: int64

  GlobalSettings* = object
    minFileSize*: FileSizeSetting
    maxFileSize*: FileSizeSetting
    skipPreciseComparison*: bool
    previewEnabled*: bool
    videoAutoplay*: bool
    videoLoop*: bool

  AppConfig* = object
    recentPath*: string
    dirList*: seq[string]
    globalSettings*: GlobalSettings

const
  AppNameNoTag* = "TamtoWon"
  DbgTag = when defined(release): "" else: " (DEBUG)"
  AppName* = AppNameNoTag & DbgTag
  ConfigDirName* = AppNameNoTag
  ConfigFileName* = "settings.json"

proc getConfigPath*(): string =
  getConfigDir() / ConfigDirName

proc getConfigFile*(): string =
  getConfigPath() / ConfigFileName

proc loadConfig*(): AppConfig =
  result.globalSettings.previewEnabled = true

  try:
    let j = parseJson(readFile(getConfigFile()))
    result.recentPath = j{"recentPath"}.getStr("")
    result.dirList = j{"dirList"}.getElems().mapIt(it.getStr(""))
    result.globalSettings.minFileSize.bytes = j{"minFileSize"}.getBiggestInt(0)
    result.globalSettings.maxFileSize.bytes = j{"maxFileSize"}.getBiggestInt(0)
    result.globalSettings.skipPreciseComparison = j{"skipPreciseComparison"}.getBool(false)
    result.globalSettings.previewEnabled = j{"previewEnabled"}.getBool(true)
    result.globalSettings.videoAutoplay = j{"videoAutoplay"}.getBool(false)
    result.globalSettings.videoLoop = j{"videoLoop"}.getBool(false)
  except CatchableError:
    discard

proc saveConfig*(config: AppConfig) =
  let configPath = getConfigPath()
  if not dirExists(configPath):
    createDir(configPath)
  let s = config.globalSettings
  let jsonConfig = %*{
    "recentPath": config.recentPath,
    "dirList": config.dirList,
    "minFileSize": s.minFileSize.bytes,
    "maxFileSize": s.maxFileSize.bytes,
    "skipPreciseComparison": s.skipPreciseComparison,
    "previewEnabled": s.previewEnabled,
    "videoAutoplay": s.videoAutoplay,
    "videoLoop": s.videoLoop
  }
  try:
    writeFile(getConfigFile(), $jsonConfig)
  except CatchableError:
    discard

proc toBytes*(value: float, unit: SizeUnit): int64 =
  ## Convert value+unit to bytes. Returns 0 for non-positive values.
  if value <= 0: return 0
  case unit
  of suBytes: value.int64
  of suKilobytes: (value * 1024.0).int64
  of suMegabytes: (value * 1024.0 * 1024.0).int64
  of suGigabytes: (value * 1024.0 * 1024.0 * 1024.0).int64

proc toBytes*(s: FileSizeSetting, disabledAsMax = false): int64 =
  ## Convert to bytes. If disabled (0) and disabledAsMax=true, returns high(int64).
  if s.bytes <= 0:
    return if disabledAsMax: high(int64) else: 0
  s.bytes

proc toValueUnit*(bytes: int64): (float, SizeUnit) =
  ## Convert bytes to best display value+unit. Returns (0, suBytes) for 0.
  if bytes <= 0: return (0.0, suBytes)
  if bytes >= 1024 * 1024 * 1024:
    return (bytes.float / (1024.0 * 1024.0 * 1024.0), suGigabytes)
  if bytes >= 1024 * 1024:
    return (bytes.float / (1024.0 * 1024.0), suMegabytes)
  if bytes >= 1024:
    return (bytes.float / 1024.0, suKilobytes)
  (bytes.float, suBytes)

proc toValueUnit*(s: FileSizeSetting): (float, SizeUnit) =
  toValueUnit(s.bytes)