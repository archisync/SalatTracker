<#
  Salat Tracker - local build (Android APK + Windows installer).

  Started by compile.bat (double-click it). Usage from a terminal:
      compile.bat                 build Android and Windows
      compile.bat android         Android APK only
      compile.bat windows         Windows installer only
      compile.bat all test        run the analyzer and unit tests first
      compile.bat all nobump      build without changing the version
                                  (output goes to output\vX.Y.Z-nobump)

  Paths: the project and the tools are always used from their own folders,
  with no drive letters, junctions or other aliases, so every path that
  Flutter, Gradle and CMake remember stays the same between builds (also for
  builds started from an IDE). Before each build, cached build state that
  names another path is deleted, and a failed build that is not a compile
  error in the code is retried once from clean caches.

  Tools (see compiler\README.md):
      Flutter SDK ...... <tools>\flutter            (downloaded automatically if missing)
      Inno Setup 6 ..... <tools>\InnoSetup6         (downloaded automatically if missing)
      Android SDK ...... ANDROID_HOME, else <tools>\android-sdk, else %LOCALAPPDATA%\Android\Sdk
      JDK .............. Eclipse Adoptium JDK 21/17, else Android Studio's JBR
      C++ compiler ..... Visual Studio Build Tools 2022 / 2026 (found by Flutter)
  where <tools> is the "tools" folder two levels above the checkout,
  or the SALAT_TOOLS environment variable.

  Versioning: every successful build gets a new build number, and a new
  patch number when the code changed since the last local build. The new
  version is written to pubspec.yaml (version: MAJOR.MINOR.PATCH+BUILD).
#>
param(
  [switch]$Test,
  [switch]$NoBump,
  [Parameter(ValueFromRemainingArguments = $true)][string[]]$Options
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
# Flutter and Gradle print UTF-8 (e.g. "•"); read it as such.
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }

# Words in any order: a target (all, android, windows) and the options test
# and nobump. "-Test" and "-NoBump" work too.
$Target = 'all'
$RunTests = [bool]$Test
foreach ($o in @($Options | Where-Object { $_ })) {
  switch ($o.TrimStart('-', '/').ToLowerInvariant()) {
    'all' { $Target = 'all' }
    'android' { $Target = 'android' }
    'windows' { $Target = 'windows' }
    'test' { $RunTests = $true }
    'nobump' { $NoBump = $true }
    default {
      Write-Host "Unknown option '$o'. Use: all, android or windows, plus test and/or nobump." -ForegroundColor Red
      exit 2
    }
  }
}

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
$CompilerDir = $PSScriptRoot
$ProjectDir = Split-Path $CompilerDir -Parent
if ($env:SALAT_TOOLS) { $ToolsDir = $env:SALAT_TOOLS }
else { $ToolsDir = Join-Path (Split-Path (Split-Path $ProjectDir -Parent) -Parent) 'tools' }
$OutputRoot = Join-Path $CompilerDir 'output'
$StateFile = Join-Path $CompilerDir 'build-state.json'
$Pubspec = Join-Path $ProjectDir 'pubspec.yaml'

New-Item -ItemType Directory -Force $ToolsDir, $OutputRoot, (Join-Path $OutputRoot 'logs') | Out-Null
$LogPath = Join-Path $OutputRoot ("logs\build-{0:yyyy-MM-dd_HHmmss}.log" -f (Get-Date))
$Log = New-Object System.IO.StreamWriter($LogPath, $false, (New-Object System.Text.UTF8Encoding($false)))
$Log.AutoFlush = $true

function Write-Log([string]$text, [string]$color = '') {
  if ($color) { Write-Host $text -ForegroundColor $color } else { Write-Host $text }
  $Log.WriteLine($text)
}

function Write-Title([string]$text) {
  Write-Log ''
  Write-Log "==> $text" 'Cyan'
}

