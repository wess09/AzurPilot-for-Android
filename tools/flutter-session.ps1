<#
在本次命令生命周期内监听 Dart 保存并发送热重载，不创建常驻系统任务。

Watches Dart saves and triggers hot reload for this command only, without a persistent system task.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Sdk,
    [Parameter(Mandatory)][string]$Workdir,
    [Parameter(Mandatory)][string[]]$FlutterArguments
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$start = [System.Diagnostics.ProcessStartInfo]::new()
$start.FileName = Join-Path $Sdk 'bin/cache/dart-sdk/bin/dart.exe'
$start.ArgumentList.Add('--packages=' + (Join-Path $Sdk 'packages/flutter_tools/.dart_tool/package_config.json'))
$start.ArgumentList.Add((Join-Path $Sdk 'bin/cache/flutter_tools.snapshot'))
foreach ($argument in $FlutterArguments) { $start.ArgumentList.Add($argument) }
$start.WorkingDirectory = $Workdir
$start.UseShellExecute = $false
$start.CreateNoWindow = $true
$start.RedirectStandardInput = $true
$start.RedirectStandardOutput = $true
$start.RedirectStandardError = $true
$process = [System.Diagnostics.Process]::Start($start)
$outLine = $process.StandardOutput.ReadLineAsync()
$errLine = $process.StandardError.ReadLineAsync()
$stamp = ''
Write-Host 'Real app session: save Dart to hot reload. Ctrl+C disconnects the development session.'
try {
    while (!$process.HasExited) {
        while ($null -ne $outLine -and $outLine.IsCompleted) {
            $line = $outLine.GetAwaiter().GetResult()
            if ($null -eq $line) { $outLine = $null; break }
            Write-Host $line
            $outLine = $process.StandardOutput.ReadLineAsync()
        }
        while ($null -ne $errLine -and $errLine.IsCompleted) {
            $line = $errLine.GetAwaiter().GetResult()
            if ($null -eq $line) { $errLine = $null; break }
            Write-Host $line
            $errLine = $process.StandardError.ReadLineAsync()
        }
        $next = (@('src/ui/lib') | ForEach-Object {
            Get-ChildItem -LiteralPath (Join-Path $repo $_) -Filter '*.dart' -Recurse | Sort-Object FullName |
                ForEach-Object { "$($_.FullName):$($_.LastWriteTimeUtc.Ticks)" }
        }) -join '|'
        if ($stamp -and $stamp -ne $next) {
            $process.StandardInput.WriteLine('r')
            $process.StandardInput.Flush()
        }
        $stamp = $next
        Start-Sleep -Milliseconds 350
    }
    if ($null -ne $outLine) { Write-Host $outLine.GetAwaiter().GetResult() }
    if ($null -ne $errLine) { Write-Host $errLine.GetAwaiter().GetResult() }
    Write-Host ($process.StandardOutput.ReadToEnd())
    Write-Host ($process.StandardError.ReadToEnd())
    if ($process.ExitCode -ne 0) { throw "Flutter session exited with code $($process.ExitCode)" }
} finally {
    if (!$process.HasExited) { $process.Kill($true) }
    $process.Dispose()
}