# Runs a native command, showing and logging its output; throws on failure.
function Invoke-Native([string]$title, [string]$exe, [string[]]$arguments) {
  Write-Title $title
  $Log.WriteLine("> $exe $($arguments -join ' ')")
  $script:NativeOutput = New-Object System.Collections.Generic.List[string]
  $old = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  & $exe @arguments 2>&1 | ForEach-Object {
    # Lines on stderr arrive as ErrorRecords; show their plain text (an
    # empty one would otherwise print as "System.Management.Automation.RemoteException").
    if ($_ -is [System.Management.Automation.ErrorRecord]) {
      $line = $_.Exception.Message
      if ($line -eq 'System.Management.Automation.RemoteException') { $line = '' }
    } else { $line = "$_" }
    Write-Host $line
    $Log.WriteLine($line)
    $script:NativeOutput.Add($line)
  }
  $code = $LASTEXITCODE
  $ErrorActionPreference = $old
  if ($code -ne 0) { throw "$title failed (exit code $code)." }
}

# ---------------------------------------------------------------------------
# Tools
# ---------------------------------------------------------------------------

function Install-Flutter([string]$dest) {
  $version = '3.47.8'
  Write-Title "Downloading Flutter $version (first build only, about 1.5 GB)"
  $index = Invoke-RestMethod 'https://storage.googleapis.com/flutter_infra_release/releases/releases_windows.json'
  $rel = $index.releases | Where-Object { $_.version -eq $version -and $_.channel -eq 'stable' } | Select-Object -First 1
  if (-not $rel) { throw "Flutter $version was not found in the official release list." }
  $zip = Join-Path $ToolsDir ("flutter_windows_$version-stable.zip")
  Invoke-WebRequest ($index.base_url + '/' + $rel.archive) -OutFile $zip
  $hash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLowerInvariant()
  if ($hash -ne $rel.sha256) { Remove-Item $zip; throw 'The Flutter download is corrupt (checksum mismatch). Run the build again.' }
  Write-Log 'Extracting...'
  tar -xf $zip -C $ToolsDir
  if ($LASTEXITCODE -ne 0) { throw 'Could not extract the Flutter SDK.' }
  Remove-Item $zip
  if (-not (Test-Path (Join-Path $dest 'bin\flutter.bat'))) { throw "Flutter was extracted, but $dest\bin\flutter.bat is missing." }
}

function Install-InnoSetup([string]$dest) {
  Write-Title 'Downloading Inno Setup 6 (Windows installer builder)'
  $exe = Join-Path $env:TEMP 'innosetup-6.7.4.exe'
  Invoke-WebRequest 'https://github.com/jrsoftware/issrc/releases/download/is-6_7_4/innosetup-6.7.4.exe' -OutFile $exe
  $sig = Get-AuthenticodeSignature $exe
  if ($sig.Status -ne 'Valid') { Remove-Item $exe; throw 'The Inno Setup download is not correctly signed; not installing it.' }
  $p = Start-Process $exe -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/CURRENTUSER', '/PORTABLE=1', '/NOICONS', "/DIR=`"$dest`"" -Wait -PassThru
  Remove-Item $exe -ErrorAction SilentlyContinue
  if ($p.ExitCode -ne 0) { throw "Inno Setup setup failed (exit code $($p.ExitCode))." }
}

function Find-Jdk {
  $candidates = @()
  foreach ($root in @("$env:ProgramFiles\Eclipse Adoptium", "$env:ProgramFiles\Microsoft", "$env:ProgramFiles\Java")) {
    if (Test-Path $root) {
      $candidates += Get-ChildItem $root -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -match '^jdk-?(21|17)' -and (Test-Path (Join-Path $_.FullName 'bin\java.exe')) } |
        Sort-Object Name -Descending | Select-Object -ExpandProperty FullName
    }
  }
  $candidates += "$env:ProgramFiles\Android\Android Studio\jbr"
  foreach ($c in $candidates) { if (Test-Path (Join-Path $c 'bin\java.exe')) { return $c } }
  if ($env:JAVA_HOME -and (Test-Path (Join-Path $env:JAVA_HOME 'bin\java.exe'))) { return $env:JAVA_HOME }
  return $null
}

# Clear only project caches. Directory.Delete does not follow nested junctions.
function Remove-Folder([string]$path) {
  $root = [IO.Path]::GetFullPath($buildProject).TrimEnd('\') + '\'
  $path = [IO.Path]::GetFullPath($path)
  if (-not $path.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) { throw 'Cache path is outside the project.' }
  if (-not (Test-Path -LiteralPath $path -PathType Container)) { return }
  for ($parent = Split-Path $path -Parent; $parent.StartsWith($root, [StringComparison]::OrdinalIgnoreCase); $parent = Split-Path $parent -Parent) {
    if ((Get-Item -LiteralPath $parent -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
      throw 'Cannot clear a cache through a linked directory.'
    }
  }
  try { [IO.Directory]::Delete($path, $true) } catch {
    Write-Log "Could not delete all of $path (a file in it is in use)." 'Yellow'
  }
}

# Gradle daemons keep files in build\ open; stop them before deleting it.
function Stop-GradleDaemons {
  $androidDir = Join-Path $buildProject 'android'
  $gradlew = Join-Path $androidDir 'gradlew.bat'
  if (-not $env:JAVA_HOME -or -not (Test-Path -LiteralPath $gradlew)) { return }
  $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  Push-Location $androidDir
  try { & $gradlew --stop 2>&1 | ForEach-Object { $Log.WriteLine("$_") } } catch { }
  finally { Pop-Location; $ErrorActionPreference = $old }
}

# Build state that records full paths. -Everything also clears the rest of the
# build output and Gradle's project cache (used before a second attempt).
function Clear-FlutterBuildState([switch]$Everything) {
  Stop-GradleDaemons
  if ($Everything) {
    $dirs = 'build', '.dart_tool\flutter_build', 'windows\flutter\ephemeral', 'android\.gradle'
  } else {
    $dirs = '.dart_tool\flutter_build', 'build\app\intermediates\flutter', 'build\windows', 'windows\flutter\ephemeral'
  }
  foreach ($d in $dirs) { Remove-Folder (Join-Path $buildProject $d) }
}

# Flutter's depfiles list the files of the last build by full path, and Gradle
# and MSBuild trust them. One written while the project was reached through
# another path (an old temporary drive letter such as S: or T:, or a mapped
# folder) breaks the next build, e.g. Gradle's 'Cannot invoke
# "java.io.File.exists()" because "parent" is null' once that drive is gone,
# or MSBuild's missing cpp_client_wrapper sources. Returns the first such
# path found, or $null.
function Find-ForeignBuildPath {
  if ($ProjectDir -notmatch '^[A-Za-z]:\\') { return $null }
  $prefixes = New-Object System.Collections.Generic.List[string]
  if ($ProjectDir -ine $buildProject) { $prefixes.Add($ProjectDir) }
  # Every drive letter + every tail of the project path ("\VSProjects\SalatTracker", ...).
  $tail = $ProjectDir.Substring(2)
  while ($tail.Length -gt 1) {
    foreach ($l in [char[]](65..90)) {
      $c = "${l}:$tail"
      if ($c -ine $buildProject) { $prefixes.Add($c) }
    }
    $i = $tail.IndexOf('\', 1)
    if ($i -lt 0) { break }
    $tail = $tail.Substring($i)
  }
  foreach ($d in '.dart_tool\flutter_build', 'build\app\intermediates\flutter') {
    $dir = Join-Path $buildProject $d
    if (-not (Test-Path -LiteralPath $dir)) { continue }
    foreach ($f in Get-ChildItem -LiteralPath $dir -Recurse -File -Filter '*.d' -ErrorAction SilentlyContinue) {
      # Makefile syntax: "\\" is a backslash and "\ " a space.
      $text = ([IO.File]::ReadAllText($f.FullName)).Replace('\\', '\').Replace('\ ', ' ')
      foreach ($p in $prefixes) {
        if ($text.IndexOf($p + '\', [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $p }
      }
    }
  }
  return $null
}

# Compile errors in the app's own code (Dart, Kotlin, Java): a second
# attempt would fail the same way, so those are not retried.
$CodeErrorPattern = '(?m)(\.dart:\d+:\d+: Error|^e: (file:|[A-Za-z]:\\)|\.(java|kt):\d+(:\d+)?: error)'

# Runs a flutter build. If it fails for a reason other than a compile error in
# the code (stale caches, a file held open, a Gradle daemon in a bad state),
# clears the build caches and tries once more.
function Invoke-FlutterBuild([string]$title, [string[]]$arguments) {
  try {
    Invoke-Native $title $flutter $arguments
    return
  } catch {
    if (($script:NativeOutput -join "`n") -match $CodeErrorPattern) { throw }
    Write-Log ''
    Write-Log "$($_.Exception.Message) This is not a compile error in the code, so the build caches are cleared and the build runs once more." 'Yellow'
  }
  Clear-FlutterBuildState -Everything
  Invoke-Native "$title (second attempt, clean caches)" $flutter $arguments
}

# A copy of the app started from build\ keeps its files locked, and the
# Windows build cannot replace them. Close such copies.
function Stop-AppFromBuildFolder {
  $buildDir = (Join-Path $buildProject 'build').TrimEnd('\') + '\'
  Get-Process -ErrorAction SilentlyContinue | Where-Object {
    $_.Path -and $_.Path.StartsWith($buildDir, [StringComparison]::OrdinalIgnoreCase)
  } | ForEach-Object {
    Write-Log "Closing $($_.Path) (started from the build folder; it locks the files being rebuilt)." 'Yellow'
    try { Stop-Process -Id $_.Id -Force -ErrorAction Stop; $_.WaitForExit(10000) | Out-Null } catch { }
  }
}

# ---------------------------------------------------------------------------
# Version
# ---------------------------------------------------------------------------

# A fingerprint of the app's source (everything git tracks or would track
# under these folders, so build outputs are ignored). The version line of
# pubspec.yaml is left out because this script rewrites it.
function Get-SourceHash {
  Push-Location $ProjectDir
  try {
    $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    $files = & git ls-files -co --exclude-standard -- lib test assets android windows pubspec.yaml 2>$null
    $ok = $LASTEXITCODE -eq 0
    $ErrorActionPreference = $old
    if (-not $ok -or -not $files) {
      $files = Get-ChildItem lib, test, assets, pubspec.yaml -Recurse -File -ErrorAction SilentlyContinue |
        ForEach-Object { $_.FullName.Substring($ProjectDir.Length + 1) }
    }
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $sb = New-Object System.Text.StringBuilder
    foreach ($f in ($files | Sort-Object)) {
      $path = Join-Path $ProjectDir $f
      if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { continue }
      if ($f -eq 'pubspec.yaml') {
        $text = ([IO.File]::ReadAllText($path)) -replace '(?m)^version:.*$', ''
        $bytes = [Text.Encoding]::UTF8.GetBytes($text)
      } else {
        $bytes = [IO.File]::ReadAllBytes($path)
      }
      $h = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-', '')
      [void]$sb.Append($f).Append(':').Append($h).Append("`n")
    }
    return [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($sb.ToString()))).Replace('-', '')
  } finally { Pop-Location }
}

function Get-PubspecVersion {
  $text = [IO.File]::ReadAllText($Pubspec)
  $m = [regex]::Match($text, '(?m)^version:\s*(\d+)\.(\d+)\.(\d+)(?:\+(\d+))?')
  if (-not $m.Success) { throw 'pubspec.yaml has no "version: X.Y.Z+N" line.' }
  $build = 0
  if ($m.Groups[4].Success) { $build = [int]$m.Groups[4].Value }
  return @{ Major = [int]$m.Groups[1].Value; Minor = [int]$m.Groups[2].Value; Patch = [int]$m.Groups[3].Value; Build = $build }
}

function Set-PubspecVersion([string]$version) {
  $text = [IO.File]::ReadAllText($Pubspec)
  $text = [regex]::Replace($text, '(?m)^version:.*$', "version: $version", 1)
  [IO.File]::WriteAllText($Pubspec, $text, (New-Object System.Text.UTF8Encoding($false)))
}

# ---------------------------------------------------------------------------
# Build
# ---------------------------------------------------------------------------
$started = Get-Date
$exitCode = 0

# Only one build at a time: two builds in the same project folder overwrite
# each other's files and both fail ("being used by another process").
$lockName = 'Local\SalatTrackerCompile-' + [BitConverter]::ToString(
  [Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($ProjectDir.ToLowerInvariant()))).Replace('-', '').Substring(0, 16)
$buildLock = $null
$haveLock = $false
try {
  $buildLock = New-Object System.Threading.Mutex($false, $lockName)
  try { $haveLock = $buildLock.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $haveLock = $true }
} catch {
  # The lock exists but belongs to a build run as administrator, which a
  # normal window may not open: that build is still running.
  $haveLock = $false
}
if (-not $haveLock) {
  Write-Log 'Another Salat Tracker build is already running in this project. Wait for it to finish, then run compile.bat again.' 'Red'
  $Log.Dispose()
  exit 3
}

try {
  Write-Log '=============================================================' 'Green'
  Write-Log '  Salat Tracker - local build' 'Green'
  Write-Log '=============================================================' 'Green'
  Write-Log "Project : $ProjectDir"
  Write-Log "Tools   : $ToolsDir"
  Write-Log "Target  : $Target$(if ($RunTests) { ' (with tests)' })$(if ($NoBump) { ' (version not bumped)' })"
  Write-Log "Log     : $LogPath"

  if ($Target -ne 'windows') {
    $signingProperties = Join-Path $env:USERPROFILE 'AndroidKeystores\keystore.properties'
    if (-not (Test-Path -LiteralPath $signingProperties -PathType Leaf)) {
      throw "Release signing settings are missing at $signingProperties. See compiler\README.md."
    }
  }

  # --- Tools --------------------------------------------------------------
  $FlutterDir = Join-Path $ToolsDir 'flutter'
  if (-not (Test-Path (Join-Path $FlutterDir 'bin\flutter.bat'))) { Install-Flutter $FlutterDir }

  $Iscc = Join-Path $ToolsDir 'InnoSetup6\ISCC.exe'
  if ($Target -ne 'android' -and -not (Test-Path $Iscc)) {
    foreach ($c in @("${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe", "$env:ProgramFiles\Inno Setup 6\ISCC.exe")) {
      if (Test-Path $c) { $Iscc = $c; break }
    }
    if (-not (Test-Path $Iscc)) { Install-InnoSetup (Join-Path $ToolsDir 'InnoSetup6'); $Iscc = Join-Path $ToolsDir 'InnoSetup6\ISCC.exe' }
  }

  $AndroidSdk = $env:ANDROID_HOME
  if (-not $AndroidSdk) { $AndroidSdk = $env:ANDROID_SDK_ROOT }
  if (-not $AndroidSdk -and (Test-Path (Join-Path $ToolsDir 'android-sdk\platform-tools'))) { $AndroidSdk = Join-Path $ToolsDir 'android-sdk' }
  if (-not $AndroidSdk) { $AndroidSdk = Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
  if ($Target -ne 'windows' -and -not (Test-Path (Join-Path $AndroidSdk 'platform-tools'))) {
    throw "Android SDK not found at $AndroidSdk. Open Android Studio once (SDK Manager) or set ANDROID_HOME."
  }
  $Jdk = Find-Jdk
  if ($Target -ne 'windows' -and -not $Jdk) { throw 'No JDK found. Install Eclipse Adoptium JDK 21 or Android Studio.' }

  # Flutter links the Windows plugins with symlinks, which Windows only allows
  # with Developer Mode on, or for a program run as administrator.
  $devMode = $null
  try { $devMode = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock' -ErrorAction Stop).AllowDevelopmentWithoutDevLicense } catch { }
  $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
  if ($devMode -ne 1) {
    if ($isAdmin) {
      Write-Log 'Developer Mode is off, but the build runs as administrator, so plugin symlinks still work.' 'Yellow'
    } else {
      Start-Process 'ms-settings:developers'
      throw 'Windows Developer Mode is off, and Flutter needs it to build this app (plugin symlinks). ' +
        'Either turn on "Developer Mode" in the Settings page that just opened, or right-click compile.bat and choose "Run as administrator".'
    }
  }

  # --- Paths -----------------------------------------------------------------
  # The project and the Flutter SDK are used from their own folders, never
  # through a temporary drive letter (subst) or a junction. Flutter, Gradle and
  # CMake remember the last build's files by full path, and an alias that
  # changes (S: one time, T: the next) leaves them pointing at a drive that is
  # gone. Junctions are no good either: Windows can refuse to start programs
  # through a junction to another drive.
  $buildProject = $ProjectDir
  $FlutterRoot = $FlutterDir
  $flutter = Join-Path $FlutterRoot 'bin\flutter.bat'

  # Builds by older versions of this script ran through a temporary drive
  # letter (subst); one whose window was closed mid-build leaves it behind.
  $base = Split-Path $ProjectDir -Parent
  while ($base) {
    foreach ($line in @(& subst)) {
      if ($line -match '^([A-Z]):\\: => (.+)$' -and $Matches[2].TrimEnd('\') -ieq $base.TrimEnd('\')) {
        & subst "$($Matches[1]):" /d | Out-Null
        Write-Log "Removed the old temporary drive $($Matches[1]): -> $base." 'Yellow'
      }
    }
    $base = Split-Path $base -Parent
  }

  # --- Environment -----------------------------------------------------------
  $env:PATH = (Split-Path $flutter) + ';' + $env:PATH
  $env:ANDROID_HOME = $AndroidSdk
  $env:ANDROID_SDK_ROOT = $AndroidSdk
  if ($Jdk) { $env:JAVA_HOME = $Jdk; $env:PATH = (Join-Path $Jdk 'bin') + ';' + $env:PATH }
  $env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
  Write-Log "Flutter : $flutter"
  Write-Log "Android : $AndroidSdk"
  Write-Log "JDK     : $Jdk"
  if ($Target -ne 'android') { Write-Log "Inno    : $Iscc" }

  Set-Location $buildProject

  # --- Stale build state -------------------------------------------------------
  # Flutter, Gradle and MSBuild remember the last build's files by full path.
  # If that build ran through another path (an old temporary drive letter, a
  # moved Flutter SDK), its leftovers break this build, so they are cleared
  # first.
  $rootFile = Join-Path $OutputRoot 'last-build-root.txt'
  $thisRoot = "$buildProject|$FlutterRoot"
  $lastRoot = ''
  if (Test-Path $rootFile) { $lastRoot = (Get-Content $rootFile -Raw).Trim() }
  $foreign = Find-ForeignBuildPath
  if ($foreign) {
    Write-Log "The last build's files were recorded under $foreign\, not $buildProject\: clearing Flutter's build state." 'Yellow'
    Clear-FlutterBuildState
  } elseif ($lastRoot -and $lastRoot -ne $thisRoot) {
    Write-Log "The build paths changed ($lastRoot -> $thisRoot): clearing Flutter's build state." 'Yellow'
    Clear-FlutterBuildState
  }
  Set-Content -Path $rootFile -Value $thisRoot -Encoding ASCII

  # --- Version ---------------------------------------------------------------
  $v = Get-PubspecVersion
  $hash = Get-SourceHash
  $last = $null
  if (Test-Path $StateFile) { try { $last = Get-Content $StateFile -Raw | ConvertFrom-Json } catch { $last = $null } }
  $changed = -not $last -or $last.sourceHash -ne $hash
  $patch = $v.Patch
  $build = $v.Build
  if (-not $NoBump) {
    if ($changed) { $patch = $v.Patch + 1 }
    $build = $v.Build + 1
  }
  # pubspec.yaml keeps the two counters (PATCH+BUILD). The version the build
  # carries (output folder, file names, the app's and installer's version)
  # adds them up, so it is new for every build: 1.0.1+4 -> 1.0.5.
  $fullVersion = "$($v.Major).$($v.Minor).$patch+$build"
  $versionName = "$($v.Major).$($v.Minor).$($patch + $build)"
  Write-Title "Version $versionName (pubspec $fullVersion)"
  if ($NoBump) { Write-Log 'nobump: building the current version; pubspec.yaml is left as it is.' }
  elseif ($changed) { Write-Log 'Code changed since the last local build: new patch and build number.' }
  else { Write-Log 'No code changes since the last local build: new build number only.' }

  # --- Flutter ---------------------------------------------------------------
  Invoke-Native 'Flutter version' $flutter @('--version')
  Invoke-Native 'Flutter settings' $flutter @('config', '--no-analytics', '--no-cli-animations')
  if ($Jdk) { Invoke-Native 'Use JDK for Android builds' $flutter @('config', "--jdk-dir=$Jdk") }
  Invoke-Native 'Get packages' $flutter @('pub', 'get')

  if ($RunTests) {
    Invoke-Native 'Analyze' $flutter @('analyze', 'lib', 'test')
    Invoke-Native 'Unit tests' $flutter @('test')
  }

  $defines = @(
    "--build-name=$versionName",
    "--build-number=$build",
    "--dart-define=APP_VERSION=$versionName"
  )
  if ($env:SALAT_REPO_URL) { $defines += "--dart-define=REPO_URL=$env:SALAT_REPO_URL" }

  $outDir = Join-Path $OutputRoot "v$versionName$(if ($NoBump) { '-nobump' })"
  New-Item -ItemType Directory -Force $outDir | Out-Null
  $results = @()

  if ($Target -ne 'windows') {
    $apk = Join-Path $buildProject 'build\app\outputs\flutter-apk\app-release.apk'
    # An APK left from an earlier build must not pass for this one.
    if (Test-Path -LiteralPath $apk) { Remove-Item -LiteralPath $apk -Force }
    Invoke-FlutterBuild 'Build Android APK' (@('build', 'apk', '--release') + $defines)
    if (-not (Test-Path -LiteralPath $apk)) { throw "The Android build finished but produced no APK at $apk." }
    $apksigner = Get-ChildItem -LiteralPath (Join-Path $AndroidSdk 'build-tools') -Directory |
      Where-Object { $_.Name -match '^\d+\.\d+\.\d+$' -and (Test-Path -LiteralPath (Join-Path $_.FullName 'apksigner.bat')) } |
      Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
    if (-not $apksigner) { throw 'Android SDK Build-Tools with apksigner are required to verify the APK.' }
    Invoke-Native 'Verify Android APK signature' (Join-Path $apksigner.FullName 'apksigner.bat') @('verify', $apk)
    $apkOut = Join-Path $outDir "SalatTracker-v$versionName.apk"
    Copy-Item $apk $apkOut -Force
    $results += $apkOut
  }

  if ($Target -ne 'android') {
    # A CMake cache from an interrupted first configure keeps CMake's default
    # install folder (C:\Program Files\salat_tracker), so the app files would
    # be copied there instead of next to the exe; one made through another
    # drive letter does not fit this build either. Start such a cache afresh.
    $cmakeDir = Join-Path $buildProject 'build\windows\x64'
    $cache = Join-Path $cmakeDir 'CMakeCache.txt'
    if (Test-Path $cache) {
      $text = Get-Content $cache -Raw
      $prefix = [regex]::Match($text, '(?m)^CMAKE_INSTALL_PREFIX:PATH=(.*)$').Groups[1].Value
      $cmakeHome = [regex]::Match($text, '(?m)^CMAKE_HOME_DIRECTORY:INTERNAL=(.*)$').Groups[1].Value.TrimEnd()
      $wantHome = (Join-Path $buildProject 'windows').Replace('\', '/')
      if ($prefix -notmatch 'TARGET_FILE_DIR' -or $cmakeHome -ne $wantHome) {
        Write-Log 'Discarding an unusable CMake cache from an earlier Windows build.' 'Yellow'
        Remove-Item $cache -Force
        Remove-Folder (Join-Path $cmakeDir 'CMakeFiles')
      }
    }
    Stop-AppFromBuildFolder
    Invoke-FlutterBuild 'Build Windows app' (@('build', 'windows', '--release') + $defines)
    $release = Join-Path $buildProject 'build\windows\x64\runner\Release'
    foreach ($f in 'flutter_windows.dll', 'data\app.so', 'data\icudtl.dat', 'data\flutter_assets') {
      if (-not (Test-Path (Join-Path $release $f))) {
        throw "The Windows build is incomplete: $f is missing from $release."
      }
    }
    # Include the Visual C++ runtime for clean Windows installs.
    foreach ($dll in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
      $src = Join-Path $env:WINDIR "System32\$dll"
      if (Test-Path $src) { Copy-Item $src $release -Force }
    }
    Invoke-Native 'Build Windows installer' $Iscc @(
      "/DAppVersion=$versionName",
      "/DSourceDir=$release",
      "/O$outDir",
      (Join-Path $buildProject 'windows\installer\SalatTracker.iss')
    )
    $results += Join-Path $outDir "SalatTracker-Setup-v$versionName.exe"
  }

  # --- Success: keep the new version ----------------------------------------
  if (-not $NoBump) {
    Set-PubspecVersion $fullVersion
    @{ sourceHash = $hash; version = $fullVersion; builtAt = (Get-Date).ToString('s') } | ConvertTo-Json |
      Set-Content -Path $StateFile -Encoding UTF8
  }

  $mins = [math]::Round(((Get-Date) - $started).TotalMinutes, 1)
  Write-Log ''
  Write-Log '=============================================================' 'Green'
  Write-Log "  Done in $mins min - Salat Tracker $versionName" 'Green'
  foreach ($r in $results) { Write-Log "  $r" 'Green' }
  if ($NoBump) { Write-Log "  pubspec.yaml unchanged: version: $fullVersion" 'Green' }
  else { Write-Log "  pubspec.yaml now says: version: $fullVersion" 'Green' }
  Write-Log '=============================================================' 'Green'
  if (-not $env:SALAT_NO_EXPLORER) { Start-Process explorer.exe $outDir }
}
catch {
  $exitCode = 1
  # Don't leave an empty version folder behind for a build that never happened.
  if ($outDir -and (Test-Path -LiteralPath $outDir) -and -not (Get-ChildItem -LiteralPath $outDir -Force)) {
    Remove-Item -LiteralPath $outDir -Force -ErrorAction SilentlyContinue
  }
  Write-Log ''
  Write-Log "BUILD FAILED: $($_.Exception.Message)" 'Red'
  Write-Log "The version was not changed. Full log: $LogPath" 'Red'
}
finally {
  Set-Location $CompilerDir
  $Log.Dispose()
  try { $buildLock.ReleaseMutex() } catch { }
  try { $buildLock.Dispose() } catch { }
}
exit $exitCode
